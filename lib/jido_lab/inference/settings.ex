defmodule Jido.Lab.Inference.Settings do
  @moduledoc "The active model selection for the Lab."

  use GenServer

  @offline %{"mode" => "offline", "model" => ""}
  @topic "lab:inference"

  def start_link(_opts), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)
  def current, do: GenServer.call(__MODULE__, :current)
  def save(params), do: GenServer.call(__MODULE__, {:save, params})
  def configure(params), do: GenServer.call(__MODULE__, {:configure, params})

  def set_enabled(enabled) when is_boolean(enabled),
    do: GenServer.call(__MODULE__, {:set_enabled, enabled})

  def subscribe, do: Phoenix.PubSub.subscribe(Jido.Lab.PubSub, @topic)
  def configured?(selection), do: selection["mode"] in ["lmstudio", "hosted"]
  def enabled?(selection), do: configured?(selection) and Map.get(selection, "enabled", true)

  def validate(%{"mode" => "offline"}), do: {:ok, @offline}

  def validate(%{"mode" => mode, "model" => model} = params)
      when mode in ["lmstudio", "hosted"] and is_binary(model) and byte_size(model) <= 200 do
    model = String.trim(model)

    with {:ok, _spec} <- model_spec(mode, model) do
      selection = %{"mode" => mode, "model" => model}

      selection =
        if params["enabled"] == false, do: Map.put(selection, "enabled", false), else: selection

      {:ok, selection}
    end
  end

  def validate(_), do: {:error, "Select a mode and enter a model ID when inference is enabled."}

  def model_spec("lmstudio", model) do
    if valid_id?(model) do
      {:ok, %{provider: :lmstudio, id: model}}
    else
      {:error, "Enter the exact model ID from LM Studio."}
    end
  end

  def model_spec("hosted", model) do
    providers = ReqLLM.Providers.list() -- [:lmstudio, :ollama]

    with [provider, id] <- String.split(model, ":", parts: 2),
         true <- valid_id?(id),
         provider when not is_nil(provider) <-
           Enum.find(providers, &(Atom.to_string(&1) == provider)) do
      {:ok, {provider, id, []}}
    else
      _ -> {:error, "Use a supported ReqLLM model in provider:model format."}
    end
  end

  defp valid_id?(id), do: Regex.match?(~r/\A[A-Za-z0-9][A-Za-z0-9_.:@+\/-]*\z/, id)

  @impl true
  def init(nil) do
    opts = Application.fetch_env!(:jido_lab, __MODULE__)
    path = opts[:path]
    defaults = opts[:defaults]

    selection =
      with true <- is_binary(path),
           {:ok, json} <- File.read(path),
           {:ok, data} <- Jason.decode(json),
           {:ok, settings} <- validate(data) do
        settings
      else
        _ ->
          case validate(defaults) do
            {:ok, settings} -> settings
            {:error, _} -> @offline
          end
      end

    {:ok, %{path: path, selection: selection}}
  end

  @impl true
  def handle_call(:current, _from, state), do: {:reply, state.selection, state}

  def handle_call({:save, params}, _from, state), do: save_selection(params, state)

  def handle_call({:configure, params}, _from, state) do
    params = Map.put(params, "enabled", enabled?(state.selection))
    save_selection(params, state)
  end

  def handle_call({:set_enabled, true}, _from, %{selection: @offline} = state) do
    {:reply, {:error, "Save an inference model in Settings first."}, state}
  end

  def handle_call({:set_enabled, enabled}, _from, state) do
    save_selection(Map.put(state.selection, "enabled", enabled), state)
  end

  defp save_selection(params, state) do
    with {:ok, selection} <- validate(params),
         :ok <- persist(state.path, selection) do
      Phoenix.PubSub.broadcast(Jido.Lab.PubSub, @topic, {:inference_settings, selection})
      {:reply, {:ok, selection}, %{state | selection: selection}}
    else
      {:error, error} -> {:reply, {:error, error}, state}
    end
  end

  defp persist(nil, _selection), do: :ok

  defp persist(path, selection) do
    temporary = path <> ".tmp"

    with :ok <- File.mkdir_p(Path.dirname(path)),
         :ok <- File.write(temporary, Jason.encode!(selection) <> "\n"),
         :ok <- File.rename(temporary, path) do
      :ok
    else
      {:error, _} ->
        File.rm(temporary)
        {:error, "Could not save the model settings file."}
    end
  end
end
