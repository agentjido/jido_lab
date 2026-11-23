# Lab journey agent inventory

This review covers the catalog at commit `736a826`. The journey index assigns
111 entries to 13 journeys. There are 81 runnable scenarios, 13 planned
scenarios, and 17 source previews. Support already groups its nine runnable
scenarios under one agent. The other 72 runnable scenarios need a journey
migration. Two Agent Operations scenarios already share an agent with each
other. In 31 runnable scenarios, the primary agent is declared inside
`scenario.ex`. [Journey index](../../lib/jido_lab/journeys.exs)
· [Migration plan](journey-agent-migration-plan.md)

## Code layout

Use `lib/jido_lab/scenarios/<journey>/agent.ex` for the primary agent and its
signal routes. Put related handlers, Ash resources, and workflows in folders
in that journey. Keep the input data, expected results, tests, and Workbench
presentation in the example folder. Include the journey agent and the relevant
handler files in the example's Source tab.

Start each run with its own state. Keep package ingress, agent topology, and
persistence when the scenario checks them. A scenario that checks room recovery,
worker replacement, or concurrent agents can start the workers it needs.
Use one primary agent per journey and keep any required worker definitions in
the journey. Share service transports and fixture lifecycle through the Lab
foundation when multiple journeys use them. [Scenario instructions](../../lib/jido_lab/scenarios/AGENTS.md)
· [Support agent](../../lib/jido_lab/scenarios/support/agent.ex)

## Shared code

- **Team Communication.** The shared agent handles incoming Chat signals.
  Discord uses the admitted Chat plugin connection. Local fixtures give their
  calls a destination in runtime context. Web Chat History continues to use a
  managed room and calls the journey agent to read history after reconnect.
  [Journey agent](../../lib/jido_lab/scenarios/team_communication/agent.ex)
  · [Managed room](../../lib/jido_lab/scenarios/team_communication/history_room.ex)
- **Software Delivery.** Job recovery, patch acceptance, and Software Factory
  share the detached run workflow. The ACP fixture stays separate.
  [Coding run](../../lib/jido_lab/scenarios/software_delivery/coding_run.ex)
  · [ACP fixture](../../lib/jido_lab/scenarios/software_delivery/harness/acp_fixture.ex)
- **Agent Operations.** The journey agent keeps the existing Turn Memory
  module name. Job recovery restarts a runtime with its file checkpoint. The
  bus example uses dedicated subscriber workers.
  [Journey agent](../../lib/jido_lab/scenarios/agent_operations/agent.ex)
  · [Subscriber worker](../../lib/jido_lab/scenarios/agent_operations/swarm_worker.ex)
- **Source Archives.** The 17 entries load from the reference manifest.
  [Source previews](../../priv/references/)

## Scenario index

Each row gives the current scenario entry and current primary agent source.
Planned entries have an example folder and no primary agent.

### `support`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`telegram-case-lookup`](../../lib/jido_lab/scenarios/support/examples/telegram_case_lookup/scenario.ex) | `answer-in-telegram` | [`agent.ex`](../../lib/jido_lab/scenarios/support/agent.ex) |
| [`telegram-faq-bot`](../../lib/jido_lab/scenarios/support/examples/telegram_faq_bot/scenario.ex) | `answer-in-telegram` | [`agent.ex`](../../lib/jido_lab/scenarios/support/agent.ex) |
| [`ash-case-issue`](../../lib/jido_lab/scenarios/support/examples/ash_case_issue/scenario.ex) | `escalate-to-engineering` | [`agent.ex`](../../lib/jido_lab/scenarios/support/agent.ex) |
| [`support-lookup-to-escalation`](../../lib/jido_lab/scenarios/support/examples/lookup_to_escalation/scenario.ex) | `escalate-to-engineering` | [`agent.ex`](../../lib/jido_lab/scenarios/support/agent.ex) |
| [`ticket-sorter`](../../lib/jido_lab/scenarios/support/examples/ticket_sorter/scenario.ex) | `triage-the-queue` | [`agent.ex`](../../lib/jido_lab/scenarios/support/agent.ex) |
| [`support-queue-monitor`](../../lib/jido_lab/scenarios/support/examples/support_queue_monitor/scenario.ex) | `triage-the-queue` | [`agent.ex`](../../lib/jido_lab/scenarios/support/agent.ex) |
| [`duplicate-issue-finder`](../../lib/jido_lab/scenarios/support/examples/duplicate_issue_finder/scenario.ex) | `triage-the-queue` | [`agent.ex`](../../lib/jido_lab/scenarios/support/agent.ex) |
| [`support-desk`](../../lib/jido_lab/scenarios/support/examples/support_chat/scenario.ex) | `hand-off-to-a-person` | [`agent.ex`](../../lib/jido_lab/scenarios/support/agent.ex) |
| [`phone-handoff`](../../lib/jido_lab/scenarios/support/examples/phone_handoff/scenario.ex) | `hand-off-to-a-person` | [`agent.ex`](../../lib/jido_lab/scenarios/support/agent.ex) |

