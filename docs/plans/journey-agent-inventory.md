# Lab journey agent inventory

This review covers the catalog at commit `736a826`. The journey index assigns
111 entries to 13 journeys. There are 81 runnable scenarios, 13 planned
scenarios, and 17 source previews. Support already groups its nine runnable
scenarios under one agent. The other 72 runnable scenarios need a journey
migration. Two Agent Operations scenarios already share an agent with each
other. In 31 runnable scenarios, the primary agent is declared inside
`scenario.ex`. [Journey index](../../journey_old/lib/jido_lab/journeys.exs)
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
· [Support agent](../../journey_old/lib/jido_lab/scenarios/support/agent.ex)

## Shared code

- **Team Communication.** The shared agent handles incoming Chat signals.
  Discord uses the admitted Chat plugin connection. Local fixtures give their
  calls a destination in runtime context. Web Chat History continues to use a
  managed room and calls the journey agent to read history after reconnect.
  [Journey agent](../../journey_old/lib/jido_lab/scenarios/team_communication/agent.ex)
  · [Managed room](../../journey_old/lib/jido_lab/scenarios/team_communication/history_room.ex)
- **Software Delivery.** Job recovery, patch acceptance, and Software Factory
  share the detached run workflow. The ACP fixture stays separate.
  [Coding run](../../journey_old/lib/jido_lab/scenarios/software_delivery/coding_run.ex)
  · [ACP fixture](../../journey_old/lib/jido_lab/scenarios/software_delivery/harness/acp_fixture.ex)
- **Agent Operations.** The journey agent keeps the existing Turn Memory
  module name. Job recovery restarts a runtime with its file checkpoint. The
  bus example uses dedicated subscriber workers.
  [Journey agent](../../journey_old/lib/jido_lab/scenarios/agent_operations/agent.ex)
  · [Subscriber worker](../../journey_old/lib/jido_lab/scenarios/agent_operations/swarm_worker.ex)
- **Source Archives.** The 17 entries load from the reference manifest.
  [Source previews](../../journey_old/priv/references)

## Scenario index

Each row gives the current scenario entry and current primary agent source.
Planned entries have an example folder and no primary agent.

### `support`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`telegram-case-lookup`](../../journey_old/lib/jido_lab/scenarios/support/examples/telegram_case_lookup/scenario.ex) | `answer-in-telegram` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/support/agent.ex) |
| [`telegram-faq-bot`](../../journey_old/lib/jido_lab/scenarios/support/examples/telegram_faq_bot/scenario.ex) | `answer-in-telegram` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/support/agent.ex) |
| [`ash-case-issue`](../../journey_old/lib/jido_lab/scenarios/support/examples/ash_case_issue/scenario.ex) | `escalate-to-engineering` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/support/agent.ex) |
| [`support-lookup-to-escalation`](../../journey_old/lib/jido_lab/scenarios/support/examples/lookup_to_escalation/scenario.ex) | `escalate-to-engineering` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/support/agent.ex) |
| [`ticket-sorter`](../../journey_old/lib/jido_lab/scenarios/support/examples/ticket_sorter/scenario.ex) | `triage-the-queue` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/support/agent.ex) |
| [`support-queue-monitor`](../../journey_old/lib/jido_lab/scenarios/support/examples/support_queue_monitor/scenario.ex) | `triage-the-queue` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/support/agent.ex) |
| [`duplicate-issue-finder`](../../journey_old/lib/jido_lab/scenarios/support/examples/duplicate_issue_finder/scenario.ex) | `triage-the-queue` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/support/agent.ex) |
| [`support-desk`](../../journey_old/lib/jido_lab/scenarios/support/examples/support_chat/scenario.ex) | `hand-off-to-a-person` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/support/agent.ex) |
| [`phone-handoff`](../../journey_old/lib/jido_lab/scenarios/support/examples/phone_handoff/scenario.ex) | `hand-off-to-a-person` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/support/agent.ex) |

