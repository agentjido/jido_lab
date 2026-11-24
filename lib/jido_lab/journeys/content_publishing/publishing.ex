defmodule Jido.Lab.Journeys.ContentPublishing.Publishing do
  @moduledoc "Checks source availability against the approved manifest."

  alias Jido.{Chat, Connect}
  alias Jido.Connect.GitHub.Client.Transport
  alias Jido.Lab.Journeys.ContentPublishing.{Playbook, Release}
  alias Jido.Lab.SQLite
  alias Jido.Realm.Host

  @path "/manifest.txt"

  def stage(id, services) do
    SQLite.in_run(id, fn ->
      with {:ok, manifest} when is_binary(manifest) <- source(services.source),
           :ok <- Host.write(services.realm, @path, manifest),
           digest = digest(manifest),
           run_id = Jido.Id.uuid7(),
           {:ok, _run} <- Playbook.stage(run_id, digest),
           {:ok, release} <- Ash.create(Release, %{id: id, digest: digest, run_id: run_id}) do
        {:ok, evidence(release)}
      else
        {:ok, nil} -> {:error, :source_unavailable}
        {:error, _} = error -> error
      end
    end)
  end

  def approve(id, digest, services) do
    SQLite.in_run(id, fn ->
      with {:ok, %{digest: ^digest, approved_digest: nil} = release} <- Ash.get(Release, id),
           {:ok, bytes} <- Host.read(services.realm, @path),
           ^digest <- digest(bytes),
           {:ok, ^bytes} <- source(services.source),
           {:ok, _run} <- Playbook.first_destination(release.run_id),
           {:ok, message} <- announce(services.chat, services.first_room, bytes),
           {:ok, saved} <- save(release, %{approved_digest: digest, first_message: message}) do
        {:ok, evidence(saved)}
      else
        {:error, _} = error -> error
        _ -> {:error, :manifest_changed}
      end
    end)
  end

  def finalize(id, services) do
    SQLite.in_run(id, fn ->
      with {:ok, %{digest: digest, approved_digest: digest} = release} <- Ash.get(Release, id) do
        finalize_release(release, services)
      else
        {:ok, _} -> {:error, :approval_required}
        {:error, _} = error -> error
      end
    end)
  end

  defp finalize_release(%{deleted: true} = release, _services), do: {:ok, evidence(release)}

  defp finalize_release(%{second_message: message} = release, _services) when is_binary(message),
    do: {:ok, evidence(release)}

  defp finalize_release(release, services) do
    with {:ok, manifest} <- Host.read(services.realm, @path),
         true <- digest(manifest) == release.approved_digest,
         {:ok, current} <- source(services.source) do
      if current == manifest do
        publish_second(release, services, manifest)
      else
        retract(release, services)
      end
    else
      false -> {:error, :manifest_changed}
      {:error, _} = error -> error
    end
  end

  defp publish_second(release, services, manifest) do
    with :ok <- Playbook.second_destination(release.run_id),
         {:ok, message} <- announce(services.chat, services.second_room, manifest),
         {:ok, saved} <- save(release, %{second_message: message}) do
      {:ok, evidence(saved)}
    end
  end

  defp retract(release, services) do
    with :ok <-
           confirm_absence(
             Chat.delete_message(services.chat, services.first_room, release.first_message)
           ),
         :ok <- Playbook.retract(release.run_id),
         {:ok, saved} <- save(release, %{deleted: true}) do
      {:ok, evidence(saved)}
    end
  end

  defp confirm_absence({:ok, %{data: %{"result" => %{"acknowledged" => true}}}}), do: :ok

  defp confirm_absence({:error, %Chat.Error{code: :not_found}}), do: :ok

  defp confirm_absence({:error, %Chat.Error{signal: %{data: %{"outcome" => "unknown"}}}}),
    do: {:error, :deletion_unconfirmed}

  defp confirm_absence(response), do: {:error, {:unexpected_delete_result, response}}

  defp announce(client, room, manifest) do
    case Chat.send_text(client, room, manifest) do
      {:ok, %{data: %{"result" => %{"id" => id}}}} -> {:ok, id}
      other -> {:error, {:announcement_failed, other}}
    end
  end

  defp source(%{repo: repo, tag: tag, options: options, transport: transport}) do
    with {:ok, %{releases: releases}} <-
           Transport.with_request_options(transport, fn ->
             Connect.invoke(Connect.GitHub, "github.release.list", %{repo: repo}, options)
           end) do
      case Enum.find(releases, &(&1.tag_name == tag and &1[:draft] == false)) do
        %{body: body} when is_binary(body) -> {:ok, "Release #{tag}\n\n#{body}"}
        _ -> {:ok, nil}
      end
    end
  end

  defp save(release, attrs), do: Ash.update(release, attrs, action: :update)

  def digest(content), do: :crypto.hash(:sha256, content) |> Base.encode16(case: :lower)

  defp evidence(release),
    do: Map.take(release, [:id, :run_id, :digest, :first_message, :second_message, :deleted])
end