### `team-communication`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`chat-delivery`](../../lib/jido_lab/scenarios/team_communication/examples/chat_delivery/scenario.ex) | `route-messages` | [`agent.ex`](../../lib/jido_lab/scenarios/team_communication/agent.ex) |
| [`discord-telegram-bridge`](../../lib/jido_lab/scenarios/team_communication/examples/chat_bridge/scenario.ex) | `route-messages` | [`agent.ex`](../../lib/jido_lab/scenarios/team_communication/agent.ex) |
| [`chat-dispatch`](../../lib/jido_lab/scenarios/team_communication/examples/chat_dispatch/scenario.ex) | `route-messages` | Planned |
| [`eve-slack-agent-template`](../../lib/jido_lab/scenarios/team_communication/examples/eve_slack_agent_template/scenario.ex) | `handle-redelivery` | [`agent.ex`](../../lib/jido_lab/scenarios/team_communication/agent.ex) |
| [`chat-replay`](../../lib/jido_lab/scenarios/team_communication/examples/chat_replay/scenario.ex) | `handle-redelivery` | Planned |
| [`web-chat-history`](../../lib/jido_lab/scenarios/team_communication/examples/web_chat_history/scenario.ex) | `restore-a-conversation` | [`agent.ex`](../../lib/jido_lab/scenarios/team_communication/agent.ex) |
| [`eve-discord-agent-template`](../../lib/jido_lab/scenarios/team_communication/examples/eve_discord_agent_template/scenario.ex) | `restore-a-conversation` | [`agent.ex`](../../lib/jido_lab/scenarios/team_communication/agent.ex) |
| [`eve-chat-template`](../../lib/jido_lab/scenarios/team_communication/examples/eve_chat_template/scenario.ex) | `restore-a-conversation` | Planned |
| [`telegram-notes-assistant`](../../lib/jido_lab/scenarios/team_communication/examples/telegram_notes_assistant/scenario.ex) | `retain-preferences` | [`agent.ex`](../../lib/jido_lab/scenarios/team_communication/agent.ex) |
| [`eve-memory-agent-template`](../../lib/jido_lab/scenarios/team_communication/examples/eve_memory_agent_template/scenario.ex) | `retain-preferences` | [`agent.ex`](../../lib/jido_lab/scenarios/team_communication/agent.ex) |
| [`eve-mem0-template`](../../lib/jido_lab/scenarios/team_communication/examples/eve_mem0_template/scenario.ex) | `retain-preferences` | Planned |
| [`personal-agent-template`](../../lib/jido_lab/scenarios/team_communication/examples/personal_agent_template/scenario.ex) | `retain-preferences` | Planned |
| [`slack-company-brain-template`](../../lib/jido_lab/scenarios/team_communication/examples/slack_company_brain_template/scenario.ex) | `share-release-updates` | [`agent.ex`](../../lib/jido_lab/scenarios/team_communication/agent.ex) |
| [`kody-eve-template`](../../lib/jido_lab/scenarios/team_communication/examples/kody_eve_template/scenario.ex) | `share-release-updates` | [`agent.ex`](../../lib/jido_lab/scenarios/team_communication/agent.ex) |
| [`github-issue-digest`](../../lib/jido_lab/scenarios/team_communication/examples/github_issue_digest/scenario.ex) | `share-release-updates` | [`agent.ex`](../../lib/jido_lab/scenarios/team_communication/agent.ex) |

