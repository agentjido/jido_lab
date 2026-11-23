defmodule Jido.Lab.ACPFixture do
  @moduledoc "Owns a temporary copy of the Harness ACP test executable."

  @script Path.join(__DIR__, "fixture_acp.exs")
  @launcher """
  #!/bin/sh
  exec elixir --erl '+S 2:2 +B d' "$0.exs" "$@"
  """

  def with_executable(run) do
    root = Path.join(System.tmp_dir!(), "lab-acp-#{Jido.Id.uuid7()}")

    with :ok <- File.mkdir(root) do
      try do
        executable = Path.join(root, "fixture-acp")

        with :ok <- File.cp(@script, executable <> ".exs"),
             :ok <- File.write(executable, @launcher),
             :ok <- File.chmod(executable, 0o700) do
          run.(root, executable)
        end
      after
        File.rm_rf(root)
      end
    end
  end

  def elixir(directory, args) do
    System.cmd("elixir", ["--erl", "+S 2:2" | args], cd: directory, stderr_to_stdout: true)
  end

  def git(directory, args) do
    config = [
      "-c",
      "core.hooksPath=/dev/null",
      "-c",
      "init.templateDir=",
      "-c",
      "commit.gpgsign=false",
      "-c",
      "user.name=Lab Fixture",
      "-c",
      "user.email=fixture@example.invalid"
    ]

    case System.cmd("git", config ++ args,
           cd: directory,
           env: [{"GIT_CONFIG_GLOBAL", "/dev/null"}, {"GIT_CONFIG_NOSYSTEM", "1"}],
           stderr_to_stdout: true
         ) do
      {output, 0} -> {:ok, output}
      {output, status} -> {:error, {:fixture_git_failed, List.first(args), status, output}}
    end
  end
end
