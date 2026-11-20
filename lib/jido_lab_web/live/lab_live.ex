defmodule JidoLabWeb.LabLive do
  use JidoLabWeb, :live_view

  alias JidoLab.{Catalog, Run, Scenario}
  alias JidoLabWeb.{Preview, Workbench}

  @session_fields [
    :workbench_tab,
    :evidence_index,
    :form,
    :error,
    :run,
    :selected_file,
    :source_html
  ]

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       catalog: Catalog.all(),
       opened: %{},
       interactive_entries: [],
       entry: nil
     )}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    id = params["id"] || if(socket.assigns.live_action == :workbench, do: "support-desk")
    entry = Catalog.fetch(socket.assigns.catalog, id)
    previous = socket.assigns.entry
    page = Catalog.page(socket.assigns.catalog, params)

    socket =
      if Map.get(socket.assigns, :missing) == id and Map.has_key?(socket.assigns, :run) do
        socket
      else
        socket
        |> store_entry(previous)
        |> open_entry(entry)
      end

    {:noreply,
     assign(socket,
       page_title: if(entry, do: "#{entry.title} · Jido Lab", else: "Jido Lab"),
       entry: entry,
       missing: id,
       page: page
     )}
  end

  @impl true
  def handle_event("workbench-search", params, socket) do
    %{page: current, catalog: catalog, missing: id, live_action: route} = socket.assigns
    scope = Map.take(Catalog.params(current, 1), ["chapter", "group"])
    filters = Map.merge(scope, Map.take(params, ["chapter", "group", "kind", "q"]))
    page = Catalog.page(catalog, filters)
    path = Workbench.entry_path(route, id, Catalog.params(page, 1))
    {:noreply, push_patch(socket, to: path, replace: true)}
  end

  def handle_event("workbench-tab", %{"tab" => tab}, %{assigns: %{entry: entry}} = socket)
      when not is_nil(entry) do
    if List.keymember?(Workbench.tabs(entry), tab, 0) do
      socket = assign(socket, :workbench_tab, tab)

      case {tab, socket.assigns.selected_file, entry.files} do
        {"source", nil, [{name, _source} | _]} -> {:noreply, open_source(socket, name, nil)}
        _ -> {:noreply, socket}
      end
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
    {:noreply, open_source(socket, name, params["focus"])}
  end

  def handle_event("close-source", _params, socket) do
    {:noreply, assign(socket, selected_file: nil, source_html: nil)}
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
          {:noreply, assign(socket, form: form, run: run, error: nil, evidence_index: 0)}

        {:error, error} ->
          {:noreply, assign(socket, form: form, error: message(error))}
      end
    end
  end

  def handle_event("step", _params, socket), do: run_operation(socket, &Run.step/1)
  def handle_event("run-all", _params, socket), do: run_operation(socket, &Run.complete/1)

  def handle_event("command", %{"id" => id}, socket),
    do: run_operation(socket, &Run.command(&1, id))

  def handle_event("stop", _params, socket), do: run_operation(socket, &Run.stop/1)
  def handle_event(_event, _params, socket), do: {:noreply, socket}

  @impl true
  def handle_info({:scenario_source, id, name, focus}, %{assigns: %{entry: %{id: id}}} = socket) do
    {:noreply, open_source(socket, name, focus)}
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
    guide = if entry && entry[:guide], do: Preview.markdown(entry.guide)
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
      {file, html} = initial_source(entry)
      defaults = if entry, do: Scenario.defaults(entry.fields), else: %{}

      assign(socket,
        run: nil,
        form: to_form(defaults, as: "config"),
        error: nil,
        selected_file: file,
        source_html: html,
        evidence_index: 0,
        workbench_tab: initial_tab(entry)
      )
    end
  end

  defp open_source(socket, name, focus) do
    case List.keyfind(socket.assigns.entry.files, name, 0) do
      {^name, source} ->
        assign(socket,
          selected_file: name,
          source_html: Preview.source(source, name, focus)
        )

      nil ->
        socket
    end
  end

  defp initial_source(%{kind: :reference, files: [{name, source} | _]}) do
    {name, Preview.source(source, name, nil)}
  end

  defp initial_source(_entry), do: {nil, nil}

  defp initial_tab(%{kind: :runnable}), do: "run"
  defp initial_tab(%{kind: :reference}), do: "source"
  defp initial_tab(_entry), do: "guide"

  defp run_operation(socket, operation) do
    {:noreply, socket |> update(:run, operation) |> assign(:evidence_index, 0)}
  end

  defp message(error) when is_binary(error), do: error
  defp message(error), do: inspect(error, limit: 8, printable_limit: 512)
end
