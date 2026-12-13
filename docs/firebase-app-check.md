# Firebase App Check Production Attestation & Enforcement Guide

This document describes the Firebase App Check configuration for **RealizeAlpha** (`realizealpha`, project number `409452439863`), local simulator/developer workflows, and the enforcement rollout checklist for Firebase AI Logic (Vertex AI in Firebase).

---

## 1. Client Provider Configuration

In release builds (`!kIsWeb && !kDebugMode`), App Check is activated in both the app entrypoint and the background trading isolate:

- [main.dart](../src/robinhood_options_mobile/lib/main.dart)
- [agentic_trading_background_service.dart](../src/robinhood_options_mobile/lib/services/agentic_trading_background_service.dart)

```dart
if (!kIsWeb && !kDebugMode) {
  await FirebaseAppCheck.instance.activate(
    providerAndroid: const AndroidPlayIntegrityProvider(),
    providerApple: const AppleAppAttestWithDeviceCheckFallbackProvider(),
  );
}
```

- **Apple (iOS / macOS):** Uses `AppleAppAttestWithDeviceCheckFallbackProvider()` for hardware-backed App Attest on supported iOS 14+ devices with automatic fallback to DeviceCheck on unsupported hardware or simulators.
- **Android:** Uses `AndroidPlayIntegrityProvider()`.
- **Debug Builds (`kDebugMode`):** App Check activation is skipped in debug mode so local development and simulators do not fail token-exchange handlers against unenforced/monitoring endpoints.

---

## 2. Cloud & Console Configuration

### Apple (iOS — `com.cidevelop.robinhoodOptionsMobile`)
- **App Attest:** Registered in Firebase Console > App Check > Apps (`robinhood_options_mobile (ios)`) with Team ID `2247Y6M95E` (TTL: 1 hour).
- **DeviceCheck:** Registered in Firebase Console > App Check > Apps (`robinhood_options_mobile (ios)`) using the Apple Developer key `RealizeAlpha App Check DeviceCheck` (Key ID `42FY9TXDC8`, Team ID `2247Y6M95E`, TTL: 1 hour).
  - The private key (`AuthKey_42FY9TXDC8.p8`) is stored outside the repository for safekeeping.

### Android (`com.cidevelop.robinhood_options_mobile`)
- **Google Cloud API:** `playintegrity.googleapis.com` is enabled on Google Cloud project `realizealpha` (`409452439863`).
- **Google Play Console:** `RealizeAlpha` (`com.cidevelop.robinhood_options_mobile`) is linked to Google Cloud project `realizealpha` (`409452439863`) under **Test and release > App integrity > Play Integrity API**.
- **Firebase Console:** The Google Play App Signing SHA-256 certificate fingerprint (`cf:26:fd:e2:63:85:3c:a3:49:f4:70:c5:78:68:44:85:7f:87:82:0d:f0:c5:49:7a:cc:83:be:f9:40:25:53:56`) is registered in Project Settings, and **Play Integrity** is registered under App Check > Apps (`robinhood_options_mobile (android)`).

---

## 3. Developer & Simulator Debug Token Workflow

When testing against **Enforced** Firebase App Check endpoints in a debug build or simulator:

1. **Register a Debug Token in Firebase Console:**
   - Open Firebase Console > **App Check** > **Apps**.
   - Click the overflow menu (`⋮`) next to `robinhood_options_mobile (ios)` or `robinhood_options_mobile (android)` and choose **Manage debug tokens**.
   - Click **Add debug token**, generate or paste a UUID token, give it a descriptive label (e.g., `Aymeric MacBook Simulator`), and save.
2. **iOS / Xcode Scheme Launch Argument:**
   - Open `src/robinhood_options_mobile/ios/Runner.xcworkspace` in Xcode.
   - Select **Product > Scheme > Edit Scheme...** (`Runner`).
   - Under **Run > Arguments > Arguments Passed On Launch**, add:
     ```text
     -FIRDebugTestingToken <DEBUG_TOKEN>
     ```
   - Alternatively, for Flutter `kDebugMode` builds that explicitly activate `AppleDebugProvider` / `AndroidDebugProvider`, pass the token via `--dart-define` or `AppleDebugProvider(debugToken: ...)`.
3. **Verify Token Resolution:**
   - On a physical iOS or Android release/profile device build, verify `FirebaseAppCheck.instance.getToken()` returns a non-null attestation JWT without errors.

---

## 4. Enforcement Readiness & Rollout

- **Pre-Enforcement Gate:** Do **not** toggle **Firebase AI Logic** (Vertex AI in Firebase) to **Enforced** until the App Check **APIs** dashboard (`/appcheck/products`) shows **Verified Requests > 99%** over a representative window (so users on older app builds are not locked out).
- **Deadline:** Firebase AI Logic auto-enforces App Check starting **January 21, 2027**.
