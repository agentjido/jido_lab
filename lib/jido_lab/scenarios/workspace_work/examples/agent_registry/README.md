# Install a fixed agent manifest in two sandboxes

Install one version of a local manifest into two independent Realm file
sandboxes. The installer checks the declared SHA-256 digests before it writes
the files. It reads both installs back and checks the digests again.

## Expected result

Both sandboxes contain the same guide, instructions, and manifest. A Jido AI
agent uses the installed instructions and the manifest's tool list for each
request. The scripted model calls the guide reader and uses its result. It
also requests the draft writer. Jido rejects that call, and the file lists
show that it wrote no draft. Modified source bytes fail the checksum check
before the installer writes any files.

The proof uses local Realm file sandboxes and a scripted model. It checks
file separation and tool scope in the agent graph.

## Run it

Use the [Lab workbench](/workbench/agent-registry) or run:

```sh
mix test lib/jido_lab/scenarios/workspace_work/examples/agent_registry
```

[Agent registry discussion](https://github.com/vercel/eve/discussions/2091).
