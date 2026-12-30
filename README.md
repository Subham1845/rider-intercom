# Rider Intercom (Android & iOS)

Two-rider internet-based helmet intercom built with **Flutter + LiveKit**. Each rider pairs a normal Bluetooth helmet headset to their own smartphone, opens Rider Intercom, and connects via a 4-digit Ride Code over 4G/5G/Wi-Fi.

## What's Inside

- `app/` — Complete Flutter app (`livekit_client`, background keep-alive foreground service, Bluetooth helmet routing, glove-friendly dark UI, in-app Server Settings & Health Check, Highway Wind Filter toggle).
- `server/` — Minimal Node.js LiveKit token server with `/health`, rate limiting, CORS, optional `APP_SECRET` auth, `Dockerfile`, and `render.yaml`.
- `scripts/` — Fresh platform generator (`bootstrap_platforms.sh`), idempotent `AndroidManifest.xml` / `Info.plist` patcher (`configure_platforms.py`), and local Android build scripts.
- `.github/workflows/build.yml` — Automated cloud builder that compiles downloadable **`rider-intercom-android.apk`** and **`rider-intercom-unsigned.ipa`** artifacts with zero local SDKs required.

---

## Step 1: Deploy the Free HTTPS Token Server (~5 min)

1. Create a free project at **LiveKit Cloud** (Build plan — no credit card required) and copy:
   - `LIVEKIT_URL` (`wss://...`)
   - `LIVEKIT_API_KEY`
   - `LIVEKIT_API_SECRET`
2. Push this project folder to a new **GitHub repository**.
3. On **Render** (free tier) or any Docker/Node host, create a Blueprint / Web Service pointing to that repo (`server/render.yaml` is pre-configured):
   - Set environment variables: `LIVEKIT_URL`, `LIVEKIT_API_KEY`, `LIVEKIT_API_SECRET`, and optionally `APP_SECRET` (a random password so only your phones can mint room tokens).
4. Copy your deployed HTTPS URL (for example `https://rider-intercom-token-server.onrender.com`).

> Note: Free Render web services spin down after idle time, so the first request after a break can take 30–50 seconds. Tap **Settings -> Test Server Connection** in the app before riding to wake it up.

---

## Step 2: Generate Installable `.apk` and `.ipa` via GitHub Actions

No Android Studio or Mac needed:

1. In your GitHub repo, open the **Actions** tab.
2. Push to `main` (or click **Build Installable Apps -> Run workflow**).
   - Optionally paste your HTTPS Token Server URL into `token_server_url` so it is baked in by default (you can always change it later inside the app's **Settings** gear icon).
   - If you set `APP_SECRET` on your server, add the same value as a GitHub repo secret named `INTERCOM_APP_KEY` (or type it inside the app's **Settings**).
3. Wait for the workflow to finish (~5–10 minutes), then download from **Artifacts**:
   - **`rider-intercom-android-apk`** -> unzip to get `rider-intercom-android.apk`
   - **`rider-intercom-ios-unsigned-ipa`** -> unzip to get `rider-intercom-unsigned.ipa`

---

## Step 3: Install on Both Phones

### Android (`.apk`)
1. Copy `rider-intercom-android.apk` to the phone and tap it.
2. Allow **"Install unknown apps"** when prompted.
3. Open **Rider Intercom** -> tap the gear icon -> enter your HTTPS Token Server URL (if not baked in) -> tap **Test Server Connection** -> **Save Settings**.
4. Tap **Background Battery Protection** in Settings to exempt the app from aggressive OEM sleep killers.

### iOS (`.ipa`)
Apple requires code signing before an iPhone will run an `.ipa`. You have two options:
- **Free sideloading (personal use, 7-day re-sign with free Apple ID):** Load `rider-intercom-unsigned.ipa` onto the iPhone using **SideStore**, **AltStore**, or **Sideloadly**.
- **Permanent / TestFlight distribution:** Open the generated `app/ios/Runner.xcworkspace` on a Mac with Xcode (or use Codemagic CI) and sign with an Apple Developer account.

*(For physical helmet button mute/hang-up on iOS, adding CallKit such as `flutter_callkit_incoming` is the recommended v1.1 upgrade.)*

---

## Optional: Build Android APK Locally

If you have Flutter (`3.44+` / `3.50.x`), Java 17+, Android SDK, and Python 3 installed locally:

- **macOS / Linux:**
  ```bash
  TOKEN_SERVER_URL=https://your-server.onrender.com ./scripts/build_android_local.sh
  ```
- **Windows:**
  ```bat
  set TOKEN_SERVER_URL=https://your-server.onrender.com
  scripts\build_android_local.bat
  ```

Output: `app/build/app/outputs/flutter-apk/app-release.apk`.

---

## Pre-Ride Test Checklist

1. Pair both Bluetooth helmet headsets to each phone and test audio routing in the **Bluetooth Helmet** chip on the active ride screen.
2. Lock both phone screens for 3 minutes and confirm voice stays live (keep Google Maps / Apple Maps open alongside it).
3. Toggle Airplane Mode on one phone for 5 seconds and verify automatic **RECONNECTING... -> CONNECTED** recovery.
4. Test **Highway Wind Filter ON** vs **OFF** at cruising speed.
