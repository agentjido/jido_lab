defmodule JidoLab.Plans do
  @moduledoc "Scenario outlines for the next Jido V3 ports and package examples."

  def all do
    [
      {"AshJido", "Relationships",
       [
         {"ash-actor-policy", "Apply an Ash actor policy to a Jido action",
          "A listing owner, a second actor, and a new price.",
          [
            "Call the generated action with the second actor.",
            "Repeat with the owner.",
            "Read the stored price after each call."
          ], "Ash denies the second actor and persists the owner's update."}
       ]},
      {"Chat", "Delivery and dispatch",
       [
         {"chat-dispatch", "Route a reply to the original chat thread",
          "Two rooms with the same provider message ID and one requested reply.",
          [
            "Normalize both incoming messages.",
            "Build a SendMessage signal.",
            "Dispatch through a local adapter that records the request."
          ], "The recorded room, reply target, and request ID match the chosen conversation."},
         {"chat-replay", "Replay a delivery safely",
          "One delivery ID and two identical local webhook fixtures.",
          [
            "Accept the first delivery.",
            "Replay the same fixture.",
            "Count the downstream turns and compare delivery receipts."
          ], "One downstream turn and two receipts for the same delivery identity."}
       ]},
      {"Connect", "Authorization and effects",
       [
         {"connect-review-write", "Review a connector write",
          "A synthetic connector, a proposed change, and an approval decision.",
          [
            "Prepare the change.",
            "Compare the reviewed payload with a changed payload.",
            "Apply the approved change to a local fixture."
          ], "A changed request is rejected. The local fixture records one accepted change."},
         {"connect-schema-drift", "Detect a connector tool schema change",
          "Two local MCP descriptors with different required fields.",
          [
            "Record the approved descriptor.",
            "Discover the changed descriptor.",
            "Check whether the reviewed tool can still run."
          ], "The schema mismatch identifies the new required field."}
       ]},
      {"Marketplace", "Agent coordination",
       [
         {"marketplace-sale", "Coordinate a weekend sale",
          "A listing, a discount, and a simulated failure from one specialist.",
          [
            "Send the sale request to the coordinator.",
            "Collect inventory and price replies.",
            "Record the outcome and read the listing."
          ], "The final price and correlated replies account for all specialist outcomes."},
         {"v3-action-builder", "Validate a proposed action",
          "A hand-written action proposal and a typed input schema.",
          [
            "Review the proposal.",
            "Validate a valid and an invalid input.",
            "Store the accepted proposal as an artifact."
          ],
          "Validation errors name the affected field and the artifact contains the accepted source."}
       ]},
      {"Core", "Runtime",
       [
         {"v3-turn-control", "Cancel a turn and check admission",
          "A paused action and two requests for an agent with a bounded queue.",
          [
            "Hold the first turn at a known checkpoint.",
            "Submit work to the full queue.",
            "Cancel the first turn and inspect the next admitted turn."
          ], "The receipt labels show which request was cancelled, rejected, or admitted."},
         {"v3-after-commit", "Inspect a failure after commit",
          "A state update followed by an effect that reports an error.",
          ["Submit the update.", "Wait for the effect result.", "Read the committed revision."],
          "The state update is committed and the effect reports a separate failure."},
         {"v3-causal-trace", "Follow a trace through two workers",
          "One traced input signal and two local worker agents.",
          [
            "Send the traced signal.",
            "Collect worker signals and the final reply.",
            "Compare their trace and causation IDs."
          ], "One trace ID spans the exchange. Each causation ID points to its parent signal."},
         {"v3-job-recovery", "Recover a pending job after restart",
          "One queued job and a temporary checkpoint store.",
          [
            "Checkpoint the runtime with the job pending.",
            "Restart from the checkpoint.",
            "Complete the recovered job and inspect its receipt."
          ], "The recovered job preserves its identity and completes once."}
       ]},
      {"Workspace", "Local artifacts",
       [
         {"workspace-repository-investigation", "Collect evidence from a sample repository",
          "A small local Elixir corpus and a question about one module.",
          [
            "List the source files.",
            "Read matching files through Workspace.",
            "Write a short report with source references."
          ], "Each reported finding cites a file and line from the corpus."},
         {"workspace-skill-package", "Load a complete skill package",
          "A local skill folder with instructions, references, and a fixture.",
          [
            "List the package resources.",
            "Read an instruction and its linked reference.",
            "Capture the resource paths in the run evidence."
          ], "The resource list includes the referenced file and its contents."},
         {"workspace-chat-transcript", "Capture a chat transcript as an artifact",
          "An ordered Chat delivery and an empty workspace.",
          [
            "Normalize the delivery.",
            "Write a transcript through Workspace.",
            "Read the artifact and compare message order."
          ], "The transcript preserves order and records source item IDs."}
       ]}
    ]
    |> Enum.flat_map(fn {chapter, group, plans} ->
      for {id, title, input, outline, expected} <- plans do
        %{
          id: id,
          title: title,
          chapter: chapter,
          group: group,
          description: expected,
          input: input,
          outline: outline,
          expected: expected,
          kind: :planned,
          fields: [],
          files: []
        }
      end
    end)
  end
end