### `customer-coordination`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`email-triage`](../../lib/jido_lab/scenarios/customer_coordination/examples/email_triage/scenario.ex) | `triage-email` | [`agent.ex`](../../lib/jido_lab/scenarios/customer_coordination/agent.ex) |
| [`calendar-scheduling-bot`](../../lib/jido_lab/scenarios/customer_coordination/examples/calendar_scheduling_bot/scenario.ex) | `schedule-a-meeting` | [`agent.ex`](../../lib/jido_lab/scenarios/customer_coordination/agent.ex) |
| [`customer-onboarding-assistant`](../../lib/jido_lab/scenarios/customer_coordination/examples/customer_onboarding_assistant/scenario.ex) | `prepare-a-handoff` | [`agent.ex`](../../lib/jido_lab/scenarios/customer_coordination/agent.ex) |
| [`ash-folio`](../../lib/jido_lab/scenarios/customer_coordination/examples/folio_triage/scenario.ex) | `update-work-items` | [`agent.ex`](../../lib/jido_lab/scenarios/customer_coordination/agent.ex) |

### `document-work`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`telegram-file-intake`](../../lib/jido_lab/scenarios/document_work/examples/telegram_file_intake/scenario.ex) | `import-attachments` | [`agent.ex`](../../lib/jido_lab/scenarios/document_work/agent.ex) |
| [`gmail-attachment-index`](../../lib/jido_lab/scenarios/document_work/examples/gmail_attachment_index/scenario.ex) | `import-attachments` | [`agent.ex`](../../lib/jido_lab/scenarios/document_work/agent.ex) |
| [`workspace-chat-transcript`](../../lib/jido_lab/scenarios/document_work/examples/workspace_chat_transcript/scenario.ex) | `import-attachments` | Planned |
| [`receipt-reader`](../../lib/jido_lab/scenarios/document_work/examples/receipt_reader/scenario.ex) | `extract-and-normalize` | [`agent.ex`](../../lib/jido_lab/scenarios/document_work/agent.ex) |
| [`office-imports`](../../lib/jido_lab/scenarios/document_work/examples/office_imports/scenario.ex) | `extract-and-normalize` | [`agent.ex`](../../lib/jido_lab/scenarios/document_work/agent.ex) |
| [`text-change-review`](../../lib/jido_lab/scenarios/document_work/examples/text_change_review/scenario.ex) | `review-revisions` | [`agent.ex`](../../lib/jido_lab/scenarios/document_work/agent.ex) |
| [`eve-vercel-drives-starter`](../../lib/jido_lab/scenarios/document_work/examples/eve_vercel_drives_starter/scenario.ex) | `review-revisions` | [`agent.ex`](../../lib/jido_lab/scenarios/document_work/agent.ex) |
| [`connect-review-write`](../../lib/jido_lab/scenarios/document_work/examples/connect_review_write/scenario.ex) | `review-revisions` | [`agent.ex`](../../lib/jido_lab/scenarios/document_work/agent.ex) |
| [`compare-capture`](../../lib/jido_lab/scenarios/document_work/examples/compare_capture/scenario.ex) | `review-revisions` | [`agent.ex`](../../lib/jido_lab/scenarios/document_work/agent.ex) |
| [`spreadsheet-analyst`](../../lib/jido_lab/scenarios/document_work/examples/spreadsheet_analyst/scenario.ex) | `read-and-export` | [`agent.ex`](../../lib/jido_lab/scenarios/document_work/agent.ex) |

### `research-and-analysis`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`agent-documentation-reader`](../../lib/jido_lab/scenarios/research_and_analysis/examples/documentation_reader/scenario.ex) | `find-source-evidence` | [`agent.ex`](../../lib/jido_lab/scenarios/research_and_analysis/agent.ex) |
| [`workspace-source-index`](../../lib/jido_lab/scenarios/research_and_analysis/examples/source_index/scenario.ex) | `find-source-evidence` | [`agent.ex`](../../lib/jido_lab/scenarios/research_and_analysis/agent.ex) |
| [`workspace-repository-investigation`](../../lib/jido_lab/scenarios/research_and_analysis/examples/workspace_repository_investigation/scenario.ex) | `find-source-evidence` | [`agent.ex`](../../lib/jido_lab/scenarios/research_and_analysis/agent.ex) |
| [`eve-tanstack-start-template`](../../lib/jido_lab/scenarios/research_and_analysis/examples/eve_tanstack_start_template/scenario.ex) | `present-results` | [`agent.ex`](../../lib/jido_lab/scenarios/research_and_analysis/agent.ex) |
| [`eve-llm-council-template`](../../lib/jido_lab/scenarios/research_and_analysis/examples/eve_llm_council_template/scenario.ex) | `compare-answers` | [`agent.ex`](../../lib/jido_lab/scenarios/research_and_analysis/agent.ex) |

