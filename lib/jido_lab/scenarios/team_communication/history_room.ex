defmodule Jido.Lab.WebChatHistory.ChatRuntime do
  alias Jido.Chat.Runtime.Storage.Memory

  use Jido.Chat.Runtime,
    jido: Jido.Lab.Runtime,
    storage: {Memory, Jido.Lab.WebChatHistory.Storage},
    room_definitions: %{"web" => Jido.Lab.WebChatHistory.Room}
end

defmodule Jido.Lab.WebChatHistory.Room do
  use Jido.Chat.Runtime.Room, name: "lab_web_chat_room"

  room do
    admin("operator")
    runtime(Jido.Lab.WebChatHistory.ChatRuntime)
    history_limit(2)
    member_limit(4)
  end
end
