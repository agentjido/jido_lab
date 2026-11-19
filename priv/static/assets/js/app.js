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
    ChatMessages: {
      mounted() {
        this.el.scrollTop = this.el.scrollHeight;
      },
      beforeUpdate() {
        const { scrollHeight, clientHeight, scrollTop } = this.el;
        this.follow = scrollHeight - clientHeight - scrollTop < 24;
      },
      updated() {
        if (this.follow) this.el.scrollTop = this.el.scrollHeight;
      },
    },
  },
  params: { _csrf_token: csrfToken },
});
liveSocket.connect();