### `team-communication`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`chat-delivery`](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/chat_delivery/scenario.ex) | `route-messages` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/team_communication/agent.ex) |
| [`discord-telegram-bridge`](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/chat_bridge/scenario.ex) | `route-messages` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/team_communication/agent.ex) |
| [`chat-dispatch`](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/chat_dispatch/scenario.ex) | `route-messages` | Planned |
| [`eve-slack-agent-template`](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/eve_slack_agent_template/scenario.ex) | `handle-redelivery` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/team_communication/agent.ex) |
| [`chat-replay`](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/chat_replay/scenario.ex) | `handle-redelivery` | Planned |
| [`web-chat-history`](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/web_chat_history/scenario.ex) | `restore-a-conversation` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/team_communication/agent.ex) |
| [`eve-discord-agent-template`](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/eve_discord_agent_template/scenario.ex) | `restore-a-conversation` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/team_communication/agent.ex) |
| [`eve-chat-template`](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/eve_chat_template/scenario.ex) | `restore-a-conversation` | Planned |
| [`telegram-notes-assistant`](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/telegram_notes_assistant/scenario.ex) | `retain-preferences` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/team_communication/agent.ex) |
| [`eve-memory-agent-template`](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/eve_memory_agent_template/scenario.ex) | `retain-preferences` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/team_communication/agent.ex) |
| [`eve-mem0-template`](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/eve_mem0_template/scenario.ex) | `retain-preferences` | Planned |
| [`personal-agent-template`](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/personal_agent_template/scenario.ex) | `retain-preferences` | Planned |
| [`slack-company-brain-template`](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/slack_company_brain_template/scenario.ex) | `share-release-updates` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/team_communication/agent.ex) |
| [`kody-eve-template`](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/kody_eve_template/scenario.ex) | `share-release-updates` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/team_communication/agent.ex) |
| [`github-issue-digest`](../../journey_old/lib/jido_lab/scenarios/team_communication/examples/github_issue_digest/scenario.ex) | `share-release-updates` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/team_communication/agent.ex) |

### `customer-coordination`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`email-triage`](../../journey_old/lib/jido_lab/scenarios/customer_coordination/examples/email_triage/scenario.ex) | `triage-email` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/customer_coordination/agent.ex) |
| [`calendar-scheduling-bot`](../../journey_old/lib/jido_lab/scenarios/customer_coordination/examples/calendar_scheduling_bot/scenario.ex) | `schedule-a-meeting` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/customer_coordination/agent.ex) |
| [`customer-onboarding-assistant`](../../journey_old/lib/jido_lab/scenarios/customer_coordination/examples/customer_onboarding_assistant/scenario.ex) | `prepare-a-handoff` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/customer_coordination/agent.ex) |
| [`ash-folio`](../../journey_old/lib/jido_lab/scenarios/customer_coordination/examples/folio_triage/scenario.ex) | `update-work-items` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/customer_coordination/agent.ex) |

### `document-work`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`telegram-file-intake`](../../journey_old/lib/jido_lab/scenarios/document_work/examples/telegram_file_intake/scenario.ex) | `import-attachments` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/document_work/agent.ex) |
| [`gmail-attachment-index`](../../journey_old/lib/jido_lab/scenarios/document_work/examples/gmail_attachment_index/scenario.ex) | `import-attachments` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/document_work/agent.ex) |
| [`workspace-chat-transcript`](../../journey_old/lib/jido_lab/scenarios/document_work/examples/workspace_chat_transcript/scenario.ex) | `import-attachments` | Planned |
| [`receipt-reader`](../../journey_old/lib/jido_lab/scenarios/document_work/examples/receipt_reader/scenario.ex) | `extract-and-normalize` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/document_work/agent.ex) |
| [`office-imports`](../../journey_old/lib/jido_lab/scenarios/document_work/examples/office_imports/scenario.ex) | `extract-and-normalize` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/document_work/agent.ex) |
| [`text-change-review`](../../journey_old/lib/jido_lab/scenarios/document_work/examples/text_change_review/scenario.ex) | `review-revisions` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/document_work/agent.ex) |
| [`eve-vercel-drives-starter`](../../journey_old/lib/jido_lab/scenarios/document_work/examples/eve_vercel_drives_starter/scenario.ex) | `review-revisions` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/document_work/agent.ex) |
| [`connect-review-write`](../../journey_old/lib/jido_lab/scenarios/document_work/examples/connect_review_write/scenario.ex) | `review-revisions` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/document_work/agent.ex) |
| [`compare-capture`](../../journey_old/lib/jido_lab/scenarios/document_work/examples/compare_capture/scenario.ex) | `review-revisions` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/document_work/agent.ex) |
| [`spreadsheet-analyst`](../../journey_old/lib/jido_lab/scenarios/document_work/examples/spreadsheet_analyst/scenario.ex) | `read-and-export` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/document_work/agent.ex) |

