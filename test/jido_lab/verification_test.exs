defmodule Jido.Lab.VerificationTest do
  use ExUnit.Case, async: true

  alias Jido.Lab.Verification

  @tag :tmp_dir
  test "skipped tests do not produce a passing verdict", %{tmp_dir: directory} do
    file = Path.join(directory, "skipped_test.exs")

    File.write!(file, """
    defmodule Jido.Lab.SkippedVerificationFixture do
      use ExUnit.Case

      @tag :lab_verification
      @tag :skip
      test "skip the fixture check", do: flunk()
    end
    """)

    assert %{status: :error, output: output, checks: [%{"status" => "Skipped"}]} =
             Verification.run([file])

    assert output =~ "No selected tests ran."
  end
end
