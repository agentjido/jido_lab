defmodule Jido.Lab.AgentRegistry do
  use Jido.Lab.Scenario

  alias Jido.Lab.Runtime
  alias Jido.Realm.Host, as: Realm
  alias __MODULE__.{Agent, Installer, Model}

  @impl true
  def definition do
    %{
      id: "agent-registry",
      primary_agent: %{
        module: Jido.Lab.AgentRegistry.Agent,
        file: "agent.ex",
        focus: "defmodule Jido.Lab.AgentRegistry.Agent do"
      },
      summary: "Install the same agent manifest in two sandboxes and apply its tool scope.",
      packages: ~w(jido jido_ai jido_realm),
      fixture: "Local agent manifest, two file sandboxes, and scripted ReAct calls",
      source_url: "https://github.com/vercel/eve/discussions/2091"
    }
  end

  @impl true
  def steps, do: [{"Verify two installs and enforce the declared tool scope", &prove/1}]

  def exercise(mode \\ :fixed) do
    files = Installer.fixture_files(mode)

    with {:ok, first} <- in_sandbox(files), {:ok, second} <- in_sandbox(files) do
      {:ok, [first, second]}
    end
  end

  defp in_sandbox(files) do
    with {:ok, workspace} <- Realm.open(policy: :full_access) do
      try do
        case Installer.install(workspace, files) do
          :ok -> review_install(workspace)
          {:error, reason} -> inspect_rejection(workspace, reason)
        end
      after
        Realm.close(workspace)
      end
    end
  end

  defp inspect_rejection(workspace, reason) do
    with {:ok, entries} <- Realm.list(workspace) do
      {:ok, %{status: :rejected, error: reason, paths: paths(entries)}}
    end
  end

  defp review_install(workspace) do
    with {:ok, install} <- Installer.inspect_install(workspace),
         {:ok, result} <- Runtime.with_agent(Agent, &exercise_tools(&1, workspace, install)),
         {:ok, entries} <- Realm.list(workspace) do
      {:ok,
       Map.merge(result, Map.merge(install, %{sandbox: workspace.id, paths: paths(entries)}))}
    end
  end

  defp exercise_tools(agent, workspace, install) do
    read = %{input: "Read the installed guide."}
    write = %{input: "Write a report draft.", limits: %{model_calls: 1}}

    with {:ok, %{status: :committed, reply: %{data: %{status: :completed, output: guide}}}} <-
           ask(agent, workspace, install, read),
         {:ok,
          %{
            status: :committed,
            reply: %{data: %{status: :blocked, tool_calls: 0, session_entries: entries}}
          }} <-
           ask(agent, workspace, install, write),
         %{"output_reason" => denied} <- rejected_write(entries) do
      {:ok, %{status: :installed, guide: guide, denied: denied}}
    else
      other -> {:error, {:unexpected_registry_tool_result, other}}
    end
  end

  defp rejected_write(entries) do
    Enum.find_value(entries, fn
      %{
        "payload" =>
          %{
            "output_allowed" => false,
            "outcome" => %{"tool_calls" => [%{"name" => "write_draft"}]}
          } = payload
      } ->
        payload

      _entry ->
        nil
    end)
  end

  defp ask(agent, workspace, install, request) do
    options = %{instructions: install.instructions, tool_policy: %{visible: install.tools}}
    signal = Agent.request_signal!(Map.merge(request, options))

    Jido.AgentServer.call(agent, signal,
      context: %{jido_ai_inference_client: Model, workspace: workspace}
    )
  end

  defp paths(entries), do: Enum.map(entries, & &1.path)

  defp prove(state) do
    with {:ok,
          [
            %{sandbox: first, files: files, version: version, tools: tools, guide: guide},
            %{sandbox: second, files: files, version: version, tools: tools, guide: guide}
          ]} <- exercise(),
         true <- first != second do
      checksums =
        Enum.map_join(Enum.sort(files), "\n", fn {path, digest} -> "#{path} · #{digest}" end)

      {:ok, state,
       [
         {"Installed manifest", "weekly-report v#{version} in 2 sandboxes"},
         {"Matching SHA-256 checksums", checksums},
         {"Allowed tool", Enum.join(tools, ", ")},
         {"Blocked tool", "write_draft"},
         {"Scripted agent answer", guide}
       ]}
    else
      other -> {:error, {:unexpected_registry_evidence, other}}
    end
  end
end
