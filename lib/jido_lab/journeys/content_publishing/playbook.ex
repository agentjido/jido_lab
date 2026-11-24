defmodule Jido.Lab.Journeys.ContentPublishing.Playbook do
  @moduledoc "Runs a staged release through approval and a separate dispatch wait."

  alias Jido.{Joi, Loom}
  alias Jido.HTN.{Domain, Playbook}

  defmodule ConfirmManifest do
    use Jido.Action,
      name: "confirm_release_manifest",
      schema: Joi.object(%{approved?: Joi.boolean(), digest: Joi.string()})

    @impl true
    def run(%{approved?: true, digest: digest}, _context), do: {:ok, %{published_digest: digest}}
    def run(_, _context), do: {:error, :manifest_approval_required}
  end

  def stage(id, digest) do
    with {:ok, domain} <-
           "Staged release"
           |> Domain.new()
           |> Domain.compound("release", methods: [%{name: "dispatch", subtasks: ["confirm"]}])
           |> Domain.primitive("confirm", {ConfirmManifest, []})
           |> Domain.allow("ConfirmManifest", ConfirmManifest)
           |> Domain.root("release")
           |> Domain.build(),
         {:ok, book} <-
           Playbook.new(%{
             schema_version: 1,
             id: "lab/staged-release",
             name: "Staged release",
             version: "v001",
             status: "active",
             default_entrypoint: "publish",
             domain: domain,
             entrypoints: [
               %{
                 id: "publish",
                 name: "Publish approved release",
                 summary: "Check the source again before completing the release.",
                 root_tasks: ["release"]
               }
             ]
           }),
         {:ok, definition} <- Loom.compile(book),
         {:ok, run} <- Loom.start_run(definition, %{digest: digest}, id: id) do
      Loom.open_wait(run, %{kind: :approval, prompt: "Approve release manifest"})
    end
  end

  def first_destination(id) do
    with {:ok, run} <- Loom.Storage.get_run(id),
         {:ok, run} <- resolve(run, :approval, :approval_granted) do
      Loom.open_wait(run, %{
        kind: :external_signal,
        prompt: "Check the source before the second announcement"
      })
    end
  end

  def awaiting_second(id) do
    with {:ok, %{status: :waiting} = run} <- Loom.Storage.get_run(id),
         %{id: _wait} <- open_wait(run, :external_signal) do
      :ok
    else
      {:error, _} = error -> error
      _ -> {:error, :release_wait_missing}
    end
  end

  def second_destination(id) do
    with {:ok, run} <- Loom.Storage.get_run(id),
         {:ok, run} <- resolve(run, :external_signal, :external_signal),
         {:ok, %{status: :succeeded}} <- Loom.step(run) do
      :ok
    end
  end

  def retract(id) do
    with {:ok, run} <- Loom.Storage.get_run(id),
         {:ok, %{status: :cancelled}} <- Loom.cancel(run) do
      :ok
    end
  end

  defp resolve(run, wait_kind, signal_kind) do
    case open_wait(run, wait_kind) do
      %{id: id} -> Loom.signal(run, %{kind: signal_kind, run_id: run.id, wait_point_id: id})
      nil -> {:error, :release_wait_missing}
    end
  end

  defp open_wait(run, kind),
    do: Enum.find(run.wait_points, &(&1.kind == kind and &1.status == :open))
end
