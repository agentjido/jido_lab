defmodule Jido.Lab.EveTemplates.EveVoiceTemplateTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.EveTemplates.EveVoiceTemplate

  @moduletag :lab_verification

  test "the same spoken word leaves the request pending unless it is final user input in the call" do
    assert {:ok, proof} = EveVoiceTemplate.exercise()
    assert proof.prompt == "Say approve to schedule the reminder."
    assert proof.assistant_text == "approve"
    assert proof.user_text == "approve"

    for event <- [proof.proposed, proof.echoed, proof.foreign, proof.interim] do
      assert event.reminder.status == :pending
      assert event.schedules == 0
      assert event.deliveries == 0
    end

    assert proof.authorized.reminder.status == :scheduled
    assert proof.authorized.schedules == 1
    assert proof.replayed == proof.authorized
  end

  test "the Timer adapter schedules one signal and the virtual clock delivers it once on time" do
    assert {:ok, proof} = EveVoiceTemplate.exercise()
    reminder_id = proof.proposed.reminder.id
    due_at = ~U[2026-11-23 13:05:00Z]

    assert [job] = proof.timer.attempts
    assert job.delay_ms == 300_000
    assert DateTime.compare(job.due_at, due_at) == :eq
    assert job.signal.type == "lab.voice.reminder_due"
    assert job.signal.data == %{id: reminder_id, due_at: due_at, title: "Call Casey"}
    assert proof.early.reminder.status == :scheduled
    assert proof.early.deliveries == 0
    assert proof.due.reminder.status == :delivered
    assert proof.due.deliveries == 1
    assert proof.final == proof.due
    assert proof.timer.pending == %{}
    assert proof.timer.deliveries == [job]
  end
end
