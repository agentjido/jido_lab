defmodule Jido.Lab.Evidence do
  @moduledoc """
  Optional presentation details for a scenario result.

  Scenarios can return plain label/value pairs or an Evidence struct. A source
  reference names a declared scenario file and can identify a line by its text.
  """

  @type source :: %{required(:file) => String.t(), optional(:focus) => String.t()}
  @type t :: %__MODULE__{
          summary: String.t() | nil,
          values: [{String.t(), String.t()}],
          source: source() | nil
        }

  defstruct [:summary, :source, values: []]

  def normalize(%__MODULE__{} = block, _fallback), do: block

  def normalize(values, fallback) when is_list(values),
    do: %__MODULE__{values: values, source: fallback}
end
