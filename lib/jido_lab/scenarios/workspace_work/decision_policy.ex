defmodule Jido.Lab.LocalDecisionLog.DecisionPolicy do
  alias Jido.Lab.Journeys.WorkspaceWork.DecisionLog
  alias Jido.Realm

  @days ~w(Monday Tuesday Wednesday Thursday Friday)

  def propose(context, %{day: day}) when day in @days do
    with {:ok, _paths, %{"delivery" => {current, source}}} <-
           DecisionLog.read_decisions(context) do
      if current == day do
        dispatch = "Deliver on #{day}. Decision source: #{source}."

        with {:ok, _file} <- Realm.file(context, :notes, :create, "dispatch.md", dispatch) do
          {:ok, %{status: :scheduled, source: source}}
        end
      else
        {:ok, %{status: :conflict, proposed: day, current: current, source: source}}
      end
    end
  end

  def propose(_context, _proposal), do: {:ok, %{status: :invalid_proposal}}

  def revise(%{decision_actor: "Lee"} = context, %{day: day, source: expected})
      when day in @days do
    with {:ok, paths, %{"delivery" => {_prior, source}}} <-
           DecisionLog.read_decisions(context) do
      if source == expected do
        path = revision_path(paths)

        with {:ok, _file} <- Realm.file(context, :notes, :create, path, "delivery=#{day}") do
          {:ok, %{status: :revised, day: day, source: path}}
        end
      else
        {:ok, %{status: :stale}}
      end
    end
  end

  def revise(%{decision_actor: "Lee"}, _proposal), do: {:ok, %{status: :invalid_revision}}
  def revise(_context, _proposal), do: {:ok, %{status: :unauthorized}}

  defp revision_path(paths) do
    latest = List.last(paths)
    base = Path.rootname(latest)
    next = base |> String.to_integer() |> Kernel.+(1) |> Integer.to_string()
    String.pad_leading(next, String.length(base), "0") <> ".txt"
  end
end
