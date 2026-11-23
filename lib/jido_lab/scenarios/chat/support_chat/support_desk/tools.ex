defmodule Jido.Lab.SupportDesk.Tools.GatherDetails do
  alias Jido.Joi

  use Jido.Action,
    name: "gather_details",
    description: "Choose one safe diagnostic question. Use this when a detail is missing.",
    schema:
      Joi.object(%{detail: Joi.enum(["device", "error", "connection", "steps_tried"])},
        unrecognized_keys: :error
      )

  @impl true
  def run(%{detail: detail}, _context) do
    questions = %{
      "device" => "What device and operating system are you using?",
      "error" => "What error message do you see? Remove any private details first.",
      "connection" => "Does the device connect over Wi-Fi, Ethernet, or USB?",
      "steps_tried" => "What have you already tried, and what happened?"
    }

    {:ok, %{question: Map.fetch!(questions, detail)}}
  end
end

defmodule Jido.Lab.SupportDesk.Tools.ResolveTicket do
  alias Jido.Joi

  use Jido.Action,
    name: "resolve_ticket",
    description:
      "Get a verified troubleshooting step or offer to close a ticket after the customer confirms it works.",
    schema:
      Joi.object(
        %{check: Joi.enum(["printer_offline", "network_connection", "customer_confirmed"])},
        unrecognized_keys: :error
      )

  @impl true
  def run(%{check: "printer_offline"}, _context) do
    {:ok,
     %{
       next_step:
         "Verify that the printer and computer are on the same network. Then print one test page."
     }}
  end

  def run(%{check: "network_connection"}, _context) do
    {:ok, %{next_step: "Check if another device can connect to the same network."}}
  end

  def run(%{check: "customer_confirmed"}, _context) do
    {:ok,
     %{
       next_step:
         "If the issue is fixed, select Mark resolved. This tool does not change ticket status."
     }}
  end
end

defmodule Jido.Lab.SupportDesk.Tools.EscalateToHuman do
  alias Jido.Joi

  @next_step "Select Request human support to send this ticket to the local support queue."

  use Jido.Action,
    name: "escalate_to_human",
    description:
      "Prepare a local human handoff when the customer wants a person or troubleshooting cannot continue.",
    schema:
      Joi.object(%{reason: Joi.enum(["requested", "troubleshooting_exhausted", "account_issue"])},
        unrecognized_keys: :error
      )

  @impl true
  def run(%{reason: reason}, _context) do
    {:ok, %{reason: reason, next_step: @next_step}}
  end

  def next_step, do: @next_step
end
