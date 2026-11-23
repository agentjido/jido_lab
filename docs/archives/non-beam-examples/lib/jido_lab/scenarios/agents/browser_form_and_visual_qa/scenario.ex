defmodule Jido.Lab.BrowserFormAndVisualQA do
  use Jido.Lab.Scenario,
    sources: ["form.html", "dashboard.html", "../../../../../priv/lab_browser/run.mjs"]

  alias Jido.AI.InferenceClient.Selection
  alias Jido.Lab.{Runtime, ScriptedReview}
  alias Jido.Lab.BrowserFormAndVisualQA.{Browser, Model}
  alias Jido.Realm
  alias ReqLLM.{Context, Response}

  @form Path.join(__DIR__, "form.html") |> File.read!()
  @dashboard Path.join(__DIR__, "dashboard.html") |> File.read!()
  @receipt "receipt.json"
  @request "Send an urgent request for Avery North with email avery@example.test."
  @incomplete "Send an urgent request for Avery North. The email address is missing."
  @form_schema %{
    "type" => "object",
    "required" => ["name", "email", "priority"],
    "properties" => %{
      "name" => %{"type" => "string"},
      "email" => %{"type" => ["string", "null"]},
      "priority" => %{"type" => "string", "enum" => ["standard", "urgent"]}
    }
  }

  defmodule Worker do
    use Jido.Agent, name: "lab_browser_form_qa", plugins: [Jido.Realm.Plugin]

    realms do
      realm(:receipts, profile: :files)
    end

    routes do
      signal_source("/lab/browser-qa")

      route "lab.browser_qa.submit", as: :submit do
        action %{}, context: context do
          Jido.Lab.BrowserFormAndVisualQA.submit(context, context.signal.data.request)
        end

        state(:unchanged)
        reply("lab.browser_qa.submitted", from: output())
      end

      route "lab.browser_qa.compare", as: :compare do
        action %{}, context: context do
          Jido.Lab.BrowserFormAndVisualQA.compare(context.signal.data.changed)
        end

        state(:unchanged)
        reply("lab.browser_qa.compared", from: output())
      end
    end
  end

  @impl true
  def definition do
    %{
      id: "browser-form-and-visual-qa",
      summary: "Submit a local request and compare screenshots from the same fixture app.",
      packages: ~w(jido jido_realm),
      fixture:
        "Headless Chromium, local request and dashboard pages, and scripted model responses"
    }
  end

  @impl true
  def steps do
    [
      {"Submit a service request and read the saved receipt", &prove_form/1},
      {"Find the two changed regions in the dashboard screenshots", &prove_screenshots/1}
    ]
  end

  def form(mode \\ :complete) do
    request = if mode == :complete, do: @request, else: @incomplete

    with_agent(fn agent, store ->
      with {:ok, result} <- call(agent, Worker.submit_signal!(%{request: request})),
           {:ok, receipt} <- saved_receipt(store) do
        {:ok, Map.put(result, "saved_receipt", receipt)}
      end
    end)
  end

  def screenshots(changed \\ true) do
    signal = Worker.compare_signal!(%{changed: changed})
    with_agent(fn agent, _store -> call(agent, signal) end)
  end

  def submit(context, request) do
    client = Selection.client!(%{jido_ai_inference_client: Model})
    inference = Context.new([Context.user(request)])

    with {:ok, response} <-
           client.generate_object("lab:service-request", inference, @form_schema, []),
         {:ok, fields} <- fields(Response.object(response)),
         {:ok, outcome} <- Browser.run(%{mode: :form, html: @form, fields: fields}) do
      save_receipt(context, outcome)
    end
  end

  def compare(changed), do: Browser.run(%{mode: :visual, html: @dashboard, changed: changed})

  defp fields(%{"name" => name, "priority" => priority, "email" => email} = fields)
       when is_binary(name) and priority in ["standard", "urgent"] and
              (is_binary(email) or is_nil(email)),
       do: {:ok, fields}

  defp fields(_), do: {:error, :invalid_form_fields}

  defp save_receipt(context, %{"records" => [receipt], "receipt" => receipt} = outcome) do
    with {:ok, %{operation: :create}} <-
           Realm.file(context, :receipts, :create, @receipt, Jason.encode!(receipt)) do
      {:ok, outcome}
    end
  end

  defp save_receipt(_context, %{"records" => [], "validation_blocked" => true} = outcome),
    do: {:ok, outcome}

  defp save_receipt(_context, _outcome), do: {:error, :submission_receipt_mismatch}

  defp saved_receipt(store) do
    case Realm.Memory.run(store, :read, @receipt, nil) do
      {:ok, bytes} -> Jason.decode(bytes)
      {:error, :not_found} -> {:ok, nil}
      {:error, _} = error -> error
    end
  end

  defp with_agent(run) do
    with {:ok, store} <- Realm.Memory.start_link() do
      try do
        binding = [backend: {Realm.Memory, store}, grants: [:read, :write]]

        Runtime.with_agent(Worker, &run.(&1, store),
          plugin_runtime_options: [{Realm.Plugin, bindings: %{receipts: binding}}]
        )
      after
        Agent.stop(store)
      end
    end
  end

  defp call(agent, signal) do
    case Jido.AgentServer.call(agent, signal, 15_000) do
      {:ok, %{status: :committed, reply: %{data: result}}} -> {:ok, result}
      {:ok, %{status: :failed, error: error}} -> {:error, error}
      {:error, _} = error -> error
    end
  end

  defp prove_form(state) do
    with {:ok, %{"saved_receipt" => receipt, "requests" => [_request]}} <- form() do
      {:ok, state,
       [
         {"Submitted requests", "1"},
         {"Saved receipt",
          "#{receipt["id"]} | #{receipt["name"]} | #{receipt["email"]} | #{receipt["priority"]}"}
       ]}
    end
  end

  defp prove_screenshots(state) do
    with {:ok, %{"regions" => regions} = evidence} <- screenshots(),
         {:ok, review} <-
           ScriptedReview.run(
             "Check the changed pixel counts in the named regions and the rest of the dashboard.",
             evidence,
             "The summary and actions changed. The header stayed the same."
           ) do
      changed = for %{"name" => name, "changed_pixels" => count} <- regions, count > 0, do: name
      counts = Enum.map_join(regions, "\n", &"#{&1["name"]} | #{&1["changed_pixels"]} pixels")
      [width, height] = evidence["dimensions"]

      {:ok, state,
       [
         {"Screenshot size", "#{width} × #{height}"},
         {"Changed regions", Enum.join(changed, ", ")},
         {"Pixel differences", counts},
         {"Scripted model review", review}
       ]}
    end
  end
end
