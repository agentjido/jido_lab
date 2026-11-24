defmodule Jido.Lab.Journeys.SoftwareDelivery.Playbook do
  @moduledoc "Records one exact candidate approval in a versioned Loom playbook."

  alias Jido.HTN.{Domain, Playbook}
  alias Jido.{Joi, Loom}

  defmodule AcceptCandidate do
    use Jido.Action,
      name: "accept_factory_candidate",
      schema: Joi.object(%{approved?: Joi.boolean(), commit: Joi.string()})

    @impl true
    def run(%{approved?: true, commit: commit}, _context), do: {:ok, %{accepted_commit: commit}}
    def run(_input, _context), do: {:error, :approval_required}
  end

  def start(id, commit) do
    with {:ok, domain} <-
           "Factory candidate approval"
           |> Domain.new()
           |> Domain.compound("approve",
             methods: [%{name: "checked_commit", subtasks: ["accept_candidate"]}]
           )
           |> Domain.primitive("accept_candidate", {AcceptCandidate, []})
           |> Domain.allow("AcceptCandidate", AcceptCandidate)
           |> Domain.root("approve")
           |> Domain.build(),
         {:ok, playbook} <-
           Playbook.new(%{
             schema_version: 1,
             id: "lab/software-factory",
             name: "Approve a checked candidate",
             version: "v001",
             status: "active",
             default_entrypoint: "approval",
             entrypoints: [
               %{
                 id: "approval",
                 name: "Approve a checked candidate",
                 summary: "Wait for operator approval before accepting the commit.",
                 root_tasks: ["approve"]
               }
             ],
             domain: domain
           }),
         {:ok, definition} <- Loom.compile(playbook),
         {:ok, run} <- Loom.start_run(definition, %{commit: commit}, id: id) do
      Loom.open_wait(run, %{kind: :approval, prompt: "Approve the checked candidate"})
    end
  end

  def approve(id) do
    with {:ok, run} <- Loom.Storage.get_run(id),
         {:ok, approved} <- resolve_wait(run) do
      complete(approved)
    end
  end

  defp resolve_wait(%{status: :waiting, wait_points: [%{id: wait_id}]} = run) do
    Loom.signal(run, %{kind: :approval_granted, run_id: run.id, wait_point_id: wait_id})
  end

  defp resolve_wait(run), do: {:ok, run}

  defp complete(%{status: :succeeded} = run), do: {:ok, run}
  defp complete(run), do: Loom.step(run)
end
