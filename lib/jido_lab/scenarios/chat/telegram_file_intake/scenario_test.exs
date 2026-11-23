defmodule Jido.Lab.TelegramFileIntake.ScenarioTest do
  use ExUnit.Case, async: false

  import Jido.Lab.ScenarioCase

  @moduletag :lab_verification

  test "recovers the pending import and retains a single file and receipt" do
    assert [
             %{"State" => "Pending", "Realm file" => path},
             %{"State" => "Completed", "Telegram receipt" => "900"},
             %{"Case status" => summary, "Other chat" => "Denied"},
             %{"Import records" => "1", "Realm files" => "1"}
           ] = run_default(Jido.Lab.TelegramFileIntake)

    assert summary == "Evidence import complete. Inventory checked. (#{path})"
  end
end
