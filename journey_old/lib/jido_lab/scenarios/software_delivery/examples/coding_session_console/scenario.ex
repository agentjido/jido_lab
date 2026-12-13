defmodule Jido.Lab.CodingSessionConsole do
  use Jido.Lab.Scenario,
    sources: [
      "../../agent.ex",
      "../../console.ex",
      "../../harness/acp_fixture.ex",
      "../../harness/fixture_acp.exs"
    ]

  alias Jido.Lab.Journeys.SoftwareDelivery.Agent

  alias Jido.AgentServer
  alias Jido.Harness.{Event, Session}
  alias Jido.Lab.{ACPFixture, Runtime, ScriptedReview}
  alias Jido.Lab.CodingSessionConsole.Console
  alias Jidoka.UI.Interaction

  @timeout 5_000

  @impl true
  def definition do
    %{
      id: "coding-session-console",
      primary_agent: %{
        module: Agent,
        file: "agent.ex",
        focus: ~s(route "lab.coding_session.deny")
      },
      summary: "Replay an interactive Harness session and deny a fixture write in Jidoka UI.",
      packages: ~w(jido jido_harness jidoka_ui),
      fixture: "Local ACP executable, interactive Harness session, and scripted evidence review"
    }
  end

  @impl true
  def steps, do: [{"Reconnect the console and deny the pending write", &prove/1}]

  def exercise do
    ACPFixture.with_executable(fn root, executable ->
      request = %{
        cwd: root,
        acp_path: executable,
        session_idle_timeout_ms: @timeout,
        turn_runtime_timeout_ms: @timeout,
        approval_timeout_ms: @timeout
      }

      with {:ok, session_id} <- Session.start(:opencode, request, owner: self()) do
        try do
          Agent.with_fixture(&check_session(&1, session_id, root),
            state: %{session_id: session_id}
          )
        after
          Session.close(session_id)
          Session.prune(session_id)
        end
      end
    end)
  end

  defp check_session(agent, session_id, root) do
    owner = AgentServer.snapshot(agent).agent_address

    with {:ok, _event} <- await_event(session_id, :session_ready),
         {:ok, turn_id} <- Session.send_message(session_id, "approval"),
         {:ok, request} <- await_event(session_id, :approval_requested),
         {:ok, opening} <- Session.replay(session_id),
         {:ok, _first_surface, before} <- Console.render(owner, opening, request),
         {:ok, ^opening} <- Session.replay(session_id),
         {:ok, surface, ^before} <- Console.render(owner, opening, request),
         {:ok, ^owner, signal} <- Interaction.route(Console.denial(surface), surface),
         {:ok, ^agent} <- Jido.resolve_agent(Runtime, owner),
         {:ok, %{status: :committed, reply: %{data: %{decision: :denied}}}} <-
           AgentServer.call(agent, signal),
         {:ok, %{status: :completed, text: text}} <- Session.await(session_id, turn_id, @timeout),
         {:ok, final} <- Session.replay(session_id),
         true <- denied?(final, request.request_id),
         {:ok, "reject-once"} <- File.read(Path.join(root, "permission-result.txt")),
         false <- File.exists?(Path.join(root, "notes.txt")) do
      {:ok,
       %{restored: before, provider_text: text, decision: "reject-once", protected_file: "absent"}}
    else
      other -> {:error, {:unexpected_session_console_result, other}}
    end
  end

  defp await_event(session_id, type) do
    with {:ok, stream} <- Session.stream(session_id, poll_interval_ms: 20) do
      case Enum.find(stream, &(&1.type == type)) do
        %Event{} = event -> {:ok, event}
        nil -> {:error, {:session_event_missing, type}}
      end
    end
  end

  defp denied?(events, id) do
    Enum.any?(events, fn
      %Event{type: :approval_resolved, request_id: ^id, payload: %{"decision" => "deny"}} -> true
      _ -> false
    end)
  end

  defp prove(state) do
    with {:ok, evidence} <- exercise(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check whether the reconnected console shows the permission and the provider records a denial.",
             evidence,
             "The provider received the denial and left the protected file absent."
           ) do
      {:ok, state,
       [
         {"Reconnected console", evidence.restored},
         {"Provider result", evidence.provider_text},
         {"Protected file", evidence.protected_file},
         {"Scripted model review", review}
       ]}
    end
  end
end
