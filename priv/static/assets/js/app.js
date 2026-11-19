const csrfToken = document.querySelector("meta[name='csrf-token']").content;
const liveSocket = new LiveView.LiveSocket("/live", Phoenix.Socket, {
  hooks: {
    ListingChat: {
      mounted() {
        this.handleEvent("listing-chat-sent", () => {
          this.el.reset();
          const messages = document.getElementById("listing-messages");
          if (messages) messages.scrollTop = messages.scrollHeight;
        });
      },
    },
  },
  params: { _csrf_token: csrfToken },
});
liveSocket.connect();
