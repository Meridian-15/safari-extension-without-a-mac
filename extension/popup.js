const api = typeof browser !== "undefined" ? browser : chrome;
const statusEl = document.getElementById("status");

function showStatus(data) {
  if (data && data.installedAt) {
    statusEl.textContent = "Ready (installed " + data.installedAt.slice(0, 10) + ")";
  } else {
    statusEl.textContent = "Ready in Safari Web Extension";
  }
}

try {
  const result = api.storage.local.get("installedAt", showStatus);
  if (result && typeof result.then === "function") {
    result.then(showStatus);
  }
} catch (_err) {
  statusEl.textContent = "Ready";
}