### `commerce`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`marketplace-listing`](../../lib/jido_lab/scenarios/commerce/examples/marketplace_listing/scenario.ex) | `manage-a-listing` | [`agent.ex`](../../lib/jido_lab/scenarios/commerce/agent.ex) |
| [`marketplace-demand`](../../lib/jido_lab/scenarios/commerce/examples/marketplace_demand/scenario.ex) | `manage-a-listing` | [`agent.ex`](../../lib/jido_lab/scenarios/commerce/agent.ex) |
| [`marketplace-sale`](../../lib/jido_lab/scenarios/commerce/examples/marketplace_sale/scenario.ex) | `coordinate-a-sale` | Planned |
| [`v3-action-builder`](../../lib/jido_lab/scenarios/commerce/examples/v3_action_builder/scenario.ex) | `coordinate-a-sale` | Planned |
| [`eve-commerce-platform-template`](../../lib/jido_lab/scenarios/commerce/examples/eve_commerce_platform_template/scenario.ex) | `shop-together` | [`agent.ex`](../../lib/jido_lab/scenarios/commerce/agent.ex) |

### `software-delivery`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`coding-cli-task-runner`](../../lib/jido_lab/scenarios/software_delivery/examples/coding_cli_task_runner/scenario.ex) | `run-a-coding-task` | [`agent.ex`](../../lib/jido_lab/scenarios/software_delivery/agent.ex) |
| [`coding-session-console`](../../lib/jido_lab/scenarios/software_delivery/examples/coding_session_console/scenario.ex) | `run-a-coding-task` | [`agent.ex`](../../lib/jido_lab/scenarios/software_delivery/agent.ex) |
| [`recover-coding-job`](../../lib/jido_lab/scenarios/software_delivery/examples/recover_coding_job/scenario.ex) | `run-a-coding-task` | [`agent.ex`](../../lib/jido_lab/scenarios/software_delivery/agent.ex) |
| [`eve-coding-agent-template`](../../lib/jido_lab/scenarios/software_delivery/examples/eve_coding_agent_template/scenario.ex) | `run-a-coding-task` | [`agent.ex`](../../lib/jido_lab/scenarios/software_delivery/agent.ex) |
| [`calculator-repair`](../../lib/jido_lab/scenarios/software_delivery/examples/calculator_repair/scenario.ex) | `verify-a-change` | [`agent.ex`](../../lib/jido_lab/scenarios/software_delivery/agent.ex) |
| [`independent-patch-acceptance`](../../lib/jido_lab/scenarios/software_delivery/examples/independent_patch_acceptance/scenario.ex) | `verify-a-change` | [`agent.ex`](../../lib/jido_lab/scenarios/software_delivery/agent.ex) |
| [`eve-software-factory-template`](../../lib/jido_lab/scenarios/software_delivery/examples/eve_software_factory_template/scenario.ex) | `deliver-a-change` | [`agent.ex`](../../lib/jido_lab/scenarios/software_delivery/agent.ex) |
| [`eve-sre-agent-template`](../../lib/jido_lab/scenarios/software_delivery/examples/eve_sre_agent_template/scenario.ex) | `investigate-an-incident` | [`agent.ex`](../../lib/jido_lab/scenarios/software_delivery/agent.ex) |

