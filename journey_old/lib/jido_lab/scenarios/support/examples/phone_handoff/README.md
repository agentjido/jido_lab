# Hand off an interrupted phone call

A fixture sends Conversation Relay JSON frames to a Jido agent. The agent
starts with an interruptible greeting. A caller interrupts playback and
says “Please connect me to a person.” The fixture sends both a partial
transcript and the final prompt. The handoff ends the scripted session
with a reason code and the fixture call reference.

## Expected result

The transcript contains the words played before the interruption, the
interruption time, and the final caller prompt. The interruption and
partial prompt produce zero handoff frames. The final request produces
one `end` frame. A repeat request produces zero additional frames. An
ordinary reply after the interruption leaves the session open.

The Lab simulates the provider frames, the operator request, and the model
review. The fixture covers a single interruption and a fixed caller request.
The run uses no phone number or socket.

## Run and verify

Open `/workbench/phone-handoff`. Select **Run scenario**. Open **Test** and
select **Run tests** for the ExUnit checks.

```sh
mix run -e 'IO.inspect(Jido.Lab.PhoneHandoff.exercise())'
mix test lib/jido_lab/scenarios/support/examples/phone_handoff
```

[Conversation Relay WebSocket messages](https://www.twilio.com/docs/voice/conversationrelay/websocket-messages)
