// Operación Tifón on Windows (and any desktop): the same game as the APK, the
// www/ build, in an Electron window. The pages are served from an app://
// scheme (standard and secure, so ES modules, fetch of the models and
// localStorage behave as on the web); the window is fullscreen (F11 toggles
// it), without a menu, on the high-performance GPU, never throttled.
const { app, BrowserWindow, protocol, net, Menu, shell, ipcMain } = require("electron");
const path = require("node:path");
const { pathToFileURL } = require("node:url");

protocol.registerSchemesAsPrivileged([{ scheme: "app", privileges: { standard: true, secure: true, supportFetchAPI: true, stream: true, corsEnabled: true } }]);
app.commandLine.appendSwitch("ignore-gpu-blocklist");
app.commandLine.appendSwitch("enable-gpu-rasterization");
app.commandLine.appendSwitch("force_high_performance_gpu");
app.commandLine.appendSwitch("autoplay-policy", "no-user-gesture-required");
// the game keeps its pace when the window is covered for a moment (an alert,
// the taskbar), and the page's timers are never slowed behind its back
app.commandLine.appendSwitch("disable-renderer-backgrounding");
app.commandLine.appendSwitch("disable-background-timer-throttling");
app.commandLine.appendSwitch("disable-backgrounding-occluded-windows");
// shader programs kept on disk between runs (the second start compiles nothing)
app.commandLine.appendSwitch("enable-gpu-shader-disk-cache");
// the page's script heap: room for the models without early full collections
app.commandLine.appendSwitch("js-flags", "--max-old-space-size=2048");

const root = path.join(__dirname, "www");
const MIME = { ".html": "text/html", ".js": "text/javascript", ".css": "text/css", ".json": "application/json", ".glb": "model/gltf-binary", ".png": "image/png", ".jpg": "image/jpeg", ".webp": "image/webp", ".svg": "image/svg+xml", ".woff2": "font/woff2", ".txt": "text/plain", ".md": "text/markdown" };

function createWindow() {
  const win = new BrowserWindow({
    width: 1600,
    height: 900,
    fullscreen: true,
    backgroundColor: "#000000",
    title: "Operación Tifón",
    autoHideMenuBar: true,
    webPreferences: { preload: path.join(__dirname, "preload.cjs"), backgroundThrottling: false, contextIsolation: true, sandbox: true },
  });
  win.loadURL("app://game/index.html");
  win.webContents.on("before-input-event", (e, input) => {
    if (input.type !== "keyDown") return;
    if (input.key === "F11") {
      win.setFullScreen(!win.isFullScreen());
      e.preventDefault();
    }
  });
  // links (credits) open in the browser, not in the game's window
  win.webContents.setWindowOpenHandler(({ url }) => {
    if (/^https?:/.test(url)) shell.openExternal(url);
    return { action: "deny" };
  });
  // a check from the command line: TIFON_SHOT=out.png takes a picture after a
  // while, prints what the page logged, and quits
  if (process.env.TIFON_SHOT) {
    win.webContents.on("console-message", (e) => console.log("[page]", e.level, e.message));
    win.webContents.once("did-finish-load", () =>
      setTimeout(async () => {
        const info = await win.webContents.executeJavaScript("JSON.stringify({world: !!window.__world, desktop: !!window.tifonDesktop, q: window.__SKILLBAY__?.study?.().quality, btns: [...document.querySelectorAll('.hud-pause .menu button')].map(b => b.textContent)})").catch((err) => String(err));
        console.log("[check]", info);
        require("node:fs").writeFileSync(process.env.TIFON_SHOT, (await win.webContents.capturePage()).toPNG());
        app.quit();
      }, Number(process.env.TIFON_WAIT || 15000)),
    );
  }
  win.webContents.on("will-navigate", (e, url) => {
    if (!url.startsWith("app://")) (e.preventDefault(), /^https?:/.test(url) && shell.openExternal(url));
  });
}

app.whenReady().then(() => {
  protocol.handle("app", async (req) => {
    let p = decodeURIComponent(new URL(req.url).pathname);
    if (p === "/" || p === "") p = "/index.html";
    const file = path.normalize(path.join(root, p));
    if (!file.startsWith(root + path.sep)) return new Response("forbidden", { status: 403 });
    const res = await net.fetch(pathToFileURL(file).toString());
    if (!res.ok) return res;
    const type = MIME[path.extname(file).toLowerCase()];
    return type ? new Response(res.body, { status: 200, headers: { "content-type": type } }) : res;
  });
  ipcMain.on("tifon:quit", () => app.quit());
  ipcMain.on("tifon:fullscreen", (e) => {
    const w = BrowserWindow.fromWebContents(e.sender);
    if (w) w.setFullScreen(!w.isFullScreen());
  });
  Menu.setApplicationMenu(null);
  createWindow();
});
app.on("window-all-closed", () => app.quit());
