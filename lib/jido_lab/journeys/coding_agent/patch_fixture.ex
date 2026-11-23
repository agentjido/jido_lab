defmodule Jido.Lab.Journeys.CodingAgent.PatchFixture do
  @moduledoc "The shared ReqLLM issue and offline inference script."
  use Jido.Lab.Inference.Fixture

  @old_text "value -> value || default"
  @new_text "value -> value"
  @test_source Path.join(__DIR__, "fixtures/map_access_test.exs.txt")
  @external_resource @test_source
  @test File.read!(@test_source)

  def regression_path, do: "test/map_access_test.exs"
  def regression_test, do: @test

  def caller_regression_test do
    String.replace(
      @test,
      "MapAccess.get_raw(%{flag: false}, :flag, :fallback)",
      "ReqLLM.get_flag(%{flag: false})",
      global: false
    )
  end

  def issue do
    """
    Search for "get_raw". In its atom-key clause, change one line so the
    non-nil branch returns its value directly, including false. Preserve
    the nil fallback and leave the string-key clause alone.
    """
  end

  def expected_change, do: "Replace `#{@old_text}` with `#{@new_text}`."
  def apply_fix(source), do: String.replace(source, @old_text, @new_text, global: false)

  def test_lookup(content, caller \\ nil) do
    directory = Path.join(System.tmp_dir!(), "jido-lab-regression-" <> Jido.Id.uuid7())

    with executable when is_binary(executable) <- System.find_executable("elixir"),
         :ok <- File.mkdir(directory) do
      try do
        source = Path.join(directory, "map_access.ex")
        tests = Path.join(directory, "map_access_test.exs")

        with :ok <- File.write(source, content),
             {:ok, caller_args, suite} <- stage_caller(directory, caller),
             :ok <- File.write(tests, suite) do
          args = ["--erl", "+S 2:2", "-r", source] ++ caller_args ++ [tests]

          {output, status} =
            System.cmd(executable, args,
              cd: directory,
              stderr_to_stdout: true
            )

          {:ok, %{status: status, output: output}}
        end
      after
        File.rm_rf(directory)
      end
    else
      nil -> {:error, :elixir_executable_unavailable}
      {:error, _} = error -> error
    end
  end

  defp stage_caller(_directory, nil), do: {:ok, [], regression_test()}

  defp stage_caller(directory, caller) do
    path = Path.join(directory, "req_llm.ex")
    with :ok <- File.write(path, caller), do: {:ok, ["-r", path], caller_regression_test()}
  end

  defp reply(%{role: :user}), do: {:tool, "glob", %{pattern: "**/*.ex"}}
  defp reply(%{name: "glob"}), do: {:tool, "grep", %{query: "def get_raw"}}

  defp reply(%{name: "grep", content: [%{text: text}]}) do
    case Jason.decode(text) do
      {:ok, %{"matches" => [%{"path" => path} | _]}} -> {:tool, "read", %{path: path}}
      _ -> {:error, :expected_search_match}
    end
  end

  defp reply(%{name: "read", content: [%{text: text}]}) do
    case Jason.decode(text) do
      {:ok, %{"path" => path, "revision" => revision}} ->
        {:tool, "edit",
         %{
           path: path,
           revision: revision,
           old_text: @old_text,
           new_text: @new_text
         }}

      _ ->
        {:error, :expected_source_revision}
    end
  end

  defp reply(%{name: "edit"}), do: {:text, "Applied the fix."}
  defp reply(_message), do: {:error, :unexpected_fixture_turn}
end
