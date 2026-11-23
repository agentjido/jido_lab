defmodule Jido.Lab.GitHubIssueDigestTest do
  use ExUnit.Case, async: true

  import Jido.Lab.ScenarioCase
  alias Jido.Lab.GitHubIssueDigest

  @moduletag :lab_verification

  test "the issue digest cites both open issues and the denied connection never calls GitHub" do
    assert [
             %{
               "Issue digest" =>
                 "#41 Fix the footer (https://github.test/example/lab/issues/41)\n#42 Update the guide (https://github.test/example/lab/issues/42)",
               "Rejected provider calls" => "0"
             }
           ] = run_default(GitHubIssueDigest)
  end
end
