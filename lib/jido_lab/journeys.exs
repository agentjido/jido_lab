[
  {"coding-agent", "Coding agent",
   "Explore and edit a repository with a Jido agent and Realm file tools.", [],
   [
     {"inspect-a-repository", "Inspect a repository",
      "Find source in Realm and explain its behavior with citations.",
      ["req-llm-inspect", "req-llm-trace-lookup"]},
     {"verify-a-patch", "Make and verify a patch",
      "Apply an issue, protect concurrent edits, and check the observed revision.",
      [
        "req-llm-verified-patch",
        "req-llm-preserve-concurrent-edit",
        "req-llm-fix-regression-test",
        "req-llm-exact-revision-approval",
        "req-llm-named-realm-check",
        "req-llm-multi-file-conflict",
        "req-llm-isolate-tasks",
        "req-llm-recover-check-reply",
        "req-llm-cancel-check",
        "req-llm-resume-approval"
      ]},
     {"review-a-patch", "Review a patch",
      "Review a candidate diff and apply feedback to its exact revision.",
      ["req-llm-review-patch", "req-llm-review-commit"]},
     {"deliver-a-patch", "Deliver a patch",
      "Check a candidate commit, review it, and publish a draft pull request.",
      ["req-llm-publish-draft", "req-llm-issue-to-draft"]}
   ]}
]