### `research-and-analysis`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`agent-documentation-reader`](../../journey_old/lib/jido_lab/scenarios/research_and_analysis/examples/documentation_reader/scenario.ex) | `find-source-evidence` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/research_and_analysis/agent.ex) |
| [`workspace-source-index`](../../journey_old/lib/jido_lab/scenarios/research_and_analysis/examples/source_index/scenario.ex) | `find-source-evidence` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/research_and_analysis/agent.ex) |
| [`workspace-repository-investigation`](../../journey_old/lib/jido_lab/scenarios/research_and_analysis/examples/workspace_repository_investigation/scenario.ex) | `find-source-evidence` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/research_and_analysis/agent.ex) |
| [`eve-tanstack-start-template`](../../journey_old/lib/jido_lab/scenarios/research_and_analysis/examples/eve_tanstack_start_template/scenario.ex) | `present-results` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/research_and_analysis/agent.ex) |
| [`eve-llm-council-template`](../../journey_old/lib/jido_lab/scenarios/research_and_analysis/examples/eve_llm_council_template/scenario.ex) | `compare-answers` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/research_and_analysis/agent.ex) |

### `commerce`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`marketplace-listing`](../../journey_old/lib/jido_lab/scenarios/commerce/examples/marketplace_listing/scenario.ex) | `manage-a-listing` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/commerce/agent.ex) |
| [`marketplace-demand`](../../journey_old/lib/jido_lab/scenarios/commerce/examples/marketplace_demand/scenario.ex) | `manage-a-listing` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/commerce/agent.ex) |
| [`marketplace-sale`](../../journey_old/lib/jido_lab/scenarios/commerce/examples/marketplace_sale/scenario.ex) | `coordinate-a-sale` | Planned |
| [`v3-action-builder`](../../journey_old/lib/jido_lab/scenarios/commerce/examples/v3_action_builder/scenario.ex) | `coordinate-a-sale` | Planned |
| [`eve-commerce-platform-template`](../../journey_old/lib/jido_lab/scenarios/commerce/examples/eve_commerce_platform_template/scenario.ex) | `shop-together` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/commerce/agent.ex) |

### `software-delivery`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`coding-cli-task-runner`](../../journey_old/lib/jido_lab/scenarios/software_delivery/examples/coding_cli_task_runner/scenario.ex) | `run-a-coding-task` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/software_delivery/agent.ex) |
| [`coding-session-console`](../../journey_old/lib/jido_lab/scenarios/software_delivery/examples/coding_session_console/scenario.ex) | `run-a-coding-task` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/software_delivery/agent.ex) |
| [`recover-coding-job`](../../journey_old/lib/jido_lab/scenarios/software_delivery/examples/recover_coding_job/scenario.ex) | `run-a-coding-task` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/software_delivery/agent.ex) |
| [`eve-coding-agent-template`](../../journey_old/lib/jido_lab/scenarios/software_delivery/examples/eve_coding_agent_template/scenario.ex) | `run-a-coding-task` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/software_delivery/agent.ex) |
| [`calculator-repair`](../../journey_old/lib/jido_lab/scenarios/software_delivery/examples/calculator_repair/scenario.ex) | `verify-a-change` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/software_delivery/agent.ex) |
| [`independent-patch-acceptance`](../../journey_old/lib/jido_lab/scenarios/software_delivery/examples/independent_patch_acceptance/scenario.ex) | `verify-a-change` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/software_delivery/agent.ex) |
| [`eve-software-factory-template`](../../journey_old/lib/jido_lab/scenarios/software_delivery/examples/eve_software_factory_template/scenario.ex) | `deliver-a-change` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/software_delivery/agent.ex) |
| [`eve-sre-agent-template`](../../journey_old/lib/jido_lab/scenarios/software_delivery/examples/eve_sre_agent_template/scenario.ex) | `investigate-an-incident` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/software_delivery/agent.ex) |

