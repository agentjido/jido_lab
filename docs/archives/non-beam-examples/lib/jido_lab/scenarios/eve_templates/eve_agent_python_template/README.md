# Update a shared task list through a Python service

A caller asks a Jido ReAct agent to create “Renew the domain” by
December 2, 2026. A scripted model calls the typed create tool. The
Python HTTP service commits the task to SQLite and closes the
connection before it sends a response.

The create tool retries with the same idempotency key. The service
finds the committed record and returns its ID. The scripted model
then calls the list tool and cites the same ID in its reply.

## Expected result

The Python service records two create requests with one key and one
stored task. The task has the requested title and date. Both the
retry response and the agent reply identify the stored task.

This example uses Python 3 and its standard-library HTTP and SQLite
modules. The service binds to a local port and keeps the database in
memory for the run. The scripted model runs through Jido's inference
client. No Python packages or model credentials are required.

## Run and verify

Open `/workbench/eve-agent-python-template`. Select **Start run**, then
**Run next step**. Select **Verify**, then **Verify example** to run
the ExUnit checks.

```sh
mix test lib/jido_lab/scenarios/eve_templates/eve_agent_python_template
```

See the [Eve Python agent template](https://github.com/vercel/eve/tree/main/apps/templates/eve-agent-python-template)
for the FastAPI source flow.
