import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Hardware security tier reported by the host platform's key storage backend.
enum HardwareSecurityLevel {
  strongBox,
  tee,
  secureEnclave,
  software,
  unsupported,
  unknown,
}

/// Snapshot of hardware-backed key availability and storage integrity.
class HardwareSecurityStatus {
  final String platform;
  final String storageBackend;
  final bool hardwareBacked;
  final bool strongBoxBacked;
  final HardwareSecurityLevel securityLevel;
  final bool integrityVerified;
  final DateTime checkedAt;

  const HardwareSecurityStatus({
    required this.platform,
    required this.storageBackend,
    required this.hardwareBacked,
    required this.strongBoxBacked,
    required this.securityLevel,
    required this.integrityVerified,
    required this.checkedAt,
  });

  String get summaryLabel {
    if (strongBoxBacked) return 'StrongBox Hardware Keystore';
    switch (securityLevel) {
      case HardwareSecurityLevel.secureEnclave:
        return 'Secure Enclave ($storageBackend)';
      case HardwareSecurityLevel.strongBox:
        return 'StrongBox ($storageBackend)';
      case HardwareSecurityLevel.tee:
        return 'Trusted Execution Environment ($storageBackend)';
      case HardwareSecurityLevel.software:
        return 'Software-Backed ($storageBackend)';
      case HardwareSecurityLevel.unsupported:
        return 'Platform Check Unavailable ($storageBackend)';
      case HardwareSecurityLevel.unknown:
        return 'Unverified ($storageBackend)';
    }
  }

  factory HardwareSecurityStatus.fromMap(
    Map<String, dynamic> map, {
    bool integrityVerified = false,
    DateTime? checkedAt,
  }) {
    final rawLevel = (map['securityLevel'] as String?) ?? 'unknown';
    final HardwareSecurityLevel level;
    switch (rawLevel) {
      case 'strongbox':
        level = HardwareSecurityLevel.strongBox;
      case 'tee':
        level = HardwareSecurityLevel.tee;
      case 'secure_enclave':
        level = HardwareSecurityLevel.secureEnclave;
      case 'software':
      case 'keychain_software':
        level = HardwareSecurityLevel.software;
      case 'unsupported':
        level = HardwareSecurityLevel.unsupported;
      default:
        level = HardwareSecurityLevel.unknown;
    }

    return HardwareSecurityStatus(
      platform: (map['platform'] as String?) ?? 'unknown',
      storageBackend: (map['storageBackend'] as String?) ?? 'Secure Storage',
      hardwareBacked: map['hardwareBacked'] == true,
      strongBoxBacked: map['strongBoxBacked'] == true,
      securityLevel: level,
      integrityVerified: integrityVerified,
      checkedAt: checkedAt ?? DateTime.now(),
    );
  }
}

/// Thrown when strict hardware-backed key enforcement is enabled and the host
/// device cannot guarantee hardware-backed key storage.
class HardwareSecurityUnavailableException implements Exception {
  final HardwareSecurityStatus status;
  final String message;

  const HardwareSecurityUnavailableException(
    this.status, [
    this.message =
        'Hardware-backed key storage is required but unavailable on this device.',
  ]);

  @override
  String toString() => 'HardwareSecurityUnavailableException: $message';
}

/// Verifies hardware-backed key storage guarantees via native platform
/// channels (`com.realizealpha.secure_storage`) and canary round-trip checks.
class HardwareSecurityVerifier {
  static const MethodChannel _channel =
      MethodChannel('com.realizealpha.secure_storage');
  static const String _canaryKey = '_realizealpha_hw_integrity_canary';

  final Future<Map<String, dynamic>?> Function()? _nativeProbe;

  const HardwareSecurityVerifier({
    Future<Map<String, dynamic>?> Function()? nativeProbe,
  }) : _nativeProbe = nativeProbe;

