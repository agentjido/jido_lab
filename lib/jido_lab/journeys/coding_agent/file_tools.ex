defmodule Jido.Lab.Journeys.CodingAgent.FileTools.Glob do
  @moduledoc "Lists files in the coding agent's work Realm."

  alias Jido.Joi
  alias Jido.Realm.Coding

  use Jido.Action,
    name: "glob",
    description: "List files matching a relative glob such as **/*.ex.",
    schema: Joi.object(%{pattern: Joi.string()})

  @impl true
  def run(params, context), do: Coding.Glob.run(Map.put(params, :realm, "work"), context)
end

defmodule Jido.Lab.Journeys.CodingAgent.FileTools.Grep do
  @moduledoc "Searches the coding agent's work Realm."

  alias Jido.Joi
  alias Jido.Realm.Coding

  use Jido.Action,
    name: "grep",
    description: "Find lines containing literal text across the repository.",
    schema: Joi.object(%{query: Joi.string() |> Joi.min(1) |> Joi.max(256)})

  @impl true
  def run(params, context), do: Coding.Grep.run(Map.put(params, :realm, "work"), context)
end

defmodule Jido.Lab.Journeys.CodingAgent.FileTools.Read do
  @moduledoc "Reads one file from the coding agent's work Realm."

  alias Jido.Joi
  alias Jido.Realm.Coding

  use Jido.Action,
    name: "read",
    description: "Read a relative file path. Keep the revision for edits.",
    schema: Joi.object(%{path: Joi.string()})

  @impl true
  def run(params, context), do: Coding.Read.run(Map.put(params, :realm, "work"), context)
end

defmodule Jido.Lab.Journeys.CodingAgent.FileTools.Edit do
  @moduledoc "Edits one file in the coding agent's work Realm."

  alias Jido.Joi
  alias Jido.Realm.Coding

  use Jido.Action,
    name: "edit",
    description: "Replace one exact text match using the revision from read.",
    schema:
      Joi.object(%{
        path: Joi.string(),
        revision: Joi.string(),
        old_text: Joi.string(),
        new_text: Joi.string()
      })

  @impl true
  def run(params, context), do: Coding.Edit.run(Map.put(params, :realm, "work"), context)
end
