const { contextBridge, ipcRenderer } = require("electron");

contextBridge.exposeInMainWorld("office", {
  save: (fields) => ipcRenderer.invoke("save-office-file", fields)
});
