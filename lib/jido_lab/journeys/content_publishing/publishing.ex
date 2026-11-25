defmodule Jido.Lab.Journeys.ContentPublishing.Publishing do
  @moduledoc "Checks source availability against the approved manifest."

  alias Jido.{Chat, Connect}
  alias Jido.AI.Reasoning.ReAct
  alias Jido.Connect.GitHub.Client.Transport
  alias Jido.Lab.Journeys.ContentPublishing.{Playbook, Release}
  alias Jido.Lab.SQLite
  alias Jido.Lab.SQLite.Repo
  alias Jido.Realm.Host

  @path "/manifest.txt"

  def stage(id, services, context) do
    SQLite.in_run(id, fn ->
      case Ash.get(Release, id, not_found_error?: false) do
        {:ok, nil} ->
          stage_release(id, services, context)

        {:ok, release} ->
          with :ok <- validate_destinations(release, services),
               :ok <- validate_source(release, services.source),
               do: {:ok, evidence(release)}

        {:error, _} = error ->
          error
      end
    end)
  end

  defp stage_release(id, services, context) do
    with {:ok, bytes} when is_binary(bytes) <- source(services.source),
         source_digest = digest(bytes),
         {:ok, manifest, request} <- draft(bytes, source_digest, context),
         :ok <- Host.write(services.realm, @path, manifest) do
      attrs = %{
        id: id,
        digest: digest(manifest),
        source_digest: source_digest,
        model_request: request,
        run_id: Jido.Id.uuid7(),
        source_repo: services.source.repo,
        source_tag: services.source.tag
      }

      Repo.transact(fn ->
        with {:ok, _run} <- Playbook.stage(attrs.run_id, attrs.digest),
             {:ok, release} <- Ash.create(Release, Map.merge(attrs, destinations(services))) do
          {:ok, evidence(release)}
        end
      end)
    else
      {:ok, nil} -> {:error, :source_unavailable}
      {:error, _} = error -> error
    end
  end

  defp draft(bytes, source_digest, context) do
    params = %{
      input: Jason.encode!(%{source: bytes, source_digest: source_digest}),
      instructions:
        "Write a short release announcement from this source. Return the original source digest.",
      output_schema: %{
        "type" => "object",
        "properties" => %{
          "source_digest" => %{"type" => "string"},
          "announcement" => %{"type" => "string"}
        },
        "required" => ["source_digest", "announcement"],
        "additionalProperties" => false
      },
      tool_policy: %{requirement: :disabled},
      limits: %{model_calls: 1, retries: 0}
    }

    case Jido.Exec.run(ReAct, params, context) do
      {:ok,
       %{
         response: %{
           status: :completed,
           request_id: request,
           output: %{"source_digest" => ^source_digest, "announcement" => text}
         }
       }}
      when byte_size(text) in 1..4096 ->
        {:ok, text, request}

      {:ok, _} ->
        {:error, :release_draft_source_mismatch}

      {:error, _} = error ->
        error
    end
  end

  def approve(id, digest, services) do
    SQLite.in_run(id, fn ->
      with {:ok, %{digest: ^digest} = release} <- Ash.get(Release, id),
           :ok <- validate_destinations(release, services),
           :ok <- validate_source(release, services.source) do
        approve_release(release, services)
      else
        {:error, _} = error -> error
        _ -> {:error, :manifest_changed}
      end
    end)
  end

  defp approve_release(%{first_message: message} = release, _services) when is_binary(message),
    do: {:ok, evidence(release)}

  defp approve_release(%{approved_digest: digest}, _services) when is_binary(digest),
    do: {:error, :first_announcement_unconfirmed}

  defp approve_release(%{digest: digest} = release, services) do
    with {:ok, bytes} <- Host.read(services.realm, @path),
         ^digest <- digest(bytes),
         {:ok, current} <- source(services.source),
         :ok <- validate_source_bytes(release, current),
         {:ok, pending} <- prepare_first_destination(release),
         {:ok, message} <- announce(services.chat, pending.first_room, bytes),
         {:ok, saved} <- save(pending, %{first_message: message}) do
      {:ok, evidence(saved)}
    else
      {:error, _} = error -> error
      _ -> {:error, :manifest_changed}
    end
  end

  defp prepare_first_destination(release) do
    Repo.transact(fn ->
      with {:ok, _run} <- Playbook.first_destination(release.run_id),
           do: save(release, %{approved_digest: release.digest})
    end)
  end

  def prepare_finalization(id, services) do
    SQLite.in_run(id, fn ->
      with {:ok, %{digest: digest, approved_digest: digest} = release} <- Ash.get(Release, id),
           :ok <- validate_destinations(release, services),
           :ok <- validate_source(release, services.source) do
        finalization(release, services)
      else
        {:ok, _} -> {:error, :approval_required}
        {:error, _} = error -> error
      end
    end)
  end

  defp destinations(services) do
    %{
      client_id: services.chat.id,
      first_room: services.first_room,
      second_room: services.second_room
    }
  end

  defp validate_destinations(release, services) do
    if Map.take(release, [:client_id, :first_room, :second_room]) == destinations(services),
      do: :ok,
      else: {:error, :release_destinations_changed}
  end

  defp validate_source(%{source_repo: repo, source_tag: tag}, %{repo: repo, tag: tag}), do: :ok
  defp validate_source(_release, _source), do: {:error, :release_source_changed}

  defp validate_source_bytes(release, current) do
    if is_binary(current) and digest(current) == release.source_digest,
      do: :ok,
      else: {:error, :release_source_changed}
  end

  defp finalization(%{first_message: nil}, _services),
    do: {:error, :first_announcement_unconfirmed}

  defp finalization(%{deleted: true} = release, _services),
    do: {:ok, %{decision: :completed, release: release}}

  defp finalization(%{second_message: message} = release, _services) when is_binary(message),
    do: {:ok, %{decision: :completed, release: release}}

  defp finalization(%{second_pending: true}, _services),
    do: {:error, :second_announcement_unconfirmed}

  defp finalization(release, services) do
    with {:ok, manifest} <- Host.read(services.realm, @path),
         true <- digest(manifest) == release.approved_digest,
         {:ok, current} <- source(services.source) do
      decision = if validate_source_bytes(release, current) == :ok, do: :publish, else: :retract
      {:ok, %{decision: decision, release: release, manifest: manifest}}
    else
      false -> {:error, :manifest_changed}
      {:error, _} = error -> error
    end
  end

  def finish(%{decision: :completed, release: release}, _services),
    do: {:ok, evidence(release)}

  def finish(%{decision: :publish, release: release, manifest: manifest}, services),
    do: SQLite.in_run(release.id, fn -> publish_second(release, services, manifest) end)

  def finish(%{decision: :retract, release: release}, services),
    do: SQLite.in_run(release.id, fn -> retract(release, services) end)

  defp publish_second(release, services, manifest) do
    with :ok <- Playbook.awaiting_second(release.run_id),
         {:ok, pending} <- save(release, %{second_pending: true}),
         {:ok, message} <- announce(services.chat, pending.second_room, manifest) do
      Repo.transact(fn ->
        with :ok <- Playbook.second_destination(pending.run_id),
             {:ok, saved} <- save(pending, %{second_message: message, second_pending: false}) do
          {:ok, evidence(saved)}
        end
      end)
    end
  end

  defp retract(release, services) do
    with :ok <-
           confirm_absence(
             Chat.delete_message(services.chat, release.first_room, release.first_message)
           ) do
      Repo.transact(fn ->
        with :ok <- Playbook.retract(release.run_id),
             {:ok, saved} <- save(release, %{deleted: true}) do
          {:ok, evidence(saved)}
        end
      end)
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
    do:
      Map.take(release, [
        :id,
        :run_id,
        :digest,
        :source_digest,
        :model_request,
        :first_message,
        :second_message,
        :deleted
      ])
end
