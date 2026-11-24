defmodule Jido.Lab.Verification do
  @moduledoc "Runs the selected example's ExUnit checks in a separate Mix process."

  @project_root Path.expand("../..", __DIR__)
  @timeout_ms 180_000
  @output_limit 32_000

  def run(test_files, tag \\ :lab_verification)

  def run([_ | _] = test_files, tag) when tag in [:lab_verification, :stress] do
    mix = System.find_executable("mix")

    if mix && File.regular?(Path.join(@project_root, "mix.exs")) do
      port =
        Port.open({:spawn_executable, mix}, [
          :binary,
          :exit_status,
          :stderr_to_stdout,
          args:
            ["test", "--only", Atom.to_string(tag)] ++
              ~w(--no-color --formatter ExUnit.CLIFormatter --formatter Jido.Lab.VerificationFormatter) ++
              test_files,
          cd: @project_root,
          env: [{~c"MIX_ENV", ~c"test"}, {~c"MIX_TEST_PARTITION", false}, {~c"PHX_SERVER", false}]
        ])

      collect(port, System.monotonic_time(:millisecond) + @timeout_ms, "")
    else
      %{status: :error, output: "Verification requires a Lab checkout with Mix on PATH."}
    end
  rescue
    error in [ArgumentError, ErlangError] ->
      %{status: :error, output: "Could not start Mix. #{Exception.message(error)}"}
  end

  defp collect(port, deadline, output) do
    remaining = max(0, deadline - System.monotonic_time(:millisecond))

    receive do
      {^port, {:data, data}} ->
        combined = output <> data
        start = max(0, byte_size(combined) - @output_limit)
        collect(port, deadline, binary_part(combined, start, byte_size(combined) - start))

      {^port, {:exit_status, status}} ->
        {output, checks} = extract_checks(String.replace_invalid(output))

        result(status, output, checks)
    after
      remaining ->
        Port.close(port)

        %{
          status: :error,
          output: String.replace_invalid(output) <> "\nVerification timed out after 3 minutes."
        }
    end
  end

  defp result(0, output, checks) do
    if Enum.any?(checks, &match?(%{"status" => "Passed"}, &1)) do
      %{status: :passed, output: output, checks: checks}
    else
      %{status: :error, output: output <> "\nNo selected tests ran.", checks: checks}
    end
  end

  defp result(_exit_status, output, checks),
    do: %{status: :failed, output: output, checks: checks}

  defp extract_checks(output) do
    case Regex.run(~r/^JIDO_LAB_TEST_SUMMARY (.*)\n/m, output) do
      [line, encoded] ->
        checks =
          case Jason.decode(encoded) do
            {:ok, checks} when is_list(checks) -> checks
            _ -> []
          end

        {String.replace(output, line, "", global: false), checks}

      nil ->
        {output, []}
    end
  end
end
