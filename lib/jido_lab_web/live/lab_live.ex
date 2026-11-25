defmodule Jido.Lab.Web.LabLive do
  use Jido.Lab.Web, :live_view

  alias Jido.Lab.{Catalog, Journeys, Run, Scenario, Verification}
  alias Jido.Lab.Inference.Settings
  alias Jido.Lab.Web.{Preview, Workbench}

  @session_fields [
    :workbench_tab,
    :evidence_index,
    :form,
    :error,
    :run,
    :selected_file,
    :source_preview,
    :source_inline,
    :source_pinned,
    :source_return_tab
  ]

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: Settings.subscribe()
    catalog = Catalog.all()

    {:ok,
     assign(socket,
       catalog: catalog,
       journeys: Journeys.all(catalog),
       expanded_branches: %{},
       journey_location: nil,
       opened: %{},
       verification_results: %{},
       verifying: nil,
       interactive_entries: [],
       inference: Settings.current(),
       entry: nil
     )}
  end

  @impl true
  def handle_params(params, uri, socket) do
    %{live_action: route, journeys: journeys} = socket.assigns

    id =
      case route do
        :scenario -> params["id"]
        _route -> nil
      end

    entry = Catalog.fetch(socket.assigns.catalog, id)
    previous = socket.assigns.entry
    filters = Journeys.filters(params)
    location = URI.parse(uri).path

    {journey, use_case} =
      case route do
        :journey -> Journeys.locate(journeys, params["journey"], nil)
        :use_case -> Journeys.locate(journeys, params["journey"], params["use_case"])
        _route -> Journeys.for_scenario(journeys, entry && entry.id)
      end

    socket =
      if previous == entry and Map.has_key?(socket.assigns, :run) do
        socket
      else
        socket
        |> store_entry(previous)
        |> open_entry(entry)
      end

    socket =
      if journey && location != socket.assigns.journey_location do
        update(socket, :expanded_branches, fn expanded ->
          expanded = Map.put(expanded, {journey.id, nil}, true)
          if use_case, do: Map.put(expanded, {journey.id, use_case.id}, true), else: expanded
        end)
      else
        socket
      end

    title = entry || use_case || journey

    page_title =
      cond do
        title -> "#{title.title} · Jido Lab"
        route == :journeys -> "Journeys · Jido Lab"
        true -> "Jido Lab"
      end

    {:noreply,
     assign(socket,
       page_title: page_title,
       entry: entry,
       journey: journey,
       use_case: use_case,
       journey_location: location,
       filters: filters,
       visible_journeys: Journeys.filter(journeys, filters)
     )}
  end

  @impl true
  def handle_event("inference-mode", %{"mode" => mode}, socket)
      when mode in ["offline", "live"] do
    case Settings.set_enabled(mode == "live") do
      {:ok, selection} ->
        {:noreply, socket |> clear_flash(:error) |> assign(:inference, selection)}

      {:error, error} ->
        {:noreply, put_flash(socket, :error, error)}
    end
  end

  def handle_event("workbench-search", params, socket) do
    filters = Journeys.filters(params)
    location = socket.assigns.journey_location

    path =
      if filters == %{}, do: location, else: location <> "?" <> URI.encode_query(filters)

    {:noreply, push_patch(socket, to: path, replace: true)}
  end

  def handle_event("toggle-journey-branch", %{"journey" => journey_id} = params, socket) do
    use_case_id = params["use-case"]

    case Journeys.locate(socket.assigns.journeys, journey_id, use_case_id) do
      {nil, nil} ->
        {:noreply, socket}

      _branch ->
        key = {journey_id, use_case_id}
        default = socket.assigns.filters != %{}

        {:noreply,
         update(socket, :expanded_branches, fn expanded ->
           Map.put(expanded, key, not Map.get(expanded, key, default))
         end)}
    end
  end

  def handle_event("workbench-tab", %{"tab" => tab}, %{assigns: %{entry: entry}} = socket)
      when not is_nil(entry) do
    current_tab = socket.assigns.workbench_tab

    if tab != current_tab && List.keymember?(Workbench.tabs(entry), tab, 0) do
      socket = assign(socket, workbench_tab: tab, source_inline: false)

      socket =
        if tab == "source", do: assign(socket, :source_return_tab, current_tab), else: socket

      if tab == "source" && is_nil(socket.assigns.selected_file),
        do: {:noreply, open_default_source(socket, entry)},
        else: {:noreply, socket}
    else
      {:noreply, socket}
    end
  end

  def handle_event(
        "workbench-evidence",
        %{"index" => value},
        %{assigns: %{run: %Run{history: history}}} = socket
      )
      when is_binary(value) do
    case Integer.parse(value) do
      {index, ""} when index >= 0 and index < length(history) ->
        {:noreply, assign(socket, evidence_index: index)}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("source", %{"file" => name} = params, %{assigns: %{entry: entry}} = socket)
      when not is_nil(entry) do
    {:noreply, preview_source(socket, name, params["focus"], params["from"])}
  end

  def handle_event("toggle-source-pin", _params, %{assigns: %{source_preview: preview}} = socket)
      when not is_nil(preview) do
    {:noreply,
     socket
     |> assign(:source_inline, socket.assigns.workbench_tab != "source")
     |> update(:source_pinned, &(!&1))}
  end

  def handle_event("close-source", _params, socket) do
    {:noreply, close_source(socket)}
  end

  def handle_event(
        "start",
        payload,
        %{assigns: %{entry: %{kind: :runnable} = entry, run: run}} = socket
      ) do
    params = Map.get(payload, "config", %{})

    if Run.running?(run) or not is_map(params) do
      {:noreply, socket}
    else
      form = to_form(Map.take(params, Enum.map(entry.fields, & &1.id)), as: "config")

      case Run.start(entry, params) do
        {:ok, run} ->
          run = if Workbench.single_step?(entry), do: Run.step(run), else: run

          {:noreply,
           socket
           |> assign(form: form, run: run, error: nil, evidence_index: 0)
           |> focus_run()}

        {:error, error} ->
          {:noreply,
           socket
           |> assign(form: form, error: message(error))
           |> focus("wb-run-error")}
      end
    end
  end

  def handle_event(
        "verify-example",
        _params,
        %{assigns: %{entry: %{kind: :runnable, id: id, tests: tests} = entry, verifying: nil}} =
          socket
      ) do
    tag = Map.get(entry, :verification_tag, :lab_verification)

    {:noreply,
     socket
     |> assign(:verifying, id)
     |> update(:verification_results, &Map.delete(&1, id))
     |> start_async({:verify_example, id}, fn -> Verification.run(tests, tag) end)
     |> focus("verification-status")}
  end

  def handle_event("step", _params, socket), do: advance_run(socket, &Run.step/1)
  def handle_event("run-all", _params, socket), do: advance_run(socket, &Run.complete/1)

  def handle_event("command", %{"id" => id}, socket),
    do: {:noreply, run_operation(socket, &Run.command(&1, id))}

  def handle_event("stop", _params, socket) do
    {:noreply, socket |> run_operation(&Run.stop/1) |> focus("wb-start-run")}
  end

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  @impl true
  def handle_async({:verify_example, id}, result, socket) do
    result =
      case result do
        {:ok, result} ->
          result

        {:exit, _} ->
          %{status: :error, output: "The test process stopped before returning a result."}
      end

    {:noreply,
     socket
     |> assign(:verifying, nil)
     |> update(:verification_results, &Map.put(&1, id, result))}
  end

  @impl true
  def handle_info({:inference_settings, selection}, socket),
    do: {:noreply, assign(socket, :inference, selection)}

  def handle_info({:scenario_source, id, name, focus}, %{assigns: %{entry: %{id: id}}} = socket) do
    {:noreply, preview_source(socket, name, focus, nil)}
  end

  def handle_info({:scenario_source, _id, _name, _focus}, socket), do: {:noreply, socket}

  @impl true
  def terminate(_reason, socket) do
    Run.stop(Map.get(socket.assigns, :run))
    Enum.each(socket.assigns.opened, fn {_id, session} -> Run.stop(session.run) end)
    :ok
  end

  defp store_entry(socket, nil), do: socket

  defp store_entry(socket, entry) do
    session = Map.take(socket.assigns, @session_fields)
    update(socket, :opened, &Map.put(&1, entry.id, session))
  end

  defp open_entry(socket, entry) do
    guide = if entry && entry.kind != :planned && entry[:guide], do: Preview.markdown(entry.guide)
    session = if entry, do: socket.assigns.opened[entry.id]
    socket = assign(socket, :guide, guide)

    socket =
      case entry do
        %{id: id, live_view: _} ->
          update(socket, :interactive_entries, fn entries ->
            if Enum.any?(entries, &(&1.id == id)), do: entries, else: entries ++ [entry]
          end)

        _ ->
          socket
      end

    if session do
      socket |> assign(session) |> update(:opened, &Map.delete(&1, entry.id))
    else
      {file, preview} = initial_source(entry)
      defaults = if entry, do: Scenario.defaults(entry.fields), else: %{}

      assign(socket,
        run: nil,
        form: to_form(defaults, as: "config"),
        error: nil,
        selected_file: file,
        source_preview: preview,
        source_inline: false,
        source_pinned: false,
        source_return_tab: if(entry && entry.kind == :reference, do: "guide", else: nil),
        evidence_index: 0,
        workbench_tab: initial_tab(entry)
      )
    end
  end

  defp open_default_source(socket, %{primary_agent: %{file: name} = agent}),
    do: open_source(socket, name, agent[:focus])

  defp open_default_source(socket, %{files: [{name, _source} | _]}),
    do: open_source(socket, name, nil)

  defp open_default_source(socket, _entry), do: socket

  defp open_source(socket, name, focus) do
    case List.keyfind(socket.assigns.entry.files, name, 0) do
      {^name, source} ->
        assign(socket,
          selected_file: name,
          source_preview: Preview.source(source, name, focus)
        )

      nil ->
        socket
    end
  end

  defp preview_source(socket, name, line, from) do
    if List.keymember?(socket.assigns.entry.files, name, 0) do
      socket = open_source(socket, name, line)

      cond do
        from == "picker" -> socket
        socket.assigns.workbench_tab == "source" -> focus(socket, "highlighted-source")
        true -> socket |> assign(:source_inline, true) |> focus("highlighted-source")
      end
    else
      socket
    end
  end

  defp close_source(socket) do
    tab =
      if socket.assigns.workbench_tab == "source",
        do: socket.assigns.source_return_tab,
        else: socket.assigns.workbench_tab

    socket
    |> assign(workbench_tab: tab, source_inline: false, source_pinned: false)
    |> focus("wb-tab-#{tab}")
  end

  defp initial_source(%{kind: :reference, files: [{name, source} | _]}) do
    {name, Preview.source(source, name, nil)}
  end

  defp initial_source(_entry), do: {nil, nil}

  defp initial_tab(%{kind: :runnable}), do: "run"
  defp initial_tab(%{kind: :reference}), do: "source"
  defp initial_tab(_entry), do: "guide"

  defp run_operation(socket, operation) do
    socket |> update(:run, operation) |> assign(:evidence_index, 0)
  end

  defp advance_run(socket, operation) do
    {:noreply, socket |> run_operation(operation) |> focus_run()}
  end

  defp focus_run(%{assigns: %{run: run}} = socket) do
    case run do
      %Run{status: :running} -> focus(socket, "wb-next-step")
      %Run{history: [_ | _]} -> focus(socket, "wb-output-title")
      _ -> focus(socket, "wb-start-run")
    end
  end

  defp focus(socket, id) do
    push_event(socket, "workbench-focus", %{id: id})
  end

  defp message(error) when is_binary(error), do: error
  defp message(error), do: inspect(error, limit: 8, printable_limit: 512)
end
