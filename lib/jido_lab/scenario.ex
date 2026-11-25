defmodule Jido.Lab.Scenario do
  @moduledoc """
  A Lab exercise or planned outline. Runnable callbacks execute in the process
  that owns the run.

  Supply catalog metadata with the `definition:` option or a
  `definition/0` callback. Use `Jido.Lab.Scenario.Step` to declare a signal and
  an observation for one step.
  """

  @type field :: %{
          required(:id) => String.t(),
          required(:label) => String.t(),
          required(:default) => String.t(),
          optional(:choices) => [String.t()]
        }
  @type evidence :: [{String.t(), String.t()}] | Jido.Lab.Evidence.t()
  @type operation :: (term() -> {:ok, term(), evidence()} | {:error, term()})
  @type entry :: %{
          required(:id) => String.t(),
          required(:summary) => String.t(),
          optional(:primary_agent) => %{
            required(:module) => module(),
            required(:file) => String.t(),
            optional(:focus) => String.t()
          },
          optional(:fields) => [field()],
          optional(:packages) => [String.t()],
          optional(:fixture) => String.t(),
          optional(:inference) => :lab_settings | :fixture,
          optional(:check_note) => String.t(),
          optional(:trace) => boolean(),
          optional(:verification_note) => String.t(),
          optional(:verification_tag) => :lab_verification | :stress,
          optional(:live_view) => module()
        }

  @callback definition() :: entry()
  @callback setup(%{String.t() => String.t()}) :: {:ok, term()} | {:error, term()}
  @type step :: (term() -> {:ok, term(), evidence()} | :await_command | {:error, term()})
  @callback steps() ::
              [Jido.Lab.Scenario.Step.t() | {String.t(), step() | Jido.Lab.SignalStep.t()}]
  @callback commands() :: [{String.t(), String.t(), operation()}]
  @callback close(term()) :: :ok | {:error, term()}

  @project_root Path.expand("../..", __DIR__)
  @source_patterns ~w(*.ex *.exs *.heex *.md *.livemd *.json *.txt *.csv *.yaml *.yml)

  defmacro __using__(opts) do
    primary = __CALLER__.file
    directory = Path.dirname(primary)
    relative = Path.relative_to(directory, @project_root)
    ["lib", "jido_lab", "journeys", _journey, "cases", _scenario] = Path.split(relative)
    true = Path.basename(primary) == "scenario.ex"

    readme = Path.join(directory, "README.md")
    ["# " <> title | body] = readme |> File.read!() |> String.split("\n", parts: 2)

    local = local_sources(directory)

    shared =
      Enum.map(Keyword.get(opts, :sources, []), fn
        {name, path} -> {name, Path.expand(path, directory)}
        path -> {Path.basename(path), Path.expand(path, directory)}
      end)

    named_paths = Enum.map(Enum.uniq([primary | local]), &{Path.basename(&1), &1}) ++ shared

    files =
      for {name, path} <- named_paths, path != readme do
        {name, {:source, File.read!(path), path}}
      end

    if length(Enum.uniq_by(files, &elem(&1, 0))) != length(files) do
      raise ArgumentError, "Scenario source filenames must be distinct in #{primary}"
    end

    tests =
      for path <- local,
          String.ends_with?(path, "_test.exs"),
          do: Path.relative_to(path, @project_root)

    kind = Keyword.get(opts, :status, :runnable)
    runtime = runtime_callbacks(kind, tests, primary)
    definition = definition_callback(opts, kind)

    example = %{
      kind: kind,
      directory: relative,
      title: String.trim(title),
      guide: body |> Enum.join() |> String.trim(),
      files: files,
      tests: tests
    }

    quote do
      unquote_splicing(
        for {_name, path} <- named_paths do
          quote do
            @external_resource unquote(path)
          end
        end
      )

      @doc false
      def __lab_example__, do: unquote(Macro.escape(example))

      @doc false
      def __mix_recompile__? do
        Jido.Lab.Scenario.local_sources(unquote(directory)) != unquote(local)
      end

      unquote(runtime)
      unquote(definition)
    end
  end

  defp definition_callback(opts, kind) do
    case Keyword.fetch(opts, :definition) do
      {:ok, definition} ->
        impl = if kind == :runnable, do: quote(do: @impl(true))

        quote do
          @lab_definition unquote(definition)
          unquote(impl)
          def definition, do: @lab_definition
        end

      :error ->
        nil
    end
  end

  defp runtime_callbacks(:planned, _tests, _path), do: nil

  defp runtime_callbacks(:runnable, [], path) do
    raise ArgumentError, "Add at least one colocated ExUnit test for #{path}"
  end

  defp runtime_callbacks(:runnable, [_ | _], _path) do
    quote do
      @behaviour Jido.Lab.Scenario

      @impl true
      def setup(_inputs), do: {:ok, nil}

      @impl true
      def commands, do: []

      @impl true
      def close(_state), do: :ok

      defoverridable setup: 1, commands: 0, close: 1
    end
  end

  @doc false
  def local_sources(directory) do
    @source_patterns
    |> Enum.flat_map(&Path.wildcard(Path.join([directory, "**", &1])))
    |> Enum.filter(&File.regular?/1)
    |> Enum.reject(&(Path.basename(&1) == "AGENTS.md"))
    |> Enum.sort()
  end

  def defaults(fields), do: Map.new(fields, &{&1.id, &1.default})

  def validate(fields, params) do
    Enum.reduce_while(fields, {:ok, %{}}, fn field, {:ok, config} ->
      value = params[field.id]

      if valid?(value, field) do
        {:cont, {:ok, Map.put(config, field.id, value)}}
      else
        {:halt, {:error, "Check the value for #{field.label}."}}
      end
    end)
  end

  defp valid?(value, %{choices: choices}), do: value in choices

  defp valid?(value, _) do
    is_binary(value) and byte_size(value) <= 240 and String.trim(value) != ""
  end
end
