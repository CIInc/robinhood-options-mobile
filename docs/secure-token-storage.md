# Secure OAuth Token Storage

Brokerage OAuth credentials and MCP access/refresh tokens are stored with
`flutter_secure_storage`, rather than as plaintext in `SharedPreferences` or
Firestore. Brokerage credentials use a random per-account key; the local
preferences cache stores account metadata and that opaque key, never the token
JSON. User documents serialize brokerage metadata without credentials or local
secure-storage keys.

## Migration

On startup, legacy brokerage credentials in the local preferences cache are
written to secure storage before the cache is rewritten without plaintext
credentials. Existing brokerage tokens in a Firestore user document are first
copied to the local secure store and then the document is rewritten without
credentials. MCP tokens are migrated from preferences when the MCP token flow
first reads or authorizes them. If secure storage cannot accept a legacy token,
the migration fails before removing the old local value.

Token refreshes are persisted back to secure storage. Unlinking a brokerage
account deletes its secure-storage entry before removing the account from the
local store. Signing out clears brokerage accounts and tokens before Firebase
sign-out proceeds, including MCP tokens and their connection metadata; a secure
deletion failure cancels sign-out and is surfaced to the user. Disconnecting
MCP uses the same token cleanup.

## iOS background brokerage access

Brokerage OAuth credentials use Keychain `AfterFirstUnlock` accessibility so
Workmanager tasks can read them while the device is locked after it has been
unlocked once following reboot. They remain unavailable before that first
unlock. This policy is scoped to brokerage storage; MCP tokens continue using
the generic secure-storage default (`WhenUnlocked`).

When a foreground brokerage-store load can read an existing credential, the
store persists it through the brokerage configuration. The plugin searches
previous accessibility levels and replaces entries using the selected policy.
This changes credential availability, not background scheduling guarantees.

## Platform and backup behavior

The plugin uses Apple Keychain on iOS and Android's encrypted secure-storage
implementation backed by Android Keystore. Android app backup is disabled
because restored encrypted values may not have the original device's Keystore
keys. Firestore-backed data can be downloaded again after sign-in, but local
preferences are not restored from Android backup and brokerage accounts may
need to be linked again on a replacement device.

## Hardware-backed verification & enforcement

`HardwareSecurityVerifier` (`lib/services/secure_token_storage.dart`) queries the
native `com.realizealpha.secure_storage` MethodChannel (`inspectHardwareSecurity`)
to inspect the device's hardware key-backing tier:

- **iOS (`AppDelegate.swift`):** Uses `CryptoKit.SecureEnclave.isAvailable` to
  distinguish hardware `secure_enclave` devices from `keychain_software`
  environments (such as simulators).
- **Android (`MainActivity.kt`):** Probes a non-exportable 256-bit AES key in
  `AndroidKeyStore` (`KeyInfo`) to report `strongbox` (`SECURITY_LEVEL_STRONGBOX`),
  `tee` (`SECURITY_LEVEL_TRUSTED_ENVIRONMENT` / `isInsideSecureHardware`), or
  `software`.
- **Integrity & Strict Enforcement:** `verifyStorageIntegrity` performs a
  non-destructive round-trip write/read/delete canary check, and
  `HardwareBackedTokenStorage(requireHardwareBacked: true)` rejects writes with
  `HardwareSecurityUnavailableException` on software-only devices.
- **UI Diagnostics:** Users can inspect their device's backend, security tier,
  and round-trip canary status under **User → Security → Hardware-Backed Key
  Storage**.

![User Security Settings](images/security/security-settings.png)
![Two-Factor Authentication](images/security/two-factor-auth.png)

The plugin's web implementation is experimental and requires a secure HTTPS
context; the native Keychain/Keystore guarantees described above apply to iOS
and Android.
