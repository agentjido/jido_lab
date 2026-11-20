defmodule JidoLabWeb.SettingsLive do
  use JidoLabWeb, :live_view

  alias JidoLab.Inference
  alias JidoLab.Inference.Settings

  @impl true
  def mount(_params, _session, socket) do
    current = Settings.current()

    {:ok,
     assign(socket,
       page_title: "Model settings · Jido Lab",
       current: current,
       form: settings_form(current),
       status: nil,
       testing: false
     )}
  end

  @impl true
  def handle_event("change", %{"settings" => params}, socket) do
    {:noreply, assign(socket, form: settings_form(params), status: nil)}
  end

  def handle_event("save", %{"settings" => params}, %{assigns: %{testing: false}} = socket) do
    case Settings.save(params) do
      {:ok, selection} ->
        {:noreply,
         assign(socket,
           current: selection,
           form: settings_form(selection),
           status: {:ok, "Saved for the Lab."}
         )}

      {:error, error} ->
        {:noreply, assign(socket, form: settings_form(params), status: {:error, error})}
    end
  end

  def handle_event("test-model", _params, %{assigns: %{testing: false}} = socket) do
    settings = Settings.current()

    if settings["mode"] == "offline" do
      {:noreply, assign(socket, status: {:error, "Save an inference model first."})}
    else
      {:noreply,
       socket
       |> assign(current: settings, testing: true, status: nil)
       |> start_async(:test_model, fn ->
         Inference.probe(settings)
       end)}
    end
  end

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  @impl true
  def handle_async(:test_model, {:ok, result}, socket) do
    {:noreply, assign(socket, testing: false, status: result)}
  end

  def handle_async(:test_model, {:exit, _reason}, socket) do
    {:noreply,
     assign(socket, testing: false, status: {:error, "The model request ended unexpectedly."})}
  end

  defp settings_form(params), do: to_form(Map.take(params, ["mode", "model"]), as: "settings")

  @impl true
  def render(assigns) do
    ~H"""
    <header class="navbar wb-navbar">
      <.link navigate={~p"/"} class="btn btn-ghost btn-sm wb-brand"><span aria-hidden="true">◈</span>
      Jido Lab</.link>
      <span class="wb-muted">Local development</span>
    </header>

    <main class="wb-settings">
      <.link navigate={~p"/"} class="btn btn-ghost btn-xs">← Scenario catalog</.link>
      <div class="wb-title">
        <h1>Model settings</h1>
      </div>
      <div class="panel settings-panel">
        <p id="active-model"><strong>Active model</strong> {Inference.label(@current)}</p>

        <.form for={@form} id="model-settings" phx-change="change" phx-submit="save">
          <div class="fieldset">
            <label for={@form[:mode].id}>Inference provider</label>
            <select class="select select-sm" name={@form[:mode].name} id={@form[:mode].id}>
              <option value="offline" selected={@form[:mode].value == "offline"}>
                Offline commands
              </option>
              <option value="lmstudio" selected={@form[:mode].value == "lmstudio"}>LM Studio</option>
              <option value="hosted" selected={@form[:mode].value == "hosted"}>
                Hosted via ReqLLM
              </option>
            </select>
          </div>
          <div :if={@form[:mode].value != "offline"} class="fieldset">
            <label for={@form[:model].id}>Model ID</label>
            <input
              class="input input-sm"
              name={@form[:model].name}
              id={@form[:model].id}
              value={@form[:model].value}
              aria-describedby="model-hint"
              placeholder={
                if @form[:mode].value == "lmstudio",
                  do: "qwen/qwen3.8-27b",
                  else: "provider:model"
              }
              maxlength="200"
              required
            />
            <p id="model-hint" class="wb-muted">
              {if @form[:mode].value == "lmstudio",
                do: "Use the model ID shown in LM Studio. Its default API runs on localhost:1234.",
                else: "Enter a ReqLLM model such as openai:gpt-5-nano. Set the provider key in .env."}
            </p>
          </div>
          <div class="wb-actions">
            <button type="submit" class="btn btn-primary btn-sm" disabled={@testing}>Save settings</button>
            <button
              type="button"
              class="btn btn-outline btn-sm"
              phx-click="test-model"
              disabled={@testing || @current["mode"] == "offline"}
            >
              {if @testing, do: "Testing…", else: "Test saved model"}
            </button>
          </div>
        </.form>
        <p
          :if={@status}
          id="model-status"
          class={if elem(@status, 0) == :error, do: "alert alert-error", else: "alert alert-success"}
          role="status"
        >
          {elem(@status, 1)}
        </p>
      </div>
    </main>
    """
  end
end
