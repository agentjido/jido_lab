defmodule Jido.Lab.EveTemplates.EveContentAgentTemplate do
  use Jido.Lab.Scenario

  alias Jido.Lab.Runtime
  alias __MODULE__.{Fixture, Model, Writer}

  @impl true
  def definition do
    %{
      id: "eve-content-agent-template",
      primary_agent: %{
        module: Jido.Lab.EveTemplates.EveContentAgentTemplate.Writer,
        file: "writer.ex"
      },
      summary: "Draft release notes from Notion and save only a current approved claim.",
      packages: ~w(jido jido_ai jido_chat jido_connect jido_connect_notion),
      fixture: "Slack and Notion client fixtures with scripted release-note drafts",
      source_url:
        "https://github.com/vercel/eve/tree/main/apps/templates/eve-content-agent-template"
    }
  end

  @impl true
  def steps, do: [{"Review the style, revise the claim, and approve one draft", &prove/1}]

  def exercise do
    Fixture.observe(fn fixture ->
      Runtime.with_agent(Writer, &run(&1, fixture))
    end)
  end

  defp run(agent, fixture) do
    context = %{jido_ai_inference_client: Model, fixture: fixture, mode: :default}
    writer = Fixture.writer()

    with {:ok, %{status: :style_rejected}} <-
           stage(agent, "EvBadStyle", %{context | mode: :bad_style}),
         {:ok, %{status: :claim_rejected}} <-
           stage(agent, "EvBadClaim", %{context | mode: :bad_claim}),
         [] <- Fixture.writes(fixture),
         {:ok, %{status: :pending, draft: initial}} <- stage(agent, "EvInitial", context),
         :ok <- Fixture.advance(fixture),
         {:ok, %{status: :stale_source}} <- approve(agent, initial, writer, context),
         [] <- Fixture.writes(fixture),
         {:ok, %{status: :pending, draft: current}} <- stage(agent, "EvRefreshed", context),
         {:ok, %{status: :approval_mismatch}} <- approve(agent, initial, writer, context),
         {:ok, %{status: :approval_mismatch}} <- approve(agent, current, "UOTHER", context),
         [] <- Fixture.writes(fixture),
         {:ok, %{status: :saved, page: page}} <- approve(agent, current, writer, context),
         {:ok, %{status: :replay, page: ^page}} <- approve(agent, current, writer, context) do
      {:ok, %{initial: initial, current: current, page: page, writes: Fixture.writes(fixture)}}
    else
      other -> {:error, {:unexpected_release_notes_run, other}}
    end
  end

  defp stage(agent, event, context) do
    with {:ok, %{signals: [signal]}} <- Fixture.request(event), do: call(agent, signal, context)
  end

  defp approve(agent, draft, actor, context) do
    call(agent, Writer.approve_signal!(%{id: draft.id, actor: actor}), context)
  end

  defp call(agent, signal, context) do
    case Jido.AgentServer.call(agent, signal, context: context) do
      {:ok, %{status: :committed, reply: %{data: data}}} -> {:ok, data}
      {:ok, %{status: :failed, error: error}} -> {:error, error}
      {:error, _reason} = error -> error
    end
  end

  defp prove(state) do
    with {:ok, %{initial: initial, current: current, page: page, writes: [%{id: page}]}} <-
           exercise() do
      {:ok, state,
       [
         {"Style check", "Rejected the draft with a banned word"},
         {"Stale draft", "#{initial.body} · 0 writes"},
         {"Approved draft", current.body},
         {"Notion citation", "#{current.url} @ #{current.revision}"},
         {"Saved page", "#{page} · 1 write after replay"}
       ]}
    else
      other -> {:error, {:unexpected_release_notes_evidence, other}}
    end
  end
end
