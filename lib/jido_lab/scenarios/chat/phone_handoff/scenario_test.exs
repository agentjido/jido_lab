defmodule Jido.Lab.PhoneHandoffTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase

  alias Jido.Lab.PhoneHandoff

  @moduletag :lab_verification

  test "the interrupted transcript keeps the played words and emits one handoff frame" do
    assert {:ok, proof} = PhoneHandoff.exercise()

    assert [
             %{
               "type" => "text",
               "token" => "I can check your order and explain our delivery options.",
               "last" => true,
               "interruptible" => true
             },
             nil,
             nil,
             %{"type" => "end", "handoffData" => handoff},
             nil
           ] = proof.replies

    assert Jason.decode!(handoff) == %{
             "callRef" => "fixture-call-64",
             "reasonCode" => "operator-requested"
           }

    assert proof.phase == "handoff"

    assert proof.transcript == [
             %{speaker: "assistant", text: "I can check your order", interrupted_after_ms: 640},
             %{speaker: "caller", text: "Please connect me to a person."}
           ]
  end

  test "a regular caller response leaves the interrupted call open" do
    [setup, interrupt, partial, request, _duplicate] = PhoneHandoff.fixture_frames()
    ordinary = Map.put(request, "voicePrompt", "What is the delivery date?")

    assert {:ok, %{phase: "listening", replies: [%{"type" => "text"}, nil, nil, nil]} = proof} =
             PhoneHandoff.exercise([setup, interrupt, partial, ordinary])

    assert Enum.map(proof.transcript, & &1.text) == [
             "I can check your order",
             "What is the delivery date?"
           ]
  end

  test "the workbench shows the interrupted transcript and the handoff" do
    assert [
             %{
               "Assistant words heard" => "I can check your order",
               "Playback interrupted at" => "640 ms",
               "Final caller prompt" => "Please connect me to a person.",
               "Handoff frames" => "1 for fixture-call-64"
             }
           ] = run_default(PhoneHandoff)
  end
end
