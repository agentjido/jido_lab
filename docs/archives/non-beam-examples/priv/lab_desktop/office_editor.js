const mode = new URL(location.href).searchParams.get("mode");
const form = document.getElementById(mode);
const status = document.querySelector("output");
form.hidden = false;

form.addEventListener("submit", async (event) => {
  event.preventDefault();
  const button = form.querySelector("button");
  button.disabled = true;
  try {
    const filename = await window.office.save(Object.fromEntries(new FormData(form)));
    status.textContent = `Saved ${filename}`;
  } catch (error) {
    status.textContent = error.message;
  } finally {
    button.disabled = false;
  }
});
