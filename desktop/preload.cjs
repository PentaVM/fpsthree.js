// What the game's page may ask of the desktop app: to quit, and to leave or
// enter fullscreen (the pause menu's buttons, main.js).
const { contextBridge, ipcRenderer } = require("electron");
contextBridge.exposeInMainWorld("tifonDesktop", {
  quit: () => ipcRenderer.send("tifon:quit"),
  toggleFullscreen: () => ipcRenderer.send("tifon:fullscreen"),
});
