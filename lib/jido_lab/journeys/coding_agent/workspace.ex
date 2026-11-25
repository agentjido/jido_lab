defmodule Jido.Lab.Journeys.CodingAgent.Workspace do
  @moduledoc "Hosts an isolated ReqLLM source fixture in the agent's work Realm."

  alias Jido.Lab.{Inference, Runtime}
  alias Jido.Lab.Journeys.CodingAgent.Agent
  alias Jido.Lab.Scenario.Trace
  alias Jido.Realm
  alias Jido.Realm.{Placement, Plugin, Profile, Session}

  @source Path.join(__DIR__, "fixtures/map_access.ex.txt")
  @external_resource @source
  @target "lib/req_llm/map_access.ex"
  @files %{@target => File.read!(@source), "lib/req_llm.ex" => "defmodule ReqLLM do\nend\n"}
  @model_options [temperature: 0.0, max_tokens: 768, receive_timeout: 20_000, max_retries: 0]

  def target, do: @target
  def baseline_source, do: @files[@target]

  def start(opts \\ []) do
    files = Map.merge(@files, Keyword.get(opts, :files, %{}))
    grants = Keyword.get(opts, :grants, [:read, :write])
    session_opts = Keyword.get(opts, :session, [])

    with {:ok, profile} <- Profile.resolve(:program),
         {:ok, session} <-
           session_opts
           |> Keyword.put_new(:provider, {Placement, :memory})
           |> Keyword.put(:owner, self())
           |> Session.start_link() do
      case prepare(session, profile, files, grants, Keyword.get(opts, :agent, [])) do
        {:ok, _} = ready ->
          ready

        {:error, _} = error ->
          release(session, profile)
          error
      end
    end
  end

  defp prepare(session, profile, files, grants, agent_opts) do
    binding = %{target: {:session, session, profile}, grants: Enum.uniq([:read, :write | grants])}
    host = %{plugin_inputs: %{Plugin => %{runtime: %{bindings: %{"work" => binding}}}}}
    paths = Map.keys(files)

    with {:ok, lease} <- Session.open(session, profile),
         :ok <- seed(host, files),
         {:ok, before} <- observe(%{host: host, paths: paths}),
         :ok <- check_baseline(before, files),
         {:ok, agent} <- start_agent(%{session: session, grants: grants}, Agent, agent_opts) do
      {:ok,
       %{
         agent: agent,
         host: host,
         session: session,
         profile: profile,
         grants: grants,
         id: lease.id,
         capabilities: lease.capabilities,
         paths: paths,
         before: before
       }}
    end
  end

  def start_agent(workspace, definition, opts \\ []) do
    work = [session: workspace.session, grants: workspace.grants]

    opts =
      Keyword.merge(opts,
        turn_timeout: 250_000,
        plugin_runtime_options: [{Plugin, bindings: %{work: work}}]
      )

    Runtime.start_agent(definition, opts)
  end

  def read(workspace, path), do: Realm.file(workspace.host, :work, :read_revision, path)

  def agent_file(context, operation, path, input \\ nil) do
    params = %{realm: :work, path: path}

    params =
      case {operation, input} do
        {:replace_text, {revision, _old, _new}} -> Map.put(params, :expected_revision, revision)
        _ -> params
      end

    Trace.operation(context, "Realm.#{operation}", params, fn ->
      Realm.file(context, :work, operation, path, input)
    end)
  end

  def write(workspace, path, content), do: Realm.file(workspace.host, :work, :edit, path, content)

  def inference(fixture) do
    case Inference.agent_options(@model_options) do
      {:ok, model, options} ->
        inference(model, options, model)

      {:error, :offline} ->
        %{request: %{}, inference: "Offline fixture", call_options: inference_options(fixture)}
    end
  end

  def inference(model, options, label) do
    %{
      request: %{model: model, options: Map.new(Keyword.merge(@model_options, options))},
      inference: label,
      call_options: [context: %{}, timeout: 260_000]
    }
  end

  def inference_options(fixture),
    do: [context: %{jido_ai_inference_client: fixture}, timeout: 260_000]

  def check_unchanged(workspace) do
    case observe(workspace) do
      {:ok, observed} when observed == workspace.before -> :ok
      {:ok, _observed} -> {:error, :fixture_files_changed}
      {:error, _reason} = error -> error
    end
  end

  def observe(workspace) do
    Enum.reduce_while(workspace.paths, {:ok, %{}}, fn path, {:ok, observed} ->
      case read(workspace, path) do
        {:ok, file} -> {:cont, {:ok, Map.put(observed, path, file)}}
        {:error, reason} -> {:halt, {:error, {:observe_file, path, reason}}}
      end
    end)
  end

  def close(workspace) do
    try do
      Runtime.stop_agent(workspace.agent)
    after
      release(workspace.session, workspace.profile)
    end
  end

  defp seed(host, files) do
    directories =
      files
      |> Map.keys()
      |> Enum.flat_map(fn path ->
        path |> Path.dirname() |> Path.split() |> Enum.scan(&Path.join(&2, &1))
      end)
      |> Enum.reject(&(&1 == "."))
      |> Enum.uniq()
      |> Enum.sort()

    operations =
      Enum.map(directories, &{:mkdir, &1, nil}) ++
        Enum.map(files, fn {path, source} -> {:create, path, source} end)

    Enum.reduce_while(operations, :ok, fn {operation, path, source}, :ok ->
      case Realm.file(host, :work, operation, path, source) do
        {:ok, _} -> {:cont, :ok}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp check_baseline(before, files) do
    observed = Map.new(before, fn {path, file} -> {path, file.content} end)
    if observed == files, do: :ok, else: {:error, :unexpected_baseline}
  end

  defp release(session, profile) do
    try do
      Session.close(session, profile)
    after
      GenServer.stop(session)
    end
  end
end
