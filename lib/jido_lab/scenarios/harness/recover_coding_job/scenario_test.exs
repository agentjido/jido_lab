defmodule Jido.Lab.RecoverCodingJobTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.RecoverCodingJob

  @moduletag :lab_verification

  test "the replacement host accepts one staged artifact for the approved revision" do
    assert [
             %{
               "Job status" => "accepted",
               "Accepted artifact" => "/proposal.patch",
               "Approved revision" => revision
             }
           ] = run_default(RecoverCodingJob)

    assert revision == Base.encode16(:crypto.hash(:sha256, "# Project\n"), case: :lower)
  end

  test "the Ash action leaves the artifact staged if the approved input changes" do
    assert {:ok, %{status: :staged, result: :rejected, artifact: "/proposal.patch"}} =
             RecoverCodingJob.exercise(change_input: true)
  end
end
