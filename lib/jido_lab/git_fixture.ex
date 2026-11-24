defmodule Jido.Lab.GitFixture do
  @moduledoc "Temporary local Git history for Lab cases."

  @git_config [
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

  def start(files) do
    root = Path.join(System.tmp_dir!(), "jido-lab-git-" <> Jido.Id.uuid7())

    with :ok <- File.mkdir(root) do
      case seed(root, files) do
        {:ok, _root, _commit} = ready ->
          ready

        {:error, _} = error ->
          close(root)
          error
      end
    end
  end

  defp seed(root, files) do
    with {:ok, _} <- git(root, ["init", "--initial-branch=main"]),
         {:ok, base} <- commit(root, files, "Seed ReqLLM fixture"),
         {:ok, _} <- git(root, ["switch", "-c", "candidate"]) do
      {:ok, root, base}
    end
  end

  def commit(root, files, message) do
    with :ok <- write_files(root, files),
         {:ok, _} <- git(root, ["add", "--all"]),
         {:ok, _} <- git(root, ["commit", "-m", message]) do
      resolve(root, "HEAD")
    end
  end

  def resolve(root, ref) do
    with {:ok, commit} <-
           git(root, ["rev-parse", "--verify", "--end-of-options", ref <> "^{commit}"]),
         do: {:ok, String.trim(commit)}
  end

  def read(root, commit, path), do: git(root, ["show", commit <> ":" <> path])
  def changed_paths(root, base, commit), do: git(root, ["diff", "--name-only", base, commit])

  def clean(root) do
    case git(root, ["status", "--porcelain"]) do
      {:ok, ""} -> :ok
      {:ok, _} -> {:error, :checkout_has_local_changes}
      error -> error
    end
  end

  def close(root), do: File.rm_rf(root)

  defp write_files(root, files) do
    Enum.reduce_while(files, :ok, fn {relative, content}, :ok ->
      path = Path.join(root, relative)

      with :ok <- File.mkdir_p(Path.dirname(path)),
           :ok <- File.write(path, content) do
        {:cont, :ok}
      else
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  defp git(root, args) do
    env = [
      {"GIT_CONFIG_GLOBAL", "/dev/null"},
      {"GIT_CONFIG_NOSYSTEM", "1"},
      {"GIT_DIR", nil},
      {"GIT_WORK_TREE", nil},
      {"GIT_INDEX_FILE", nil}
    ]

    case System.cmd("git", @git_config ++ args, cd: root, env: env, stderr_to_stdout: true) do
      {output, 0} -> {:ok, output}
      {output, status} -> {:error, {:fixture_git_failed, hd(args), status, output}}
    end
  end
end
