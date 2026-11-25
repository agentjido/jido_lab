defmodule Jido.Lab.GoliathTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.Goliath

  alias Jido.Lab.Goliath.{AuditDesk, CollectSources, EvidenceWorker, Incident, Incidents, Review}

  test "the root map round-trips with all package declarations" do
    map = Goliath.definition_map()
    assert map.name == "goliath"
    assert Jido.Agent.define!(map) == Goliath.definition()

    plugins = Map.new(map.plugins, &{&1.provider, &1.data})
    assert %{connections: [_, _]} = plugins[Jido.Chat.Plugin]
    assert %{bindings: [_, _, _]} = plugins[Jido.Connect.Plugin]
    assert %{provider: :codex, sandbox_mode: :read_only} = plugins[Jido.Harness.Plugin]
    assert %{realms: [_, _, _]} = plugins[Jido.Realm.Plugin]

    assert %{flow: Review, reads: %{prior_decisions: _, related_runbooks: _}} =
             plugins[Jido.Memory.Plugin]

    assert Goliath.route_executable!("goliath.incident.open") in AshJido.Info.action_modules(
             Incident
           )

    assert Goliath.route_executable!("goliath.incident.lookup") in AshJido.Info.action_modules(
             Incidents
           )
  end

  test "the visual map resolves child agents and the flow graph without a running agent" do
    assert %{root: Goliath, agents: agents, flows: flows} = Goliath.visual_map()
    assert agents[Goliath] == Goliath.definition_map()
    assert MapSet.new(Map.keys(agents)) == MapSet.new([Goliath, AuditDesk, EvidenceWorker])
    assert MapSet.new(Map.keys(flows)) == MapSet.new([CollectSources, Review])

    assert %{
             components: %{
               "collect_sources" => %{call: %{target: CollectSources}},
               "decision" => _
             }
           } = flows[Review]

    assert %{components: %{"provider_reads" => %{kind: :parallel}}} = flows[CollectSources]
  end
end
