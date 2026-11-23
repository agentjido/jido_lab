const csrfToken = document.querySelector("meta[name='csrf-token']").content;
const liveSocket = new LiveView.LiveSocket("/live", Phoenix.Socket, {
  hooks: {
    WorkbenchPanes: {
      mounted() {
        this.handleEvent("workbench-focus", ({ id }) => {
          requestAnimationFrame(() => {
            const target = this.el.querySelector("#" + CSS.escape(id));
            if (!target) return;

            if (id === "highlighted-source") {
              target.focus({ preventScroll: true });
              target.previousElementSibling?.scrollIntoView({ block: "nearest" });
            } else {
              target.focus();
            }
          });
        });
        this.storageKey = "jido-lab.panes";
        this.sizes = {};
        try {
          const saved = JSON.parse(localStorage.getItem(this.storageKey));
          for (const pane of ["explorer", "inspector", "source"]) {
            if (Number.isFinite(saved?.[pane])) this.sizes[pane] = saved[pane];
          }
        } catch {
          // The layout still works when browser storage is unavailable.
        }

        this.listeners = new AbortController();
        const options = { signal: this.listeners.signal };
        this.el.addEventListener("pointerdown", event => this.startDrag(event), options);
        this.el.addEventListener("pointermove", event => this.moveDrag(event), options);
        for (const type of ["pointerup", "pointercancel", "lostpointercapture"]) {
          this.el.addEventListener(type, event => this.endDrag(event), options);
        }
        this.el.addEventListener("keydown", event => this.resizeWithKey(event), options);
        this.el.addEventListener("dblclick", event => {
          const handle = this.handle(event);
          if (!handle) return;
          delete this.sizes[handle.dataset.pane];
          this.applySizes();
          this.saveSizes();
        }, options);

        this.observer = new ResizeObserver(() => this.updateHandles());
        this.observer.observe(this.el);
        this.observer.observe(this.el.querySelector('[data-pane="inspector"]'));
        this.applySizes();
      },
      updated() {
        if (this.drag && !this.drag.handle.isConnected) this.endDrag();
        this.applySizes();
        cancelAnimationFrame(this.handleFrame);
        this.handleFrame = requestAnimationFrame(() => this.updateHandles());
      },
      destroyed() {
        this.listeners.abort();
        this.observer.disconnect();
        cancelAnimationFrame(this.handleFrame);
      },
      handle(event) {
        return event.target.closest(".wb-pane-separator");
      },
      applySizes() {
        for (const pane of ["explorer", "inspector", "source"]) {
          const property = "--wb-user-" + pane;
          const size = this.sizes[pane];
          if (size === undefined) this.el.style.removeProperty(property);
          else this.el.style.setProperty(property, size + "px");
        }
        this.updateHandles();
      },
      saveSizes() {
        try {
          localStorage.setItem(this.storageKey, JSON.stringify(this.sizes));
        } catch {
          // Keep the size for the current session.
        }
      },
      updateHandles() {
        for (const handle of this.el.querySelectorAll(".wb-pane-separator")) {
          if (!handle.getClientRects().length) continue;
          const { value, min, max } = this.measure(handle);
          handle.setAttribute("aria-valuemin", min);
          handle.setAttribute("aria-valuemax", max);
          handle.setAttribute("aria-valuenow", value);
          handle.setAttribute("aria-valuetext", value + " pixels");

          if (handle.dataset.pane === "inspector") {
            const inspector = [...handle.parentElement.querySelectorAll(".wb-inspector")]
              .find(pane => pane.getClientRects().length);
            if (inspector && !inspector.id) {
              inspector.id = inspector.getAttribute("aria-labelledby") + "-pane";
            }
            handle.setAttribute("aria-controls", inspector?.id || "workbench-source-pane");
          }
        }
      },
      measure(handle) {
        const style = getComputedStyle(this.el);
        const pane = handle.dataset.pane;
        const min = parseInt(style.getPropertyValue("--wb-" + pane + "-min"), 10);
        const available = this.el.clientWidth -
          parseInt(style.getPropertyValue("--wb-workspace-min"), 10) -
          parseInt(style.getPropertyValue("--wb-scrollbar-room"), 10);
        const explorer = this.el.querySelector(".wb-explorer").offsetWidth;
        const bounds = handle.getBoundingClientRect();

        if (pane === "explorer") {
          const inspector = this.el.querySelector('[data-pane="inspector"]');
          const neighbor = inspector?.getClientRects().length
            ? this.measure(inspector).value
            : parseInt(style.getPropertyValue("--wb-inspector-min"), 10);
          return { value: explorer, min, max: Math.max(min, available - neighbor) };
        }
        if (pane === "inspector") {
          const right = handle.parentElement.getBoundingClientRect().right;
          const value = Math.round(right - bounds.left - bounds.width / 2);
          return { value, min, max: Math.max(min, available - explorer) };
        }
        const value = handle.parentElement.offsetHeight;
        const clearance = parseInt(style.getPropertyValue("--wb-source-clearance"), 10);
        return { value, min, max: Math.max(min, this.el.clientHeight - clearance) };
      },
      setSize(handle, next) {
        const { min, max } = this.measure(handle);
        this.sizes[handle.dataset.pane] = Math.min(max, Math.max(min, Math.round(next)));
        this.applySizes();
      },
      pointerPosition(handle, event) {
        if (handle.dataset.pane === "source") return event.clientY;
        return handle.dataset.pane === "inspector" ? -event.clientX : event.clientX;
      },
      startDrag(event) {
        const handle = this.handle(event);
        if (!handle || event.button !== 0 || this.drag) return;
        handle.focus({ preventScroll: true });
        handle.setPointerCapture(event.pointerId);
        this.drag = {
          handle,
          pointerId: event.pointerId,
          start: this.pointerPosition(handle, event),
          value: this.measure(handle).value,
        };
        handle.dataset.dragging = "";
        this.el.dataset.resizing = "";
        event.preventDefault();
      },
      moveDrag(event) {
        if (this.drag?.pointerId !== event.pointerId) return;
        const { handle, start, value } = this.drag;
        this.setSize(handle, value + this.pointerPosition(handle, event) - start);
      },
      endDrag(event) {
        if (!this.drag || (event && this.drag.pointerId !== event.pointerId)) return;
        delete this.drag.handle.dataset.dragging;
        delete this.el.dataset.resizing;
        this.drag = null;
        this.saveSizes();
      },
      resizeWithKey(event) {
        const handle = this.handle(event);
        if (!handle) return;
        const isSource = handle.dataset.pane === "source";
        const grow = isSource ? "ArrowDown" :
          handle.dataset.pane === "inspector" ? "ArrowLeft" : "ArrowRight";
        const shrink = isSource ? "ArrowUp" :
          handle.dataset.pane === "inspector" ? "ArrowRight" : "ArrowLeft";
        const { value, min, max } = this.measure(handle);
        const step = event.shiftKey ? 40 : 12;
        const sizes = { [grow]: value + step, [shrink]: value - step, Home: min, End: max };
        if (!Object.hasOwn(sizes, event.key)) return;
        event.preventDefault();
        this.setSize(handle, sizes[event.key]);
        this.saveSizes();
      },
    },
    JourneyLocation: {
      mounted() {
        this.location = this.el.dataset.journeyLocation;
      },
      updated() {
        const location = this.el.dataset.journeyLocation;
        if (location && location !== this.location) {
          this.el.scrollTop = 0;
          this.el.querySelector("h1")?.focus();
        }
        this.location = location;
      },
    },
    WorkbenchExplorer: {
      mounted() {
        this.revealSelection();
      },
      updated() {
        this.revealSelection();
      },
      revealSelection() {
        const current = this.el.querySelector('[aria-current="page"]');
        const href = current?.getAttribute("href");
        if (href === this.currentHref) return;
        this.currentHref = href;
        if (!current) return;

        const row = current.getBoundingClientRect();
        const list = this.el.getBoundingClientRect();
        if (row.top < list.top) this.el.scrollTop += row.top - list.top - 8;
        if (row.bottom > list.bottom) this.el.scrollTop += row.bottom - list.bottom + 8;
      },
    },
    SourcePreview: {
      mounted() { this.revealFocus(); },
      updated() { this.revealFocus(); },
      revealFocus() {
        const file = this.el.getAttribute("aria-label");
        if (file !== this.file) this.el.scrollLeft = 0;
        this.file = file;
        const line = this.el.querySelector(".wb-code-focus");
        if (!line) {
          this.el.scrollTop = 0;
          return;
        }
        const offset = line.getBoundingClientRect().top - this.el.getBoundingClientRect().top;
        this.el.scrollTop += offset - 42;
      },
    },
    BridgeComposer: {
      mounted() {
        this.handleEvent("bridge-message-sent", () => {
          this.el.elements.text.value = "";
          this.el.elements.text.focus();
        });
      },
    },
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