### `agent-operations`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`old-jido-failed-turn`](../../journey_old/lib/jido_lab/scenarios/agent_operations/examples/failed_turn/scenario.ex) | `manage-turns` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/agent_operations/agent.ex) |
| [`v3-turn-control`](../../journey_old/lib/jido_lab/scenarios/agent_operations/examples/v3_turn_control/scenario.ex) | `manage-turns` | Planned |
| [`v3-after-commit`](../../journey_old/lib/jido_lab/scenarios/agent_operations/examples/v3_after_commit/scenario.ex) | `manage-turns` | Planned |
| [`v3-causal-trace`](../../journey_old/lib/jido_lab/scenarios/agent_operations/examples/v3_causal_trace/scenario.ex) | `manage-turns` | Planned |
| [`turn-memory-recovery`](../../journey_old/lib/jido_lab/scenarios/agent_operations/examples/turn_memory_recovery/scenario.ex) | `recover-work` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/agent_operations/agent.ex) |
| [`v3-job-recovery`](../../journey_old/lib/jido_lab/scenarios/agent_operations/examples/v3_job_recovery/scenario.ex) | `recover-work` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/agent_operations/agent.ex) |
| [`mcp-task-recovery`](../../journey_old/lib/jido_lab/scenarios/agent_operations/examples/mcp_task_recovery/scenario.ex) | `recover-work` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/agent_operations/agent.ex) |
| [`turn-memory-history`](../../journey_old/lib/jido_lab/scenarios/agent_operations/examples/turn_memory_history/scenario.ex) | `restore-turn-context` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/agent_operations/agent.ex) |
| [`lab-request-reply`](../../journey_old/lib/jido_lab/scenarios/agent_operations/examples/request_reply/scenario.ex) | `coordinate-workers` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/agent_operations/agent.ex) |
| [`lab-bus-swarm`](../../journey_old/lib/jido_lab/scenarios/agent_operations/examples/bus_swarm/scenario.ex) | `coordinate-workers` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/agent_operations/agent.ex) |
| [`connect-catalog`](../../journey_old/lib/jido_lab/scenarios/agent_operations/examples/connect_catalog/scenario.ex) | `use-tools` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/agent_operations/agent.ex) |
| [`connect-schema-drift`](../../journey_old/lib/jido_lab/scenarios/agent_operations/examples/connect_schema_drift/scenario.ex) | `use-tools` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/agent_operations/agent.ex) |
| [`cli-mcp-capability`](../../journey_old/lib/jido_lab/scenarios/agent_operations/examples/cli_mcp_capability/scenario.ex) | `use-tools` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/agent_operations/agent.ex) |
| [`jarvis-proposal`](../../journey_old/lib/jido_lab/scenarios/agent_operations/examples/jarvis_proposal/scenario.ex) | `review-agent-state` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/agent_operations/agent.ex) |

### `workspace-work`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`agent-registry`](../../journey_old/lib/jido_lab/scenarios/workspace_work/examples/agent_registry/scenario.ex) | `provision-workspaces` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/workspace_work/agent.ex) |
| [`workspace-skill-package`](../../journey_old/lib/jido_lab/scenarios/workspace_work/examples/complete_skill_package/scenario.ex) | `provision-workspaces` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/workspace_work/agent.ex) |
| [`read-only`](../../journey_old/lib/jido_lab/scenarios/workspace_work/examples/read_only/scenario.ex) | `control-file-access` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/workspace_work/agent.ex) |
| [`agent-copy`](../../journey_old/lib/jido_lab/scenarios/workspace_work/examples/agent_copy/scenario.ex) | `control-file-access` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/workspace_work/agent.ex) |
| [`workspace-shared-board`](../../journey_old/lib/jido_lab/scenarios/workspace_work/examples/shared_board/scenario.ex) | `keep-shared-records` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/workspace_work/agent.ex) |
| [`local-decision-log`](../../journey_old/lib/jido_lab/scenarios/workspace_work/examples/local_decision_log/scenario.ex) | `keep-shared-records` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/workspace_work/agent.ex) |

