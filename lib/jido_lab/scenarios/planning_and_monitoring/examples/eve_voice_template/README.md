# Approve a reminder in a voice session

The user asks for a reminder to call Casey at 13:05 UTC. A scripted
model transcribes the request, extracts the title and time, and
produces the spoken approval prompt. The voice host marks each
transcript as microphone input or assistant playback.

The assistant plays the exact word “approve.” The request stays
pending. A final “approve” from another session and a partial transcript
from the current session also leave it pending. A final microphone
approval from the current session schedules the reminder.

## Expected result

Replaying the user's approval leaves one scheduled reminder. The
Jido Timer plugin passes the delayed signal to a fixture scheduler.
The scheduler records the original due time and submits the signal to
the agent at 13:05 UTC. It delivers zero signals before that time and
one at the due time.

The default run uses synthetic audio clips and a scripted inference
client. The scheduler keeps the pending job in memory for one run.

## Run and verify

Open `/workbench/eve-voice-template`. Select **Run scenario**. Open **Test**
and select **Run tests** to run the ExUnit checks.

```sh
mix test lib/jido_lab/scenarios/planning_and_monitoring/examples/eve_voice_template
```

See the [Eve voice template](https://github.com/vercel/eve/tree/main/apps/templates/eve-voice-template)
for the source flow.
