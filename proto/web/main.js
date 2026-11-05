const marker = document.getElementById("marker");
const toggle = document.getElementById("toggle");

toggle.addEventListener("click", () => {
  marker.hidden = !marker.hidden;
  toggle.setAttribute("aria-pressed", String(!marker.hidden));
  toggle.textContent = marker.hidden ? "Show me" : "Hide me";
});
