defmodule Jido.Lab.Journeys.CodingAgent.DeliveryFixture do
  alias Jido.Lab.GitFixture
  @moduledoc "Owns local Git, the fixed Realm check, and captured GitHub requests."

  alias Jido.Connect.{Connection, Context, CredentialLease}
  alias Jido.Connect.GitHub.{Client, Webhook}
  alias Jido.Lab.Journeys.CodingAgent.{Delivery, PatchFixture, Workspace}
  alias Jido.Lab.Scenario.Step
  alias Jido.Realm.Session

  @repo "lab/req_llm"
  @issue 42
  @title "Preserve false for atom-key lookup"
  @caller "defmodule ReqLLM do\n  def get_flag(map), do: ReqLLM.MapAccess.get_raw(map, :flag, :fallback)\nend\n"
  @run_timeout [timeout: 30_000]

  def start(extra_sources \\ []) do
    path = Workspace.target()
    caller_path = "lib/req_llm.ex"
    accepted_sources = [Workspace.baseline_source() | extra_sources]

    files = %{
      caller_path => @caller,
      PatchFixture.regression_path() => PatchFixture.caller_regression_test()
    }

    command = %{
      schema: Jido.Joi.object(%{}),
      grant: :run,
      read: [path, caller_path],
      run: fn _params, read -> run_regression(read, accepted_sources, path, caller_path) end
    }

    with {:ok, workspace} <-
           Workspace.start(
             files: files,
             grants: [:read, :write, :run],
             agent: [state: %{issue_repository: @repo}],
             session: [commands: %{regression: command}]
           ) do
      case open_git(workspace, path) do
        {:ok, _} = ready ->
          ready

        {:error, _} = error ->
          Workspace.close(workspace)
          error
      end
    end
  end

  defp open_git(workspace, path) do
    files = Map.new(workspace.before, fn {file, data} -> {file, data.content} end)

    with {:ok, journal} <- Agent.start_link(fn -> [] end) do
      case GitFixture.start(files) do
        {:ok, root, base} ->
          git = %{
            root: root,
            path: path,
            head: "candidate",
            supporting_paths: workspace.paths -- [path]
          }

          {:ok,
           Map.merge(workspace, %{
             git: git,
             commit: base,
             base: base,
             journal: journal,
             task_id: Jido.Id.uuid7()
           })}

        {:error, _} = error ->
          Agent.stop(journal)
          error
      end
    end
  end

  defp run_regression(read, accepted_sources, path, caller_path) do
    with {:ok, %{content: source}} <- read.(path),
         {:ok, %{content: @caller}} <- read.(caller_path),
         true <-
           Enum.any?(accepted_sources, &(source == &1 or source == PatchFixture.apply_fix(&1))),
         {:ok, result} <- PatchFixture.test_lookup(source, @caller) do
      evidence = %{digest: Delivery.digest(source), output: result.output}
      if result.status == 0, do: {:ok, evidence}, else: {:error, evidence}
    else
      _ -> {:error, :unrecognized_regression_source}
    end
  end

  def commit(state) do
    path = state.git.path

    with {:ok, %{content: source}} <- Workspace.read(state, path),
         {:ok, commit} <- GitFixture.commit(state.git.root, %{path => source}, @title) do
      {:ok, %{state | commit: commit}}
    end
  end

  def close(state) do
    try do
      Workspace.close(state)
    after
      Agent.stop(state.journal)
      GitFixture.close(state.git.root)
    end
  end

  def issue(action \\ "opened") do
    Webhook.normalize_signal("issues", %{
      "action" => action,
      "repository" => %{"full_name" => @repo},
      "issue" => %{"number" => @issue, "title" => @title, "body" => PatchFixture.issue()}
    })
  end

  def review(commit, id) do
    {:ok, data} =
      Webhook.normalize_signal("pull_request_review", %{
        "action" => "submitted",
        "repository" => %{"full_name" => @repo},
        "pull_request" => %{"number" => 17},
        "review" => %{"id" => id, "commit_id" => commit, "state" => "approved"}
      })

    Map.put(data.review, :repo, data.repo)
  end

  def step(label, operation, observe, inputs \\ fn _state -> %{} end) do
    %Step{
      label: label,
      signal: {"coding.delivery", &delivery_input(&1, operation, inputs.(&1))},
      call_options: &options/1,
      observe: observe
    }
  end

  def track_input(_state), do: %{repo: @repo, issue: @issue, title: @title}

  defp delivery_input(state, operation, extra),
    do: Map.merge(%{operation: operation, task_id: state.task_id, commit: state.commit}, extra)

  defp options(state) do
    context = %{delivery_git: state.git, github_delivery: github(state)}
    Keyword.put(@run_timeout, :context, context)
  end

  def checked(state, %{id: id, status: status, revision: revision}) do
    with {:ok, %{id: ^id, status: ^status}} <-
           Session.run_status(state.session, state.profile, id),
         {:ok, %{revision: ^revision, content: content}} <- Workspace.read(state, state.git.path),
         {:ok, ^content} <- GitFixture.read(state.git.root, state.commit, state.git.path) do
      :ok
    else
      result -> {:error, {:unverified_check, result}}
    end
  end

  def requests(state), do: Agent.get(state.journal, &Enum.reverse/1)

  def published(
        state,
        %{
          task_id: task,
          commit: commit,
          pr: %{number: number, draft: true, head: %{sha: commit}}
        },
        label
      )
      when task == state.task_id and commit == state.commit do
    path = "/repos/#{@repo}/pulls"
    draft_path = "#{path}/#{number}"
    issue_path = "/repos/#{@repo}/issues/#{number}"

    with [
           %{
             method: "POST",
             path: ^path,
             body: %{"draft" => true, "base" => "main", "head" => head, "body" => body}
           },
           %{method: "GET", path: ^draft_path},
           %{method: "GET", path: ^issue_path}
         ] <-
           requests(state),
         {:ok, ^commit} <- GitFixture.resolve(state.git.root, head),
         true <- String.contains?(body, "Task: #{task}\n"),
         true <- String.contains?(body, "Commit: #{commit}\n"),
         true <- String.contains?(body, "Realm run: #{state.check.id}\n"),
         true <- String.contains?(body, "Review: #{state.review_id}\n"),
         true <- String.contains?(body, "Issue ##{@issue}\n") do
      {:ok, state,
       [
         {"Publication", label},
         {"Draft pull request", number},
         {"Connector create calls", 1},
         {"Task ID", task},
         {"Draft head commit", commit},
         {"Realm run ID", state.check.id},
         {"Review ID", state.review_id}
       ]}
    else
      result -> {:error, {:unexpected_draft_request, result}}
    end
  end

  def published(_state, reply, _label), do: {:error, {:unexpected_publication, reply}}

  defp github(state) do
    connection =
      Connection.new!(%{
        id: "lab-coding-agent-github",
        provider: :github,
        profile: :user,
        tenant_id: "lab",
        owner_type: :user,
        owner_id: "operator",
        status: :connected,
        scopes: ["repo"]
      })

    context =
      Context.new!(%{
        tenant_id: "lab",
        actor: %{type: :user, id: "operator"},
        connection: connection
      })

    lease =
      CredentialLease.from_connection!(
        connection,
        %{access_token: "fixture-token", github_client: Client},
        expires_at: DateTime.add(DateTime.utc_now(), 60, :second)
      )

    %{
      options: [context: context, credential_lease: lease],
      transport: [plug: &capture(&1, state)]
    }
  end

  defp capture(%Plug.Conn{method: "POST"} = conn, state) do
    {:ok, body, conn} = Plug.Conn.read_body(conn)
    request = %{method: conn.method, path: conn.request_path, body: Jason.decode!(body)}
    :ok = Agent.update(state.journal, &[request | &1])

    response = %{
      number: 73,
      html_url: "https://github.example.invalid/#{@repo}/pull/73",
      title: request.body["title"],
      state: "open",
      draft: request.body["draft"]
    }

    respond(conn, 201, response)
  end

  defp capture(%Plug.Conn{method: "GET"} = conn, state) do
    request = %{method: conn.method, path: conn.request_path}
    :ok = Agent.update(state.journal, &[request | &1])

    case conn.request_path do
      "/repos/#{@repo}/pulls/73" ->
        {:ok, commit} = GitFixture.resolve(state.git.root, state.git.head)

        respond(conn, 200, %{
          number: 73,
          html_url: "https://github.example.invalid/#{@repo}/pull/73",
          title: @title,
          state: "open",
          draft: true,
          head: %{ref: state.git.head, sha: commit, repo: %{full_name: @repo}},
          base: %{ref: "main"}
        })

      "/repos/#{@repo}/issues/73" ->
        respond(conn, 200, %{number: 73})
    end
  end

  defp respond(conn, status, body) do
    conn
    |> Plug.Conn.put_resp_content_type("application/json")
    |> Plug.Conn.send_resp(status, Jason.encode!(body))
  end
end
