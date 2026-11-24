defmodule Jido.Lab.Journeys.CodingAgent.FileTools.Glob do
  @moduledoc "Lists files in the coding agent's work Realm."

  alias Jido.Joi
  alias Jido.Realm.Coding

  use Jido.Flow,
    name: "glob",
    description: "List files matching a relative glob such as **/*.ex.",
    schema: Joi.object(%{pattern: Joi.string()})

  flow do
    step("glob", action: Coding.Glob, params: %{pattern: input(:pattern), realm: "work"})
    output(result("glob"))
  end
end

defmodule Jido.Lab.Journeys.CodingAgent.FileTools.Grep do
  @moduledoc "Searches the coding agent's work Realm."

  alias Jido.Joi
  alias Jido.Realm.Coding

  use Jido.Flow,
    name: "grep",
    description: "Find lines containing literal text across the repository.",
    schema: Joi.object(%{query: Joi.string() |> Joi.min(1) |> Joi.max(256)})

  flow do
    step("grep", action: Coding.Grep, params: %{query: input(:query), realm: "work"})
    output(result("grep"))
  end
end

defmodule Jido.Lab.Journeys.CodingAgent.FileTools.Read do
  @moduledoc "Reads one file from the coding agent's work Realm."

  alias Jido.Joi
  alias Jido.Realm.Coding

  use Jido.Flow,
    name: "read",
    description: "Read a relative file path. Keep the revision for edits.",
    schema: Joi.object(%{path: Joi.string()})

  flow do
    step("read", action: Coding.Read, params: %{path: input(:path), realm: "work"})
    output(result("read"))
  end
end

defmodule Jido.Lab.Journeys.CodingAgent.FileTools.Edit do
  @moduledoc "Edits one file in the coding agent's work Realm."

  alias Jido.Joi
  alias Jido.Realm.Coding

  use Jido.Flow,
    name: "edit",
    description: "Replace one exact text match using the revision from read.",
    schema:
      Joi.object(%{
        path: Joi.string(),
        revision: Joi.string(),
        old_text: Joi.string(),
        new_text: Joi.string()
      })

  flow do
    step("edit",
      action: Coding.Edit,
      params: %{
        path: input(:path),
        revision: input(:revision),
        old_text: input(:old_text),
        new_text: input(:new_text),
        realm: "work"
      }
    )

    output(result("edit"))
  end
end
