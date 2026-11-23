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

    assert has_element?(settings, "#active-model", "openai:gpt-5-nano")

    {:ok, listing, _html} = live(recycle(conn), "/scenarios/marketplace-listing")
    chat = find_live_child(listing, "interaction-marketplace-listing")
    refute render(chat) =~ "openai:gpt-5-nano"
    refute has_element?(listing, "#source-preview button", "inference.ex")

    chat
    |> form("#listing-chat", chat: %{text: "set price to $12.50"})
    |> render_submit()

    assert has_element?(chat, ".listing-price", "$12.50")

    settings
    |> form("#model-settings", settings: %{mode: "lmstudio"})
    |> render_change()

    settings
    |> form("#model-settings", settings: %{mode: "lmstudio", model: "qwen/qwen3.8-27b"})
    |> render_submit()

    assert Settings.current() == %{"mode" => "lmstudio", "model" => "qwen/qwen3.8-27b"}
    {:ok, reopened, _html} = live(recycle(conn), "/settings")
    assert has_element?(reopened, "#active-model", "LM Studio · qwen/qwen3.8-27b")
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
