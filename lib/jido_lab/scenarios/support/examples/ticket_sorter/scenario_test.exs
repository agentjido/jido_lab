defmodule Jido.Lab.TicketSorterTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase

  alias Jido.AgentServer
  alias Jido.Lab.{Runtime, TicketSorter}
  alias Jido.Lab.SupportDesk.CustomerAgent, as: Agent

  @moduletag :lab_verification

  test "malformed corrections and unknown tickets leave the committed revision unchanged" do
    assert :ok =
             Runtime.with_agent(Agent, fn agent ->
               assert {:ok, %{status: :committed}} =
                        AgentServer.call(
                          agent,
                          Agent.sort_signal!(%{tickets: [{"6", "Export crashes"}]})
                        )

               before = AgentServer.snapshot(agent)

               for input <- [%{"ticket" => "6"}, %{"ticket" => "missing", "label" => "bug"}] do
                 signal = Agent.correct_signal!(%{"input" => input})
                 assert {:ok, %{status: :failed}} = AgentServer.call(agent, signal)

                 after_failure = AgentServer.snapshot(agent)
                 assert after_failure.agent_revision == before.agent_revision
                 assert after_failure.agent.state == before.agent.state
               end

               :ok
             end)
  end

  test "shows six fixture labels, commits one correction, and rejects a stale click" do
    assert [
             %{
               "Initial review" => initial,
               "Corrected review" => corrected,
               "Revisions" => revisions
             }
           ] =
             run_default(TicketSorter)

    assert initial =~ """
           1. Login denied: access
           2. Refund request: billing
           3. Screen crashes: bug
           4. Password reset: access
           5. Invoice copy: billing
           6. Export crashes: bug
           """

    assert corrected ==
             String.replace(
               initial,
               "6. Export crashes: bug",
               "6. Export crashes: feature request"
             )

    assert revisions == "1 → 2"
  end
end
