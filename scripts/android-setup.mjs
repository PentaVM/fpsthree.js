#!/usr/bin/env node
// Creates (once) and refreshes the Android project from www/ with Capacitor,
// then makes it a fullscreen landscape game: sensor-landscape, immersive (no
// status or navigation bars), screen kept on, hardware acceleration, audio
// without a tap. Needs no Android SDK; building the APK does (see README).
import { execSync } from "node:child_process";
import { existsSync } from "node:fs";
import { readFile, writeFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { join } from "node:path";

const root = fileURLToPath(new URL("..", import.meta.url));
const run = (cmd) => execSync(cmd, { cwd: root, stdio: "inherit" });
if (!existsSync(join(root, "android"))) run("npx cap add android");
run("npx cap sync android");

// ---- manifest: landscape, and the activity keeps running through rotations and keyboards
const manifestPath = join(root, "android", "app", "src", "main", "AndroidManifest.xml");
let manifest = await readFile(manifestPath, "utf8");
if (!manifest.includes("sensorLandscape")) {
  manifest = manifest.replace("<activity", '<activity\n            android:screenOrientation="sensorLandscape"\n            android:hardwareAccelerated="true"');
  await writeFile(manifestPath, manifest);
}
// a game to the system: Android's game mode and game dashboard (performance
// profile, no interruptions) apply to it where the phone has them
if (!manifest.includes("android:isGame")) {
  manifest = manifest.replace("<application", '<application\n        android:isGame="true"\n        android:appCategory="game"');
  await writeFile(manifestPath, manifest);
}
// the vibration motor (haptics.js: navigator.vibrate)
if (!manifest.includes("android.permission.VIBRATE")) {
  manifest = manifest.replace("</manifest>", '    <uses-permission android:name="android.permission.VIBRATE" />\n</manifest>');
  await writeFile(manifestPath, manifest);
}

// ---- MainActivity: immersive fullscreen, screen on, media plays without a gesture
const javaPath = join(root, "android", "app", "src", "main", "java", "dev", "tifon", "shooter", "MainActivity.java");
const java = `package dev.tifon.shooter;

import android.os.Bundle;
import android.view.View;
import android.view.WindowManager;
import android.webkit.WebSettings;
import androidx.core.view.WindowCompat;
import androidx.core.view.WindowInsetsCompat;
import androidx.core.view.WindowInsetsControllerCompat;
import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
  @Override
  public void onCreate(Bundle savedInstanceState) {
    super.onCreate(savedInstanceState);
    getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
    WindowCompat.setDecorFitsSystemWindows(getWindow(), false);
    WebSettings s = getBridge().getWebView().getSettings();
    s.setMediaPlaybackRequiresUserGesture(false);
    // the page's renderer is kept at the foreground's priority while the game is
    // on screen (not trimmed or slowed as a background page would be)
    if (android.os.Build.VERSION.SDK_INT >= 26) getBridge().getWebView().setRendererPriorityPolicy(android.webkit.WebView.RENDERER_PRIORITY_IMPORTANT, true);
    getBridge().getWebView().setOverScrollMode(View.OVER_SCROLL_NEVER);
    hideBars();
  }

  @Override
  public void onWindowFocusChanged(boolean hasFocus) {
    super.onWindowFocusChanged(hasFocus);
    if (hasFocus) hideBars();
  }

  private void hideBars() {
    WindowInsetsControllerCompat c = WindowCompat.getInsetsController(getWindow(), getWindow().getDecorView());
    c.setSystemBarsBehavior(WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
    c.hide(WindowInsetsCompat.Type.systemBars());
  }
}
`;
await writeFile(javaPath, java);
console.log("android/ ready: open it in Android Studio, or: cd android && ./gradlew assembleDebug");
