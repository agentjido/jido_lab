defmodule Jido.Lab.Journeys.CodingAgent.ReqLLMPublishDraftVerification do
  use ExUnit.Case, async: true

  alias Jido.Lab.{Run, Runtime}
  alias Jido.Lab.Journeys.CodingAgent.DeliveryFixture
  alias Jido.Lab.Journeys.CodingAgent.ReqLLMPublishDraft, as: Scenario
  alias Jido.Signal

  @tag :lab_verification
  test "one GitHub draft names the verified commit and publication replay makes no request" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})
    assert %{status: :passed, state: nil, history: history} = Run.complete(run)

    values = Enum.flat_map(history, &elem(&1, 1))
    assert {"Connector create calls", 0} in values
    assert {"Connector create calls", 1} in values
    assert {"Draft head commit", run.state.commit} in values
    assert {"Publication", "Returned original draft"} in values
    refute File.exists?(run.state.git.root)
  end

  @tag :lab_verification
  test "a draft with a different provider head stays unconfirmed and is read again without a create" do
    assert {:ok, run} = Run.start(%{module: Scenario, fields: []}, %{})

    try do
      assert %{status: :running, next: 4, state: state} =
               Enum.reduce(1..4, run, fn _, current -> Run.step(current) end)

      publish = Enum.at(Scenario.steps(), 4)
      opts = publish.call_options.(state)
      context = Keyword.fetch!(opts, :context)
      provider = context.github_delivery
      capture = Keyword.fetch!(provider.transport, :plug)

      opts_for = fn revision ->
        plug = fn
          %Plug.Conn{method: "GET", request_path: "/repos/lab/req_llm/pulls/73"} = conn ->
            conn = capture.(conn)
            body = conn.resp_body |> Jason.decode!() |> put_in(["head", "sha"], revision)
            %{conn | resp_body: Jason.encode!(body)}

          conn ->
            capture.(conn)
        end

        Keyword.put(opts, :context, %{
          context
          | github_delivery: %{provider | transport: [plug: plug]}
        })
      end

      signal = fn ->
        Signal.new!(
          "coding.delivery",
          %{operation: :publish, task_id: state.task_id, commit: state.commit},
          source: "/lab/coding"
        )
      end

      assert {:ok, %{status: :publication_unconfirmed, pull_number: 73}} =
               Runtime.call(state.agent, signal.(), opts_for.(state.base))

      assert {:ok, %{status: :published, pr: %{number: 73}}} =
               Runtime.call(state.agent, signal.(), opts_for.(state.commit))

      assert Enum.map(DeliveryFixture.requests(state), & &1.method) ==
               ["POST", "GET", "GET", "GET", "GET"]
    after
      Run.stop(run)
    end
  end

  @tag :lab_verification
  test "publication rejects a substitute for the tracked head ref" do
    entry = %{module: Scenario, fields: []}
    assert {:ok, run} = Run.start(entry, %{})

    try do
      assert %{status: :running, next: 4, state: state} =
               Enum.reduce(1..4, run, fn _, current -> Run.step(current) end)

      assert {_, 0} =
               System.cmd("git", ["update-ref", "refs/heads/candidate", state.base],
                 cd: state.git.root
               )

      publish = Scenario.steps() |> Enum.at(4)
      opts = publish.call_options.(state)
      context = Keyword.fetch!(opts, :context)

      opts =
        Keyword.put(opts, :context, %{context | delivery_git: %{state.git | head: state.commit}})

      signal =
        Signal.new!(
          "coding.delivery",
          %{operation: :publish, task_id: state.task_id, commit: state.commit},
          source: "/lab/coding"
        )

      assert {:error, %{details: %{reason: :candidate_head_changed}}} =
               Runtime.call(state.agent, signal, opts)

      assert DeliveryFixture.requests(state) == []
    after
      Run.stop(run)
    end
  end

  @tag :lab_verification
  test "an approval without a valid provider review ID cannot unlock a draft" do
    entry = %{module: Scenario, fields: []}
    assert {:ok, run} = Run.start(entry, %{})

    try do
      assert %{status: :running, next: 2, state: state} =
               checked = run |> Run.step() |> Run.step()

      opts = Enum.at(Scenario.steps(), 3).call_options.(state)
      review = %{DeliveryFixture.review(state.commit, 314) | id: 0}

      signal =
        Signal.new!(
          "coding.delivery",
          %{
            operation: :review,
            task_id: state.task_id,
            commit: state.commit,
            review: review
          },
          source: "/lab/coding"
        )

      assert {:error, _} = Runtime.call(state.agent, signal, opts)
      assert %{status: :running, next: 3} = Run.step(checked)
      assert DeliveryFixture.requests(state) == []
    after
      Run.stop(run)
    end
  end
end
