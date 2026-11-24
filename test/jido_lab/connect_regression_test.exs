defmodule Jido.Lab.ConnectRegressionTest do
  use ExUnit.Case, async: false

  alias Jido.Connect
  alias Jido.Connect.Google.Docs
  alias Jido.Lab.Journeys.DocumentWork.{DocsFixture, Review}

  test "the first GitHub issue request sends the requested page through the default client" do
    # Use a separate VM so other cases cannot load the client before this request.
    {:ok, peer, _node} =
      :peer.start(%{connection: :standard_io, args: [~c"+S", ~c"2", ~c"-pa" | :code.get_path()]})

    on_exit(fn -> :peer.stop(peer) end)

    probe =
      quote do
        import ExUnit.Assertions

        {:ok, _apps} = Application.ensure_all_started(:jido_connect_github)
        Application.put_env(:jido_connect_github, :github_req_options, plug: {Req.Test, :issues})
        opts = Jido.Lab.ConnectFixture.github_options("lab-first-page-request")

        Req.Test.expect(:issues, fn conn ->
          assert conn.method == "GET"
          assert conn.request_path == "/repos/org/repo/issues"
          assert %{"page" => "2", "per_page" => "10"} = URI.decode_query(conn.query_string)
          Req.Test.json(conn, [])
        end)

        assert :code.is_loaded(Jido.Connect.GitHub.Client) == false

        assert {:ok, %{issues: [], page: %{number: 2, per_page: 10, complete: true}}} =
                 Jido.Connect.invoke(
                   Jido.Connect.GitHub,
                   "github.issue.list",
                   %{repo: "org/repo", page: 2, per_page: 10},
                   opts
                 )

        Req.Test.verify!()
      end

    assert {:ok, _binding} = :peer.call(peer, Code, :eval_quoted, [probe, []])
  end

  test "the default Docs client reads the review body and encodes the approved revision" do
    key = :google_req_options
    app = :jido_connect_google
    previous = Application.fetch_env(app, key)
    Application.put_env(app, key, plug: {Req.Test, __MODULE__})
    Req.Test.verify_on_exit!()

    on_exit(fn ->
      case previous do
        {:ok, opts} -> Application.put_env(app, key, opts)
        :error -> Application.delete_env(app, key)
      end
    end)

    range = %{"startIndex" => 8, "endIndex" => 16}

    Req.Test.expect(__MODULE__, fn conn ->
      assert conn.method == "GET"
      assert conn.request_path == "/v1/documents/release"

      Req.Test.json(conn, %{
        "documentId" => "release",
        "revisionId" => "rev-2",
        "body" => %{
          "content" => [
            %{"sectionBreak" => %{}},
            %{
              "paragraph" => %{
                "elements" => [
                  %{"textRun" => %{"content" => "Published "}},
                  %{"textRun" => %{"content" => "title\n"}}
                ]
              }
            }
          ]
        }
      })
    end)

    Req.Test.expect(__MODULE__, fn conn ->
      assert conn.method == "POST"
      assert conn.request_path == "/v1/documents/release:batchUpdate"
      {:ok, body, conn} = Plug.Conn.read_body(conn)

      assert Jason.decode!(body) == %{
               "requests" => [
                 %{"insertText" => %{"endOfSegmentLocation" => %{}, "text" => "approved"}},
                 %{"deleteContentRange" => %{"range" => range}}
               ],
               "writeControl" => %{"requiredRevisionId" => "rev-2"}
             }

      Req.Test.json(conn, %{"documentId" => "release", "replies" => [%{}, %{}]})
    end)

    opts =
      Keyword.update!(DocsFixture.options("fixture-token"), :credential_lease, fn lease ->
        update_in(lease.fields, &Map.delete(&1, :google_docs_client))
      end)

    assert {:ok,
            %{
              document: %{document_id: "release", revision_id: "rev-2", text: "Published title\n"}
            }} =
             Review.read_remote(%{id: "release", options: opts})

    input = %{
      document_id: "release",
      requests: [
        %{"insert_text" => %{"endOfSegmentLocation" => %{}, "text" => "approved"}},
        %{delete_table: %{range: range}}
      ],
      write_control: %{"requiredRevisionId" => "rev-2"}
    }

    assert {:ok, plan} = Connect.prepare(Docs, "google.docs.document.batch_update", input, opts)

    opts =
      Keyword.merge(opts,
        execution_authorization: %{plan_id: plan.id},
        authorization_validator: fn approval, prepared, _ -> approval.plan_id == prepared.id end
      )

    assert {:ok, %{replies: [%{}, %{}]}} = Connect.commit(Docs, plan, input, opts)
  end
end