  Future<HardwareSecurityStatus> inspect({
    SecureTokenStorage? storage,
  }) async {
    Map<String, dynamic>? raw;
    try {
      final probe = _nativeProbe;
      if (probe != null) {
        raw = await probe();
      } else if (!kIsWeb) {
        final result = await _channel
            .invokeMapMethod<String, dynamic>('inspectHardwareSecurity');
        raw = result;
      }
    } on MissingPluginException {
      raw = null;
    } on PlatformException {
      raw = null;
    }

    final integrityVerified =
        storage != null ? await verifyStorageIntegrity(storage) : false;

    if (raw == null) {
      final fallbackPlatform =
          kIsWeb ? 'web' : defaultTargetPlatform.name.toLowerCase();
      final fallbackBackend = kIsWeb
          ? 'Web Crypto / Browser Storage'
          : (defaultTargetPlatform == TargetPlatform.iOS ||
                  defaultTargetPlatform == TargetPlatform.macOS)
              ? 'Apple Keychain'
              : 'Android Keystore';
      return HardwareSecurityStatus(
        platform: fallbackPlatform,
        storageBackend: fallbackBackend,
        hardwareBacked: false,
        strongBoxBacked: false,
        securityLevel: HardwareSecurityLevel.unsupported,
        integrityVerified: integrityVerified,
        checkedAt: DateTime.now(),
      );
    }

    return HardwareSecurityStatus.fromMap(
      raw,
      integrityVerified: integrityVerified,
    );
  }

  /// Performs a non-destructive write/read/delete canary check to verify that
  /// [storage] can encrypt, persist, and decrypt secrets cleanly.
  Future<bool> verifyStorageIntegrity(SecureTokenStorage storage) async {
    const canaryValue = 'realizealpha_canary_v1';
    try {
      await storage.write(key: _canaryKey, value: canaryValue);
      final readBack = await storage.read(key: _canaryKey);
      await storage.delete(key: _canaryKey);
      return readBack == canaryValue;
    } catch (_) {
      return false;
    }
  }
}

/// Wraps a [SecureTokenStorage] with optional strict hardware-backed key
/// enforcement before writing sensitive credentials.
class HardwareBackedTokenStorage implements SecureTokenStorage {
  final SecureTokenStorage _delegate;
  final HardwareSecurityVerifier _verifier;
  final bool requireHardwareBacked;

  HardwareBackedTokenStorage({
    SecureTokenStorage? delegate,
    HardwareSecurityVerifier? verifier,
    this.requireHardwareBacked = false,
  })  : _delegate = delegate ?? PlatformSecureTokenStorage(),
        _verifier = verifier ?? const HardwareSecurityVerifier();

  @override
  Future<String?> read({required String key}) => _delegate.read(key: key);

  @override
  Future<void> write({required String key, required String value}) async {
    if (requireHardwareBacked) {
      final status = await _verifier.inspect();
      if (!status.hardwareBacked) {
        throw HardwareSecurityUnavailableException(status);
      }
    }
    await _delegate.write(key: key, value: value);
  }

  @override
  Future<void> delete({required String key}) => _delegate.delete(key: key);
}

abstract interface class SecureTokenStorage {
  Future<String?> read({required String key});

  Future<void> write({required String key, required String value});

  Future<void> delete({required String key});
}

class PlatformSecureTokenStorage implements SecureTokenStorage {
  PlatformSecureTokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const brokerageIOSOptions = IOSOptions(
    accessibility: KeychainAccessibility.first_unlock,
  );

  PlatformSecureTokenStorage.forBackgroundBrokerage({
    FlutterSecureStorage? storage,
  }) : _storage = storage ??
            const FlutterSecureStorage(iOptions: brokerageIOSOptions);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read({required String key}) => _storage.read(key: key);

  @override
  Future<void> write({required String key, required String value}) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete({required String key}) => _storage.delete(key: key);
}

Future<String?> migratePreferenceToSecureStorage({
  required SharedPreferences preferences,
  required SecureTokenStorage secureStorage,
  required String preferenceKey,
  required String secureKey,
}) async {
  final legacyValue = preferences.getString(preferenceKey);
  final secureValue = await secureStorage.read(key: secureKey);

  if (legacyValue != null) {
    if (secureValue == null && legacyValue.isNotEmpty) {
      await secureStorage.write(key: secureKey, value: legacyValue);
    }
    if (!await preferences.remove(preferenceKey)) {
      throw StateError('Could not remove a migrated token from preferences.');
    }
  }

  final value = secureValue ?? legacyValue;
  return value == null || value.isEmpty ? null : value;
}

Future<void> deleteMcpTokens({
  required SecureTokenStorage secureStorage,
}) async {
  final preferences = await SharedPreferences.getInstance();
  await secureStorage.delete(key: 'mcp.access_token');
  await secureStorage.delete(key: 'mcp.refresh_token');
  await preferences.remove('mcp_access_token');
  await preferences.remove('mcp_refresh_token');
  await preferences.remove('mcp_token_expiry_ms');
  await preferences.remove('mcp_client_id');
  await preferences.remove('mcp_redirect_uri');
  await preferences.remove('mcp_registration_endpoint');
  await preferences.remove('mcp_authorization_endpoint');
  await preferences.remove('mcp_token_endpoint');
}
