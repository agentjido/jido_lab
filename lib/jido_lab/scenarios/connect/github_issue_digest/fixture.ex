defmodule Jido.Lab.GitHubIssueDigest.Fixture do
  def observe(run) do
    key = "github-lab-#{Jido.Id.uuid7()}"
    {:ok, journal} = Agent.start_link(fn -> 0 end, name: name(key))

    try do
      result = run.(key)
      {result, Agent.get(journal, & &1)}
    after
      Agent.stop(journal)
    end
  end

  def list_issues("example/lab", "open", key) do
    :ok = Agent.update(name(key), &(&1 + 1))

    {:ok,
     [
       %{
         number: 41,
         title: "Fix the footer",
         url: "https://github.test/example/lab/issues/41",
         state: "open"
       },
       %{
         number: 42,
         title: "Update the guide",
         url: "https://github.test/example/lab/issues/42",
         state: "open"
       }
     ]}
  end

  defp name(key), do: {:global, {__MODULE__, key}}
end
