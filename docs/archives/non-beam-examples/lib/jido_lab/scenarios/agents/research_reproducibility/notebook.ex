defmodule Jido.Lab.ResearchReproducibility.Notebook do
  import SweetXml

  alias Jido.Realm.Host, as: Realm

  @data_path Path.join(__DIR__, "observations.json")
  @external_resource @data_path
  @rows @data_path |> File.read!() |> Jason.decode!()
  @script_path Path.join(__DIR__, "render.mjs")
  @external_resource @script_path
  @script File.read!(@script_path)

  def observations, do: @rows
  def script, do: @script

  def reproduce(@script, rows) do
    root = Path.join(System.tmp_dir!(), "lab-research-#{Jido.Id.uuid7()}")

    with :ok <- File.mkdir(root) do
      try do
        with {:ok, first} <- render(Path.join(root, "first"), @script, Jason.encode!(rows)),
             {:ok, second} <- render(Path.join(root, "replay"), first.script, first.data) do
          {:ok,
           %{
             script: first.script,
             data: first.data,
             figure: first.figure,
             replay_figure: second.figure,
             figure_sha: sha(first.figure),
             replay_sha: sha(second.figure)
           }}
        end
      after
        File.rm_rf(root)
      end
    end
  end

  def reproduce(_script, _rows), do: {:error, :unexpected_script}

  def grade(%{figure: svg, replay_figure: svg}, rows) do
    expected =
      rows
      |> Enum.group_by(& &1["workflow"], & &1["minutes"])
      |> Enum.map(fn {workflow, values} ->
        minutes = Enum.sum(values) / length(values)
        %{workflow: workflow, minutes: minutes, width: minutes * 13}
      end)
      |> Enum.sort_by(& &1.workflow)

    with {:ok, actual} <- marks(svg) do
      if actual == expected,
        do: {:ok, actual},
        else: {:error, {:wrong_figure_marks, actual, expected}}
    end
  end

  def grade(_figures, _rows), do: {:error, :figure_bytes_changed_on_replay}

  defp render(directory, script, data) do
    with :ok <- File.mkdir(directory),
         {:ok, realm} <-
           Realm.open(adapter: Jido.VFS.Adapter.Local, adapter_opts: [prefix: directory]) do
      try do
        with :ok <- Realm.write(realm, "/analysis.mjs", script),
             :ok <- Realm.write(realm, "/observations.json", data),
             :ok <- execute(directory),
             {:ok, saved_script} <- Realm.read(realm, "/analysis.mjs"),
             {:ok, saved_data} <- Realm.read(realm, "/observations.json"),
             {:ok, figure} <- Realm.read(realm, "/figure.svg") do
          {:ok, %{script: saved_script, data: saved_data, figure: figure}}
        end
      after
        Realm.close(realm)
      end
    end
  end

  defp execute(directory) do
    runtime = Application.app_dir(:jido_lab, "priv/lab_research")

    if node = System.find_executable("node") do
      case System.cmd(node, ["analysis.mjs", "observations.json", "figure.svg", runtime],
             cd: directory,
             stderr_to_stdout: true
           ) do
        {_output, 0} -> :ok
        {output, _status} -> {:error, {:notebook_process, String.trim(output)}}
      end
    else
      {:error, :node_required_for_notebook}
    end
  end

  defp marks(svg) do
    bars =
      xpath(
        svg,
        ~x"//*[local-name()='path'][@aria-roledescription='rect mark']"l,
        description: ~x"./@aria-label"s,
        geometry: ~x"./@d"s
      )

    parsed =
      Enum.map(bars, fn bar ->
        with [workflow, minutes] <-
               Regex.run(~r/^([[:alpha:]]+) (\d+(?:\.\d+)?) minutes$/, bar.description,
                 capture: :all_but_first
               ),
             [width] <-
               Regex.run(~r/^M0,[\d.]+h([\d.]+)v/, bar.geometry, capture: :all_but_first),
             {minutes, ""} <- Float.parse(minutes),
             {width, ""} <- Float.parse(width) do
          %{workflow: workflow, minutes: minutes, width: width}
        end
      end)

    if Enum.all?(parsed, &is_map/1),
      do: {:ok, Enum.sort_by(parsed, & &1.workflow)},
      else: {:error, :invalid_figure_mark}
  end

  defp sha(bytes), do: :crypto.hash(:sha256, bytes) |> Base.encode16(case: :lower)
end
