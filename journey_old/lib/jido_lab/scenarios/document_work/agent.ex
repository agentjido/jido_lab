defmodule Jido.Lab.Journeys.DocumentWork.Agent do
  use Jido.Agent, name: "lab_document_work", plugins: [Jido.Realm.Plugin]

  alias Jido.Lab.Runtime

  alias Jido.Lab.Journeys.DocumentWork.{
    DocsReview,
    DriveReview,
    GmailIntake,
    OfficeImports,
    Receipts,
    Spreadsheet,
    TelegramIntake,
    TextReview
  }

  state do
    schema(
      Jido.Joi.object(%{
        revision: Jido.Joi.string() |> Jido.Joi.default(""),
        draft: Jido.Joi.string() |> Jido.Joi.default(""),
        plan: Jido.Joi.map() |> Jido.Joi.default(%{}),
        drive_draft: Jido.Joi.map() |> Jido.Joi.default(%{})
      })
    )
  end

  realms do
    realm(:intake, profile: :files)
    realm(:mail, profile: :files)
    realm(:review, profile: :files)
    realm(:snapshot, profile: :files)
  end

  routes do
    signal_source("/lab/document-work")

    route "jido.chat.message.received", as: :attachment do
      action input,
        schema:
          Jido.Joi.object(%{
            "room_id" => Jido.Joi.string(),
            "sender" => Jido.Joi.object(%{"id" => Jido.Joi.string()}),
            "text" => Jido.Joi.string() |> Jido.Joi.nullable() |> Jido.Joi.optional(),
            "media" => Jido.Joi.list(Jido.Joi.map()) |> Jido.Joi.optional()
          }),
        context: context do
        case TelegramIntake.process_message(input, context) do
          {:ok, reply} ->
            {:ok, reply}

          {:error, reason} ->
            {:error, Jido.Error.execution_error("Telegram intake turn failed", reason: reason)}
        end
      end

      state(:unchanged)
      reply("lab.telegram.import.completed", from: output())
    end

    route "lab.gmail_attachment_index.import", as: :import_page do
      action %{entries: entries},
        schema:
          Jido.Joi.object(%{
            entries:
              Jido.Joi.list(
                Jido.Joi.object(%{
                  media: Jido.Joi.string(),
                  attachment_id: Jido.Joi.string() |> Jido.Joi.nullable(),
                  message_id: Jido.Joi.string()
                })
              )
          }),
        context: context do
        GmailIntake.import_page(context, entries)
      end

      state(:unchanged)
      reply("lab.gmail_attachment_index.imported", from: output())
    end

    route "lab.receipt_reader.extract", as: :extract do
      action input,
        schema: Jido.Joi.object(%{image: Jido.Joi.string(), mode: Jido.Joi.atom()}),
        context: context do
        Receipts.extract(input, context.model)
      end

      state(:unchanged)
      reply("lab.receipt_reader.extracted", from: output())
    end

    route "lab.office_imports.clean", as: :clean do
      action %{text: text}, schema: Jido.Joi.object(%{text: Jido.Joi.string()}) do
        OfficeImports.clean_table(text)
      end

      state(:unchanged)
      reply("lab.office_imports.cleaned", from: output())
    end

    route "lab.office_imports.calendar", as: :calendar do
      action %{text: text}, schema: Jido.Joi.object(%{text: Jido.Joi.string()}) do
        OfficeImports.normalize_calendar(text)
      end

      state(:unchanged)
      reply("lab.office_imports.normalized", from: output())
    end

    route "lab.text_change_review.agreement", as: :agreement do
      action input,
        schema:
          Jido.Joi.object(%{
            before: Jido.Joi.map(Jido.Joi.string(), Jido.Joi.string()),
            revised: Jido.Joi.map(Jido.Joi.string(), Jido.Joi.string())
          }) do
        TextReview.compare(input)
      end

      state(:unchanged)
      reply("lab.text_change_review.compared", from: output())
    end

    route "lab.text_change_review.translation", as: :translation do
      action input,
        schema:
          Jido.Joi.object(%{
            source: Jido.Joi.string(),
            candidate: Jido.Joi.string(),
            glossary: Jido.Joi.map(Jido.Joi.string(), Jido.Joi.string())
          }) do
        TextReview.check_translation(input)
      end

      state(:unchanged)
      reply("lab.text_change_review.translation_checked", from: output())
    end

    route "lab.shared_drive.stage", as: :stage_drive do
      action %{},
        context: context,
        output_schema: Jido.Joi.object(%{state: Jido.Joi.map(), draft: Jido.Joi.map()}) do
        DriveReview.stage(context)
      end

      state(from: output(:state))
      reply("lab.shared_drive.draft", from: output(:draft))
    end

    route "lab.shared_drive.approve", as: :approve do
      action input,
        schema: Jido.Joi.object(%{id: Jido.Joi.string(), revision: Jido.Joi.string()}),
        context: context do
        DriveReview.approve(context.agent_state.drive_draft, input, context.drive)
      end

      state(:unchanged)
      reply("lab.shared_drive.approved", from: output())
    end

    route "lab.shared_drive.probe_snapshot", as: :probe do
      action %{}, context: context do
        DriveReview.probe(context)
      end

      state(:unchanged)
      reply("lab.shared_drive.snapshot_access", from: output())
    end

    route "lab.docs_review.stage", as: :stage do
      action %{}, context: context do
        DocsReview.stage(context)
      end
    end

    route "lab.docs_review.approve" do
      action %{"input" => approval},
        schema:
          Jido.Joi.object(%{
            "input" =>
              Jido.Joi.object(%{
                "plan" => Jido.Joi.string(),
                "revision" => Jido.Joi.string()
              })
          }),
        context: context do
        DocsReview.approve(context.agent_state, approval, context.fixture)
      end

      state(:unchanged)
      reply("lab.docs_review.approved", from: output())
    end

    route "lab.workspace.edit_input", as: :edit do
      action %{text: text},
        schema: Jido.Joi.object(%{text: Jido.Joi.string()}),
        context: context do
        with :ok <- Jido.Realm.Host.write(context.workspace, "/input.txt", text),
             do: {:ok, %{text: text}}
      end

      state(:unchanged)
      reply("lab.workspace.input_edited", from: output())
    end

    route "lab.spreadsheet_analyst.answer", as: :answer do
      action %{cells: cells},
        schema: Jido.Joi.object(%{cells: Jido.Joi.list(Jido.Joi.string())}),
        context: context do
        Spreadsheet.answer(context.workbook, cells)
      end

      state(:unchanged)
      reply("lab.spreadsheet_analyst.answered", from: output())
    end
  end

  def with_fixture(run, bindings \\ %{}) do
    with {:ok, store} <- Jido.Realm.Memory.start_link([]) do
      fallback = [backend: {Jido.Realm.Memory, store}]
      defaults = Map.new([:intake, :mail, :review, :snapshot], &{&1, fallback})

      try do
        Runtime.with_agent(__MODULE__, run,
          plugin_runtime_options: [{Jido.Realm.Plugin, bindings: Map.merge(defaults, bindings)}]
        )
      after
        GenServer.stop(store)
      end
    end
  end
end