### `agent-operations`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`old-jido-failed-turn`](../../lib/jido_lab/scenarios/agent_operations/examples/failed_turn/scenario.ex) | `manage-turns` | [`agent.ex`](../../lib/jido_lab/scenarios/agent_operations/agent.ex) |
| [`v3-turn-control`](../../lib/jido_lab/scenarios/agent_operations/examples/v3_turn_control/scenario.ex) | `manage-turns` | Planned |
| [`v3-after-commit`](../../lib/jido_lab/scenarios/agent_operations/examples/v3_after_commit/scenario.ex) | `manage-turns` | Planned |
| [`v3-causal-trace`](../../lib/jido_lab/scenarios/agent_operations/examples/v3_causal_trace/scenario.ex) | `manage-turns` | Planned |
| [`turn-memory-recovery`](../../lib/jido_lab/scenarios/agent_operations/examples/turn_memory_recovery/scenario.ex) | `recover-work` | [`agent.ex`](../../lib/jido_lab/scenarios/agent_operations/agent.ex) |
| [`v3-job-recovery`](../../lib/jido_lab/scenarios/agent_operations/examples/v3_job_recovery/scenario.ex) | `recover-work` | [`agent.ex`](../../lib/jido_lab/scenarios/agent_operations/agent.ex) |
| [`mcp-task-recovery`](../../lib/jido_lab/scenarios/agent_operations/examples/mcp_task_recovery/scenario.ex) | `recover-work` | [`agent.ex`](../../lib/jido_lab/scenarios/agent_operations/agent.ex) |
| [`turn-memory-history`](../../lib/jido_lab/scenarios/agent_operations/examples/turn_memory_history/scenario.ex) | `restore-turn-context` | [`agent.ex`](../../lib/jido_lab/scenarios/agent_operations/agent.ex) |
| [`lab-request-reply`](../../lib/jido_lab/scenarios/agent_operations/examples/request_reply/scenario.ex) | `coordinate-workers` | [`agent.ex`](../../lib/jido_lab/scenarios/agent_operations/agent.ex) |
| [`lab-bus-swarm`](../../lib/jido_lab/scenarios/agent_operations/examples/bus_swarm/scenario.ex) | `coordinate-workers` | [`agent.ex`](../../lib/jido_lab/scenarios/agent_operations/agent.ex) |
| [`connect-catalog`](../../lib/jido_lab/scenarios/agent_operations/examples/connect_catalog/scenario.ex) | `use-tools` | [`agent.ex`](../../lib/jido_lab/scenarios/agent_operations/agent.ex) |
| [`connect-schema-drift`](../../lib/jido_lab/scenarios/agent_operations/examples/connect_schema_drift/scenario.ex) | `use-tools` | [`agent.ex`](../../lib/jido_lab/scenarios/agent_operations/agent.ex) |
| [`cli-mcp-capability`](../../lib/jido_lab/scenarios/agent_operations/examples/cli_mcp_capability/scenario.ex) | `use-tools` | [`agent.ex`](../../lib/jido_lab/scenarios/agent_operations/agent.ex) |
| [`jarvis-proposal`](../../lib/jido_lab/scenarios/agent_operations/examples/jarvis_proposal/scenario.ex) | `review-agent-state` | [`agent.ex`](../../lib/jido_lab/scenarios/agent_operations/agent.ex) |

### `workspace-work`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`agent-registry`](../../lib/jido_lab/scenarios/workspace_work/examples/agent_registry/scenario.ex) | `provision-workspaces` | [`agent.ex`](../../lib/jido_lab/scenarios/workspace_work/agent.ex) |
| [`workspace-skill-package`](../../lib/jido_lab/scenarios/workspace_work/examples/complete_skill_package/scenario.ex) | `provision-workspaces` | [`agent.ex`](../../lib/jido_lab/scenarios/workspace_work/agent.ex) |
| [`read-only`](../../lib/jido_lab/scenarios/workspace_work/examples/read_only/scenario.ex) | `control-file-access` | [`agent.ex`](../../lib/jido_lab/scenarios/workspace_work/agent.ex) |
| [`agent-copy`](../../lib/jido_lab/scenarios/workspace_work/examples/agent_copy/scenario.ex) | `control-file-access` | [`agent.ex`](../../lib/jido_lab/scenarios/workspace_work/agent.ex) |
| [`workspace-shared-board`](../../lib/jido_lab/scenarios/workspace_work/examples/shared_board/scenario.ex) | `keep-shared-records` | [`agent.ex`](../../lib/jido_lab/scenarios/workspace_work/agent.ex) |
| [`local-decision-log`](../../lib/jido_lab/scenarios/workspace_work/examples/local_decision_log/scenario.ex) | `keep-shared-records` | [`agent.ex`](../../lib/jido_lab/scenarios/workspace_work/agent.ex) |

