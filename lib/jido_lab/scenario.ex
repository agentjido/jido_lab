defmodule JidoLab.Scenario do
  @moduledoc "A code-defined lab exercise. Callbacks run in the process that owns the run."

  @type field :: %{
          required(:id) => String.t(),
          required(:label) => String.t(),
          required(:default) => String.t(),
          optional(:choices) => [String.t()]
        }
  @type evidence :: [{String.t(), String.t()}] | JidoLab.Evidence.t()
  @type operation :: (term() -> {:ok, term(), evidence()} | {:error, term()})
  @type entry :: %{
          required(:id) => String.t(),
          required(:chapter) => String.t(),
          required(:group) => String.t(),
          required(:title) => String.t(),
          required(:description) => String.t(),
          required(:fields) => [field()],
          optional(:guide) => String.t(),
          optional(:packages) => [String.t()],
          optional(:fixture) => String.t(),
          optional(:check_note) => String.t(),
          optional(:live_view) => module()
        }

  @callback definition() :: entry()
  @callback setup(%{String.t() => String.t()}) :: {:ok, term()} | {:error, term()}
  @callback steps() :: [{String.t(), operation()}]
  @callback commands() :: [{String.t(), String.t(), operation()}]
  @callback close(term()) :: :ok | {:error, term()}

  defmacro __using__(opts) do
    primary = __CALLER__.file
    dir = Path.dirname(primary)
    supporting = for path <- Keyword.get(opts, :sources, []), do: Path.expand(path, dir)
    paths = Enum.uniq([primary | supporting])

    files = Enum.map(paths, fn path -> {Path.basename(path), {:source, File.read!(path)}} end)

    if length(Enum.uniq_by(files, &elem(&1, 0))) != length(files) do
      raise ArgumentError, "Scenario source filenames must be distinct in #{primary}"
    end

    quote do
      @behaviour JidoLab.Scenario

      unquote_splicing(
        for path <- paths do
          quote do
            @external_resource unquote(path)
          end
        end
      )

      @doc false
      def source_files, do: unquote(Macro.escape(files))
    end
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
