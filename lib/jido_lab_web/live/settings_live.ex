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
         Inference.text(settings, "Reply with the single word Ready.")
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
    <header class="masthead">
      <.link navigate={~p"/"} class="brand"><span aria-hidden="true">◈</span> Jido Lab</.link>
      <span class="environment">Local development</span>
    </header>

    <main class="settings-content">
      <.link navigate={~p"/"} class="back">← Scenario catalog</.link>
      <h1>Model settings</h1>
      <div class="panel settings-panel">
        <p id="active-model"><strong>Active model</strong> {Inference.label(@current)}</p>

        <.form for={@form} id="model-settings" phx-change="change" phx-submit="save">
          <div class="field">
            <label for={@form[:mode].id}>Inference provider</label>
            <select name={@form[:mode].name} id={@form[:mode].id}>
              <option value="offline" selected={@form[:mode].value == "offline"}>
                Offline commands
              </option>
              <option value="lmstudio" selected={@form[:mode].value == "lmstudio"}>LM Studio</option>
              <option value="hosted" selected={@form[:mode].value == "hosted"}>
                Hosted via ReqLLM
              </option>
            </select>
          </div>
          <div :if={@form[:mode].value != "offline"} class="field">
            <label for={@form[:model].id}>Model ID</label>
            <input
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
            <p id="model-hint" class="muted">
              {if @form[:mode].value == "lmstudio",
                do: "Use the model ID shown in LM Studio. Its default API runs on localhost:1234.",
                else: "Enter a ReqLLM model such as openai:gpt-5-nano. Set the provider key in .env."}
            </p>
          </div>
          <div class="controls">
            <button type="submit" class="primary" disabled={@testing}>Save settings</button>
            <button
              type="button"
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
          class={if elem(@status, 0) == :error, do: "error"}
          role="status"
        >
          {elem(@status, 1)}
        </p>
      </div>
    </main>
    """
  end
end
