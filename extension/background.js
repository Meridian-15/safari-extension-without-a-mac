const api = typeof browser !== "undefined" ? browser : chrome;

api.runtime.onInstalled.addListener(() => {
  api.storage.local.set({ installedAt: new Date().toISOString() });
});
