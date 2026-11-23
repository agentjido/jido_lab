defmodule Jido.Lab.EveTemplates.EveVercelDrivesStarterTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase

  alias Jido.Lab.EveTemplates.EveVercelDrivesStarter

  @moduletag :lab_verification

  @initial "Rollout starts at 09:00 UTC."
  @updated "Rollout starts at 10:00 UTC."

  test "an old snapshot cannot publish and the approved revision appears in a later snapshot once" do
    initial = revision(@initial)
    updated = revision(@updated)
    note = "# Rollout review\n\n#{@updated}\nSource rollout.txt @ #{updated}\n"

    assert {:ok,
            %{
              first: %{
                draft: %{revision: ^initial},
                status: :stale_source,
                files: %{"rollout.txt" => @updated} = files,
                writes: []
              },
              fresh: %{
                draft: %{revision: ^updated, note: ^note},
                stale_approval: :review_mismatch,
                replay: :replayed
              },
              drive: %{
                head: %{content: @updated, revision: ^updated},
                files: %{"rollout.txt" => @updated, "rollout-review.md" => ^note} = saved,
                writes: [{"rollout-review.md", ^updated}]
              },
              remounted_note: ^note
            }} = EveVercelDrivesStarter.exercise()

    assert map_size(files) == 1
    assert map_size(saved) == 2
  end

  test "the workbench displays the updated citation and zero replay writes" do
    updated = revision(@updated)
    source = "rollout.txt @ #{updated}"
    note = "# Rollout review\n\n#{@updated}\nSource #{source}\n"

    assert [
             %{
               "Stale draft" => "Rejected · 0 writes",
               "Refreshed source" => ^source,
               "Saved file" => "rollout-review.md",
               "Saved note" => ^note,
               "Approval replay" => "No additional writes"
             }
           ] = run_default(EveVercelDrivesStarter)
  end

  defp revision(content),
    do: :sha256 |> :crypto.hash(content) |> Base.url_encode64(padding: false)
end
