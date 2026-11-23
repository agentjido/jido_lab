defmodule Jido.Lab.Journeys.SoftwareDelivery.IssueRequest do
  alias Jido.Connect
  alias Jido.Lab.EveTemplates.EveCodingAgentTemplate.Fixture

  def resolve_issue(%{
        "mentioned" => true,
        "text" => "<@B1> fix example/lab#" <> number,
        "thread_id" => thread
      }) do
    with {requested, ""} <- Integer.parse(number),
         {:ok, %{issues: issues}} <-
           Connect.invoke(
             Connect.GitHub,
             "github.issue.list",
             %{repo: "example/lab", state: "open"},
             Fixture.github()
           ),
         %{number: ^requested} <- Enum.find(issues, &(&1.number == requested)) do
      {:ok, %{number: requested, thread: thread}}
    else
      _ -> {:error, :issue_unavailable}
    end
  end

  def resolve_issue(_message), do: {:error, :issue_unavailable}
end