### `review-and-approval`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`v3-review-risk`](../../lib/jido_lab/scenarios/review_and_approval/examples/risk_review/scenario.ex) | `review-work` | [`agent.ex`](../../lib/jido_lab/scenarios/review_and_approval/agent.ex) |
| [`work-system-review`](../../lib/jido_lab/scenarios/review_and_approval/examples/work_system_review/scenario.ex) | `review-work` | [`agent.ex`](../../lib/jido_lab/scenarios/review_and_approval/agent.ex) |
| [`documentation-checks`](../../lib/jido_lab/scenarios/review_and_approval/examples/documentation_checks/scenario.ex) | `review-work` | [`agent.ex`](../../lib/jido_lab/scenarios/review_and_approval/agent.ex) |
| [`policy-evidence`](../../lib/jido_lab/scenarios/review_and_approval/examples/policy_evidence/scenario.ex) | `review-work` | [`agent.ex`](../../lib/jido_lab/scenarios/review_and_approval/agent.ex) |
| [`section9-role-policy`](../../lib/jido_lab/scenarios/review_and_approval/examples/section9_role_policy/scenario.ex) | `enforce-role-policy` | [`agent.ex`](../../lib/jido_lab/scenarios/review_and_approval/agent.ex) |
| [`ash-actor-policy`](../../lib/jido_lab/scenarios/review_and_approval/examples/ash_actor_policy/scenario.ex) | `enforce-role-policy` | Planned |
| [`invoice-approval`](../../lib/jido_lab/scenarios/review_and_approval/examples/invoice_approval/scenario.ex) | `record-approval` | [`agent.ex`](../../lib/jido_lab/scenarios/review_and_approval/agent.ex) |
| [`audit-receipts`](../../lib/jido_lab/scenarios/review_and_approval/examples/audit_receipts/scenario.ex) | `record-approval` | [`agent.ex`](../../lib/jido_lab/scenarios/review_and_approval/agent.ex) |

### `content-publishing`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`eve-content-agent-template`](../../lib/jido_lab/scenarios/content_publishing/examples/eve_content_agent_template/scenario.ex) | `draft-content` | [`agent.ex`](../../lib/jido_lab/scenarios/content_publishing/agent.ex) |
| [`marketing-team-eve-template`](../../lib/jido_lab/scenarios/content_publishing/examples/marketing_team_eve_template/scenario.ex) | `draft-content` | Planned |
| [`sanity-copilot-eve-template`](../../lib/jido_lab/scenarios/content_publishing/examples/sanity_copilot_eve_template/scenario.ex) | `release-content` | [`agent.ex`](../../lib/jido_lab/scenarios/content_publishing/agent.ex) |
| [`eve-contentful-agent-template`](../../lib/jido_lab/scenarios/content_publishing/examples/eve_contentful_agent_template/scenario.ex) | `release-content` | [`agent.ex`](../../lib/jido_lab/scenarios/content_publishing/agent.ex) |

### `planning-and-monitoring`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`durable-goals-coach`](../../lib/jido_lab/scenarios/planning_and_monitoring/examples/durable_goals_coach/scenario.ex) | `plan-a-follow-up` | [`agent.ex`](../../lib/jido_lab/scenarios/planning_and_monitoring/agent.ex) |
| [`eve-voice-template`](../../lib/jido_lab/scenarios/planning_and_monitoring/examples/eve_voice_template/scenario.ex) | `plan-a-follow-up` | [`agent.ex`](../../lib/jido_lab/scenarios/planning_and_monitoring/agent.ex) |
| [`weather-briefing`](../../lib/jido_lab/scenarios/planning_and_monitoring/examples/weather_briefing/scenario.ex) | `monitor-conditions` | [`agent.ex`](../../lib/jido_lab/scenarios/planning_and_monitoring/agent.ex) |
| [`inventory-monitor`](../../lib/jido_lab/scenarios/planning_and_monitoring/examples/inventory_monitor/scenario.ex) | `monitor-conditions` | [`agent.ex`](../../lib/jido_lab/scenarios/planning_and_monitoring/agent.ex) |
| [`map-routing`](../../lib/jido_lab/scenarios/planning_and_monitoring/examples/map_routing/scenario.ex) | `solve-with-constraints` | [`agent.ex`](../../lib/jido_lab/scenarios/planning_and_monitoring/agent.ex) |
| [`nonogram-solver`](../../lib/jido_lab/scenarios/planning_and_monitoring/examples/nonogram_solver/scenario.ex) | `solve-with-constraints` | [`agent.ex`](../../lib/jido_lab/scenarios/planning_and_monitoring/agent.ex) |

### `source-archives`

The preview manifest lists all 17 source-only entries and their successors.
[Reference manifest](../../priv/references/index.json)
