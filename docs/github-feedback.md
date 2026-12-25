# Submit Issue / Request Feature — GitHub Integration

RealizeAlpha provides a privacy-first, in-app **Support & Feedback** workflow that lets users file Bug Reports and Feature Requests directly to `CIInc/robinhood-options-mobile` on GitHub without ever exposing credentials, tokens, emails, or account/balance data.

- **Tracking Issue:** [#388](https://github.com/CIInc/robinhood-options-mobile/issues/388)
- **Entry Point:** **Account / Profile** (`UserWidget`) → **Support & Feedback** → **Report a Bug** or **Request a Feature**

---

## Architecture Overview

```mermaid
flowchart LR
    U[UserWidget: Support & Feedback] --> W[GithubFeedbackWidget]
    W --> S[GitHubFeedbackService]
    S -->|HTTPS Callable| CF[submitGitHubIssue]
    CF -->|Secret Manager| SM[(GITHUB_TOKEN)]
    CF -->|Transaction| RL[(feedback_rate_limits)]
    CF -->|POST /issues| GH[GitHub REST API]
    CF -->|Audit Log| AU[(feedback_submissions)]
    S -.->|Fallback / Direct| URL[url_launcher: pre-filled GitHub URL]
```

### Components

| Layer | File | Responsibility |
| :--- | :--- | :--- |
| **Flutter Service** | `src/robinhood_options_mobile/lib/services/github_feedback_service.dart` | Typed `FeedbackType` (`bug`, `enhancement`), opt-in `FeedbackDiagnosticMetadata` collection & sanitization, `submitGitHubIssue` callable invocation, typed error mapping, and `url_launcher` fallback URL generation. |
| **Flutter UI** | `src/robinhood_options_mobile/lib/widgets/github_feedback_widget.dart` | Responsive (`320px+`) Material 3 form with category selector, validated title/description fields, explicit opt-in metadata toggle with inline privacy preview, consolidated `Semantics` labels, error banner with 1-tap GitHub fallback, and confirmation view. |
| **Entry Point** | `src/robinhood_options_mobile/lib/widgets/user_widget.dart` | **Support & Feedback** card under the current user's profile/settings view with **Report a Bug** and **Request a Feature** actions. |
| **Cloud Function** | `src/robinhood_options_mobile/functions/src/github-feedback.ts` | `submitGitHubIssue` (`onCall`) with `GITHUB_TOKEN` via `defineSecret`, auth check, strict input & metadata allowlist validation, best-effort token redaction, per-user Firestore sliding-window rate limiting (`5` issues / hour), GitHub REST API issue creation (`bug` / `enhancement` label), and audit logging. |
| **Firestore Rules** | `src/robinhood_options_mobile/firebase/firestore.rules` | Server-write-only rules for `feedback_rate_limits/{uid}` (no client read/write) and `feedback_submissions/{submissionId}` (admin read-only, no client write). |

---

## Privacy & Security Guarantees

1. **Zero Plaintext Secrets on Client:** `GITHUB_TOKEN` lives strictly in Google Cloud Secret Manager (`defineSecret("GITHUB_TOKEN")`). No GitHub tokens, OAuth tokens, or API keys are bundled in the app or written to `SharedPreferences` or Firestore.
2. **Explicit Opt-In Metadata:** Diagnostic metadata defaults to **OFF**. Only when the user enables **Include sanitized app & device metadata** are the following allowlisted fields attached:
   - `appVersion`, `buildNumber`, `platform`, `osVersion`, `deviceModel` (hardware model identifier, never personal device name), `themeMode`, `locale`.
3. **Never Included:** Brokerage credentials, OAuth tokens, user emails, account numbers, positions, orders, or portfolio balances.
4. **Server-Side Allowlist & Redaction:** `submitGitHubIssue` rejects any disallowed metadata keys with `invalid-argument` and redacts obvious token/key patterns (`ghp_*`, `github_pat_*`, `AIza*`, `sk-*`, `Bearer *`) as defense in depth.
5. **Per-User Rate Limiting:** Enforced atomically via a Firestore transaction in `feedback_rate_limits/{uid}` (`5` submissions per rolling 60-minute window). Secret availability is checked *before* consuming a rate-limit slot so users are not penalized when the backend secret is unconfigured.

---

## Graceful Fallback

If `GITHUB_TOKEN` is not configured (`failed-precondition`), the user is signed out (`unauthenticated`), rate-limited (`resource-exhausted`), offline, or prefers to file directly in a browser, the UI surfaces a clear error message with a **Open in GitHub** fallback button powered by `url_launcher` pointing to:

```text
https://github.com/CIInc/robinhood-options-mobile/issues/new?labels=<bug|enhancement>&title=...&body=...
```

---

## Deployment Setup

Configure the Secret Manager secret in Firebase before deploying Cloud Functions:

```bash
cd src/robinhood_options_mobile/functions
firebase functions:secrets:set GITHUB_TOKEN
firebase deploy --only functions:submitGitHubIssue,firestore:rules
```

The GitHub token should be a fine-grained Personal Access Token (or GitHub App token) scoped strictly to `CIInc/robinhood-options-mobile` with **Issues: Read and write** permission only.

---

## Screenshots

Captured on **iPhone 18 Pro** (iOS 27.2, Dark Mode) with zero PII:

| Bug Report Form (Metadata OFF by Default) | Feature Request (Opt-In Metadata Preview) |
| :---: | :---: |
| ![Bug Report form with metadata opt-in disabled and privacy guarantee](images/github-feedback/feedback-bug.png) | ![Feature Request form showing sanitized metadata preview](images/github-feedback/feedback-feature-metadata.png) |

- **Bug Report Form:** Default state with **Include sanitized app & device metadata** toggled **OFF**, explicit privacy guarantee banner, **`Submit Bug Report`**, and **`Open directly in GitHub`** fallback.
- **Feature Request + Metadata Preview:** Enabling the opt-in toggle reveals the exact allowlisted fields sent (`appVersion`, `buildNumber`, `platform`, `osVersion`, hardware `deviceModel` e.g. `iPhone19,2` — never personal device names, emails, tokens, or account data).

---

## Verification

- **Flutter gate:** `dart format` (0 changed), `dart analyze` (0 issues), `flutter test test/github_feedback_test.dart` (**9/9 passed**)
- **Cloud Functions gate:** `npm run lint` (0 errors), `npm run build` (`tsc` clean), `jest tests/github-feedback.test.ts` (**11/11 passed**)
- **Adversarial Critic:** **`approved: true`** (all 7 `AGENTS.md` invariants verified; 0 blocking issues)
