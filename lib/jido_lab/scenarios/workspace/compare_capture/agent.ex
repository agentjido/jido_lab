defmodule Jido.Lab.CompareCapture.Agent do
  use Jido.Agent, name: "lab_capture_editor"

  alias Jido.Realm.Host, as: Realm

  routes do
    signal_source("/lab/compare-capture")

    route "lab.workspace.edit_input", as: :edit do
      action %{text: text},
        schema: Jido.Joi.object(%{text: Jido.Joi.string()}),
        context: context do
        with :ok <- Realm.write(context.workspace, "/input.txt", text), do: {:ok, %{text: text}}
      end

      state(:unchanged)
      reply("lab.workspace.input_edited", from: output())
    end
  end
end