### `review-and-approval`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`v3-review-risk`](../../journey_old/lib/jido_lab/scenarios/review_and_approval/examples/risk_review/scenario.ex) | `review-work` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/review_and_approval/agent.ex) |
| [`work-system-review`](../../journey_old/lib/jido_lab/scenarios/review_and_approval/examples/work_system_review/scenario.ex) | `review-work` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/review_and_approval/agent.ex) |
| [`documentation-checks`](../../journey_old/lib/jido_lab/scenarios/review_and_approval/examples/documentation_checks/scenario.ex) | `review-work` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/review_and_approval/agent.ex) |
| [`policy-evidence`](../../journey_old/lib/jido_lab/scenarios/review_and_approval/examples/policy_evidence/scenario.ex) | `review-work` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/review_and_approval/agent.ex) |
| [`section9-role-policy`](../../journey_old/lib/jido_lab/scenarios/review_and_approval/examples/section9_role_policy/scenario.ex) | `enforce-role-policy` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/review_and_approval/agent.ex) |
| [`ash-actor-policy`](../../journey_old/lib/jido_lab/scenarios/review_and_approval/examples/ash_actor_policy/scenario.ex) | `enforce-role-policy` | Planned |
| [`invoice-approval`](../../journey_old/lib/jido_lab/scenarios/review_and_approval/examples/invoice_approval/scenario.ex) | `record-approval` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/review_and_approval/agent.ex) |
| [`audit-receipts`](../../journey_old/lib/jido_lab/scenarios/review_and_approval/examples/audit_receipts/scenario.ex) | `record-approval` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/review_and_approval/agent.ex) |

### `content-publishing`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`eve-content-agent-template`](../../journey_old/lib/jido_lab/scenarios/content_publishing/examples/eve_content_agent_template/scenario.ex) | `draft-content` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/content_publishing/agent.ex) |
| [`marketing-team-eve-template`](../../journey_old/lib/jido_lab/scenarios/content_publishing/examples/marketing_team_eve_template/scenario.ex) | `draft-content` | Planned |
| [`sanity-copilot-eve-template`](../../journey_old/lib/jido_lab/scenarios/content_publishing/examples/sanity_copilot_eve_template/scenario.ex) | `release-content` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/content_publishing/agent.ex) |
| [`eve-contentful-agent-template`](../../journey_old/lib/jido_lab/scenarios/content_publishing/examples/eve_contentful_agent_template/scenario.ex) | `release-content` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/content_publishing/agent.ex) |

### `planning-and-monitoring`

| Scenario | Use case | Current primary agent source |
| --- | --- | --- |
| [`durable-goals-coach`](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/examples/durable_goals_coach/scenario.ex) | `plan-a-follow-up` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/agent.ex) |
| [`eve-voice-template`](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/examples/eve_voice_template/scenario.ex) | `plan-a-follow-up` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/agent.ex) |
| [`weather-briefing`](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/examples/weather_briefing/scenario.ex) | `monitor-conditions` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/agent.ex) |
| [`inventory-monitor`](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/examples/inventory_monitor/scenario.ex) | `monitor-conditions` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/agent.ex) |
| [`map-routing`](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/examples/map_routing/scenario.ex) | `solve-with-constraints` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/agent.ex) |
| [`nonogram-solver`](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/examples/nonogram_solver/scenario.ex) | `solve-with-constraints` | [`agent.ex`](../../journey_old/lib/jido_lab/scenarios/planning_and_monitoring/agent.ex) |

### `source-archives`

The preview manifest lists all 17 source-only entries and their successors.
[Reference manifest](../../journey_old/priv/references/index.json)
