defmodule Jido.Lab.EveTemplates.EveContentAgentTemplate.Writer do
  use Jido.Agent, name: "lab_approved_release_notes"

  alias Jido.AI.InferenceClient.Selection
  alias Jido.Connect
  alias Jido.Connect.Notion
  alias Jido.Lab.EveTemplates.EveContentAgentTemplate.Fixture
  alias ReqLLM.{Context, Response}

  @style "Start with Keep. Use one sentence of at most 12 words. Avoid seamless and revolutionary."
  @schema %{
    "type" => "object",
    "required" => ["body", "source_id"],
    "properties" => %{"body" => %{"type" => "string"}, "source_id" => %{"type" => "string"}}
  }

  state do
    schema(
      Jido.Joi.object(%{
        draft: Jido.Joi.map() |> Jido.Joi.default(%{}),
        saved: Jido.Joi.map() |> Jido.Joi.default(%{})
      })
    )
  end

  routes do
    signal_source("/lab/release-notes")

    route "jido.chat.message.received" do
      action input,
        schema: Jido.Joi.object(%{"sender" => Jido.Joi.object(%{"id" => Jido.Joi.string()})}),
        context: context,
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), reply: Jido.Joi.map()}) do
        __MODULE__.stage(context, input)
      end

      state(from: output(:state))
      reply("lab.release_notes.draft", from: output(:reply))
    end

    route "lab.release_notes.approve", as: :approve do
      action input,
        schema: Jido.Joi.object(%{id: Jido.Joi.string(), actor: Jido.Joi.string()}),
        context: context,
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), reply: Jido.Joi.map()}) do
        __MODULE__.approve(context.agent_state, context.fixture, input)
      end

      state(from: output(:state))
      reply("lab.release_notes.approved", from: output(:reply))
    end
  end

  def stage(%{agent_state: state} = context, %{"sender" => %{"id" => actor}}) do
    with {:ok, source} <- source(context.fixture, actor),
         {:ok, body} <- draft(context, source) do
      id = Jido.Id.uuid7()
      pending = Map.merge(source, %{id: id, actor: actor, body: body})
      result(%{state | draft: pending}, %{status: :pending, draft: pending})
    else
      {:error, status} when status in [:style_rejected, :claim_rejected] ->
        result(%{state | draft: %{}}, %{status: status})

      {:error, _reason} = error ->
        error
    end
  end

  def approve(%{draft: %{id: id, actor: actor} = draft} = state, fixture, %{id: id, actor: actor}) do
    case state.saved do
      %{id: ^id, page: page} -> result(state, %{status: :replay, page: page})
      _pending -> publish_current(state, fixture, draft)
    end
  end

  def approve(state, _fixture, _approval), do: result(state, %{status: :approval_mismatch})

  defp publish_current(state, fixture, draft) do
    with {:ok, %{revision: revision}} <- source(fixture, draft.actor) do
      if revision == draft.revision do
        with {:ok, %{page: %{id: page}}} <-
               Connect.invoke(
                 Notion,
                 "notion.page.create",
                 page(draft),
                 Fixture.options(fixture, draft.actor)
               ) do
          result(%{state | saved: %{id: draft.id, page: page}}, %{status: :saved, page: page})
        end
      else
        result(state, %{status: :stale_source})
      end
    end
  end

  defp source(fixture, actor) do
    with {:ok,
          %{
            page: %{
              id: id,
              url: url,
              last_edited_time: revision,
              properties: %{"Retention hours" => %{"number" => hours}}
            }
          }} <-
           Connect.invoke(
             Notion,
             "notion.page.get",
             %{page_id: Fixture.source()},
             Fixture.options(fixture, actor)
           ) do
      {:ok, %{source_id: id, hours: hours, url: url, revision: revision}}
    end
  end

  defp draft(context, source) do
    client = Selection.client!(context)

    prompt =
      Context.new([
        Context.system(@style),
        Context.user(Jason.encode!(%{id: source.source_id, hours: source.hours}))
      ])

    with {:ok, response} <-
           client.generate_object("lab:release-notes", prompt, @schema, mode: context.mode),
         %{"body" => body, "source_id" => source_id} when is_binary(body) <-
           Response.object(response),
         :ok <- check_style(body),
         :ok <- check_claim(body, source_id, source) do
      {:ok, body}
    else
      {:error, _reason} = error -> error
      _invalid -> {:error, :style_rejected}
    end
  end

  defp check_style(body) do
    allowed =
      String.starts_with?(body, "Keep ") and
        String.ends_with?(body, ".") and
        length(String.split(body, ".")) == 2 and
        length(String.split(body)) <= 12 and
        not String.contains?(String.downcase(body), ["seamless", "revolutionary"])

    if allowed, do: :ok, else: {:error, :style_rejected}
  end

  defp check_claim(body, source_id, source) do
    claims = Regex.scan(~r/\bexport links open for (\d+) hours\b/, body, capture: :all_but_first)

    if source_id == source.source_id and claims == [[to_string(source.hours)]] do
      :ok
    else
      {:error, :claim_rejected}
    end
  end

  defp page(draft) do
    %{
      parent: %{page_id: "approved-notes"},
      properties: %{title: %{type: "title", title: [text("Release notes")]}},
      children: [
        %{
          type: "paragraph",
          paragraph: %{
            rich_text: [
              text(draft.body <> " "),
              %{
                type: "text",
                text: %{content: "Source #{draft.revision}", link: %{url: draft.url}}
              }
            ]
          }
        }
      ]
    }
  end

  defp text(content), do: %{type: "text", text: %{content: content}}
  defp result(state, reply), do: {:ok, %{state: state, reply: reply}}
end
