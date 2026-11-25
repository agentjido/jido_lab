defmodule Jido.Lab.Web.SettingsLiveTest do
  use Jido.Lab.Web.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Jido.Lab.Inference
  alias Jido.Lab.Inference.Settings

  test "saves one model for the Lab and validates hosted provider IDs", %{conn: conn} do
    original = Settings.current()
    on_exit(fn -> Settings.save(original) end)

    {:ok, settings, _html} = live(conn, "/settings")

    settings
    |> form("#model-settings", settings: %{mode: "hosted"})
    |> render_change()

    settings
    |> form("#model-settings", settings: %{mode: "hosted", model: "unknown:small"})
    |> render_submit()

    assert has_element?(settings, "#model-status", "provider:model format")
    assert Settings.current() == original

    settings
    |> form("#model-settings", settings: %{mode: "hosted", model: "openai:gpt-5-nano"})
    |> render_submit()

    assert has_element?(settings, "#settings_model[value='openai:gpt-5-nano']")

    settings
    |> form("#model-settings", settings: %{mode: "lmstudio"})
    |> render_change()

    settings
    |> form("#model-settings", settings: %{mode: "lmstudio", model: "qwen/qwen3.8-27b"})
    |> render_submit()

    selection = Settings.current()
    assert selection["mode"] == "lmstudio"
    assert selection["model"] == "qwen/qwen3.8-27b"
    assert Settings.enabled?(selection) == Settings.enabled?(original)

    {:ok, reopened, _html} = live(recycle(conn), "/settings")
    assert has_element?(reopened, "#settings_model[value='qwen/qwen3.8-27b']")
  end

  test "the header switches inference across pages and keeps the saved model", %{conn: conn} do
    original = Settings.current()
    on_exit(fn -> Settings.save(original) end)
    assert {:ok, _} = Settings.save(%{"mode" => "lmstudio", "model" => "qwen/qwen3.8-27b"})

    {:ok, workbench, _html} = live(conn, "/workbench/req-llm-verified-patch")
    {:ok, settings, _html} = live(recycle(conn), "/settings")
    assert has_element?(workbench, "#inference-mode button[aria-pressed=true]", "Live LLM")
    assert has_element?(workbench, "#wb-run-inference strong", "Live LLM")
    assert has_element?(workbench, "#wb-run-inference", "LM Studio · qwen/qwen3.8-27b")

    workbench |> element("#inference-mode button", "Offline") |> render_click()

    assert Inference.agent_options([]) == {:error, :offline}
    assert Inference.generate_text("Hello") == {:error, :offline}
    assert Settings.current()["model"] == "qwen/qwen3.8-27b"
    assert has_element?(settings, "#inference-mode button[aria-pressed=true]", "Offline")
    assert has_element?(workbench, "#wb-run-inference strong", "Scripted LLM responses")
    assert has_element?(workbench, "#wb-run-inference", "Switch to Live LLM in the header")

    settings |> element("#inference-mode button", "Live LLM") |> render_click()

    assert {:ok, "lmstudio:qwen/qwen3.8-27b", _} = Inference.agent_options([])
    assert has_element?(workbench, "#inference-mode button[aria-pressed=true]", "Live LLM")
    assert has_element?(workbench, "#wb-run-inference strong", "Live LLM")

    {:ok, signal_only, _html} = live(recycle(conn), "/workbench/req-llm-preserve-concurrent-edit")
    assert has_element?(signal_only, "#wb-run-inference", "No LLM")

    for id <- ~w(req-llm-fix-regression-test req-llm-review-patch req-llm-trace-lookup) do
      {:ok, scenario, _html} = live(recycle(conn), "/workbench/#{id}")
      assert has_element?(scenario, "#wb-run-inference strong", "Live LLM")
      assert has_element?(scenario, "#wb-run-inference", "LM Studio · qwen/qwen3.8-27b")
    end
  end

  test "uses the saved model and returns the ReqLLM response with caller options" do
    original = Settings.current()
    on_exit(fn -> Settings.save(original) end)

    assert {:ok, _} = Settings.save(%{"mode" => "offline"})
    assert Inference.generate_text("Hello") == {:error, :offline}
    assert Inference.stream_text("Hello", max_tokens: 25) == {:error, :offline}

    assert {:ok, _} = Settings.save(%{"mode" => "lmstudio", "model" => "lab-test"})

    plug = fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      request = Jason.decode!(body)
      assert request["model"] == "lab-test"
      assert request["max_tokens"] == 25

      Req.Test.json(conn, %{
        id: "chatcmpl-lab-test",
        object: "chat.completion",
        model: "lab-test",
        choices: [
          %{index: 0, message: %{role: "assistant", content: "Hello"}, finish_reason: "stop"}
        ],
        usage: %{prompt_tokens: 3, completion_tokens: 1, total_tokens: 4}
      })
    end

    assert {:ok, %ReqLLM.Response{} = response} =
             Inference.generate_text("Hello", max_tokens: 25, req_http_options: [plug: plug])

    assert ReqLLM.Response.text(response) == "Hello"
    assert ReqLLM.Response.usage(response).output_tokens == 1
  end
end
