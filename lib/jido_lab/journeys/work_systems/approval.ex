defmodule Jido.Lab.Journeys.WorkSystems.Approval do
  @moduledoc "Resumes an Ash-backed Loom run from the UI action for its saved wait."

  alias Jido.{Joi, Loom}
  alias Jido.HTN.{Domain, Playbook}
  alias Jido.Lab.SQLite
  alias Jido.Lab.SQLite.Repo

  defmodule ReleaseProcedure do
    use Jido.Action,
      name: "release_stockroom_procedure",
      schema: Joi.object(%{approved?: Joi.boolean(), procedure: Joi.string()})

    @impl true
    def run(%{approved?: true, procedure: procedure}, _), do: {:ok, %{released: procedure}}
    def run(_, _), do: {:error, :procedure_needs_approval}
  end

  def open(id) do
    SQLite.in_run(id, fn ->
      Repo.transact(fn ->
        with {:ok, run} <- find_or_start(id),
             {:ok, %{wait_points: [%{kind: :approval, id: wait}]}} <- ensure_wait(run) do
          {:ok, %{run: id, wait: wait}}
        else
          {:error, _} = error -> error
          _ -> {:error, :procedure_wait_invalid}
        end
      end)
    end)
  end

  defp find_or_start(id) do
    case Loom.Storage.get_run(id) do
      {:error, %Loom.Error{type: :not_found}} ->
        with {:ok, definition} <- definition() do
          Loom.start_run(definition, %{procedure: "cycle-count"}, id: id)
        end

      result ->
        result
    end
  end

  defp ensure_wait(%{wait_points: []} = run), do: Loom.open_wait(run, %{kind: :approval})
  defp ensure_wait(run), do: {:ok, run}

  def approve(id, id, wait) do
    SQLite.in_run(id, fn ->
      with {:ok, run} <- Loom.Storage.get_run(id),
           {:ok, run} <- resolve(run, wait),
           {:ok, %{status: :succeeded} = run} <- complete(run),
           %{released: procedure} <- Loom.snapshot(run).projected_state do
        {:ok, %{run: id, wait: wait, procedure: procedure}}
      else
        {:error, _} = error -> error
        _ -> {:error, :procedure_not_released}
      end
    end)
  end

  def approve(_id, _run, _wait), do: {:error, :wrong_procedure_run}

  defp resolve(%{wait_points: [%{id: wait, status: :open}]} = run, wait),
    do: Loom.signal(run, %{kind: :approval_granted, run_id: run.id, wait_point_id: wait})

  defp resolve(%{wait_points: [%{id: wait, status: :resolved}]} = run, wait), do: {:ok, run}
  defp resolve(_run, _wait), do: {:error, :wrong_procedure_wait}

  defp complete(%{status: :succeeded} = run), do: {:ok, run}
  defp complete(run), do: Loom.step(run)

  defp definition do
    with {:ok, domain} <-
           "Stockroom procedure"
           |> Domain.new()
           |> Domain.compound("approve", methods: [%{name: "release", subtasks: ["release"]}])
           |> Domain.primitive("release", {ReleaseProcedure, []})
           |> Domain.allow("ReleaseProcedure", ReleaseProcedure)
           |> Domain.root("approve")
           |> Domain.build(),
         {:ok, playbook} <-
           Playbook.new(%{
             schema_version: 1,
             id: "lab/stockroom-procedure",
             name: "Approve a stockroom procedure",
             version: "v001",
             status: "active",
             default_entrypoint: "approval",
             entrypoints: [
               %{
                 id: "approval",
                 name: "Release approved procedure",
                 summary: "Release the procedure when the saved approval wait closes.",
                 root_tasks: ["approve"]
               }
             ],
             domain: domain
           }) do
      Loom.compile(playbook)
    end
  end
end
