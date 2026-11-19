defmodule JidoLabWeb.LabLive do
  use JidoLabWeb, :live_view

  alias JidoLab.{Catalog, Run, Scenario}
  alias JidoLabWeb.{Preview, ScenarioView}

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, catalog: Catalog.all(), run: nil)}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    discard_run(socket.assigns.run)
    catalog = socket.assigns.catalog
    entry = Catalog.fetch(catalog, params["id"])
    page = Catalog.page(catalog, params)
    defaults = if entry, do: Scenario.defaults(entry.fields), else: %{}
    guide = if entry && entry[:guide], do: Preview.markdown(entry.guide)
    {selected_file, source_html} = initial_source(entry)

    {:noreply,
     assign(socket,
       page_title: if(entry, do: "#{entry.title} · Jido Lab", else: "Jido Lab"),
       entry: entry,
       page: page,
       selected_file: selected_file,
       source_html: source_html,
       guide: guide,
       missing: params["id"],
       form: to_form(defaults, as: "config"),
       error: nil,
       run: nil
     )}
  end

  @impl true
  def handle_event("search", params, %{assigns: %{entry: nil, catalog: catalog}} = socket) do
    scope = Map.take(Catalog.params(socket.assigns.page, 1), ["chapter", "group"])
    page = Catalog.page(catalog, Map.merge(scope, params))
    {:noreply, push_patch(socket, to: ~p"/?#{Catalog.params(page, 1)}", replace: true)}
  end

  def handle_event("source", %{"file" => name}, %{assigns: %{entry: entry}} = socket)
      when entry != nil do
    case List.keyfind(entry.files, name, 0) do
      {^name, source} ->
        {:noreply, assign(socket, selected_file: name, source_html: Preview.source(source))}

      nil ->
        {:noreply, socket}
    end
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
        {:ok, run} -> {:noreply, assign(socket, form: form, run: run, error: nil)}
        {:error, error} -> {:noreply, assign(socket, form: form, error: message(error))}
      end
    end
  end

  def handle_event("close-source", _params, socket) do
    {:noreply, assign(socket, selected_file: nil, source_html: nil)}
  end

  def handle_event("step", _params, socket) do
    {:noreply, update(socket, :run, &Run.step/1)}
  end

  def handle_event("command", %{"id" => id}, socket) do
    {:noreply, update(socket, :run, &Run.command(&1, id))}
  end

  def handle_event("stop", _params, socket) do
    {:noreply, update(socket, :run, &Run.stop/1)}
  end

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  @impl true
  def terminate(_reason, socket), do: discard_run(socket.assigns.run)

  defp discard_run(run) do
    Run.stop(run)
    :ok
  end

  defp initial_source(%{kind: :reference, files: [{name, source} | _]}) do
    {name, Preview.source(source)}
  end

  defp initial_source(_entry), do: {nil, nil}

  defp message(error) when is_binary(error), do: error
  defp message(error), do: inspect(error, limit: 8, printable_limit: 512)
end
