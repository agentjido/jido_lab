defmodule Jido.Lab.SharedBoard.Agent do
  use Jido.Agent, name: "lab_board_worker"

  alias Jido.Realm.Host, as: Realm

  routes do
    signal_source("/lab/shared-board")

    route "lab.board.post", as: :post do
      action %{observation: observation},
        schema: Jido.Joi.object(%{observation: Jido.Joi.string()}),
        context: context do
        with :ok <- Realm.write(context.workspace, "/observer.txt", observation) do
          {:ok, %{observation: observation}}
        end
      end

      state(:unchanged)
      reply("lab.board.posted", from: output())
    end

    route "lab.board.review", as: :review do
      action %{}, context: context do
        with {:ok, observation} <- Realm.read(context.workspace, "/observer.txt"),
             :ok <- Realm.write(context.workspace, "/reviewer.txt", "Reviewed: " <> observation) do
          {:ok, %{observation: observation}}
        end
      end

      state(:unchanged)
      reply("lab.board.reviewed", from: output())
    end
  end
end
