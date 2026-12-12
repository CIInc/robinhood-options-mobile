import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:robinhood_options_mobile/services/secure_token_storage.dart';
import 'package:uuid/uuid.dart';

/// Represents a device trusted to bypass secondary 2FA prompts for a bounded period.
class TrustedDevice {
  final String id;
  final String deviceName;
  final String platform;
  final DateTime trustedAt;
  final DateTime lastSeenAt;
  final DateTime expiresAt;
  final bool isCurrentDevice;

  const TrustedDevice({
    required this.id,
    required this.deviceName,
    required this.platform,
    required this.trustedAt,
    required this.lastSeenAt,
    required this.expiresAt,
    this.isCurrentDevice = false,
  });

  bool get isExpired => DateTime.now().isAfter(expiresAt);

  factory TrustedDevice.fromMap(
    String id,
    Map<String, dynamic> data, {
    String? currentDeviceId,
  }) {
    DateTime parseDate(dynamic value, DateTime fallback) {
      if (value is Timestamp) return value.toDate();
      if (value is DateTime) return value;
      if (value is String) return DateTime.tryParse(value) ?? fallback;
      return fallback;
    }

    final now = DateTime.now();
    return TrustedDevice(
      id: id,
      deviceName: (data['deviceName'] as String?) ?? 'Unknown Device',
      platform: (data['platform'] as String?) ?? 'unknown',
      trustedAt: parseDate(data['trustedAt'], now),
      lastSeenAt: parseDate(data['lastSeenAt'], now),
      expiresAt: parseDate(data['expiresAt'], now),
      isCurrentDevice: currentDeviceId != null && id == currentDeviceId,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'deviceName': deviceName,
      'platform': platform,
      'trustedAt': Timestamp.fromDate(trustedAt),
      'lastSeenAt': Timestamp.fromDate(lastSeenAt),
      'expiresAt': Timestamp.fromDate(expiresAt),
    };
  }
}

/// Summary of a user's stored one-time 2FA recovery codes.
class RecoveryCodeStatus {
  final bool hasCodes;
  final int totalCount;
  final int remainingCount;
  final DateTime? generatedAt;

  const RecoveryCodeStatus({
    required this.hasCodes,
    required this.totalCount,
    required this.remainingCount,
    this.generatedAt,
  });

  static const empty = RecoveryCodeStatus(
    hasCodes: false,
    totalCount: 0,
    remainingCount: 0,
  );
}

/// Manages Two-Factor Authentication (TOTP, SMS backup, hashed recovery codes,
/// and trusted devices) for the signed-in Firebase user.
class TwoFactorAuthService {
  static const String _deviceIdStorageKey = 'two_factor_device_id';
  static const String _recoveryCodesDocId = 'recovery_codes';
  static const String _codeAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const Duration defaultTrustDuration = Duration(days: 30);

  final FirebaseFirestore _firestore;
  final FirebaseAuth? _auth;
  final SecureTokenStorage _secureStorage;
  final Random _random;
  final Uuid _uuid;
  final Future<({String deviceName, String platform})> Function()?
      _deviceMetadataProvider;

  TwoFactorAuthService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    SecureTokenStorage? secureStorage,
    Random? random,
    Uuid? uuid,
    Future<({String deviceName, String platform})> Function()?
        deviceMetadataProvider,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth,
        _secureStorage = secureStorage ?? PlatformSecureTokenStorage(),
        _random = random ?? Random.secure(),
        _uuid = uuid ?? const Uuid(),
        _deviceMetadataProvider = deviceMetadataProvider;

  FirebaseAuth get _firebaseAuth => _auth ?? FirebaseAuth.instance;

  DocumentReference<Map<String, dynamic>> _recoveryDocRef(String uid) =>
      _firestore
          .collection('user')
          .doc(uid)
          .collection('security')
          .doc(_recoveryCodesDocId);

  CollectionReference<Map<String, dynamic>> _trustedDevicesRef(String uid) =>
      _firestore.collection('user').doc(uid).collection('trusted_devices');

  // ---------------------------------------------------------------------------
  // Firebase Auth MFA Factors (TOTP & SMS)
  // ---------------------------------------------------------------------------

  Future<List<MultiFactorInfo>> getEnrolledFactors() async {
    final user = _firebaseAuth.currentUser;
    if (user == null) return const [];
    return user.multiFactor.getEnrolledFactors();
  }

  Future<TotpSecret> startTotpEnrollment() async {
    final user = _firebaseAuth.currentUser;
    if (user == null) {
      throw StateError('Must be signed in to enroll TOTP.');
    }
    final session = await user.multiFactor.getSession();
    return TotpMultiFactorGenerator.generateSecret(session);
  }

  Future<void> finishTotpEnrollment(
    TotpSecret secret,
    String verificationCode, {
    String displayName = 'Authenticator App',
  }) async {
    final user = _firebaseAuth.currentUser;
    if (user == null) {
      throw StateError('Must be signed in to complete TOTP enrollment.');
    }
    final assertion = await TotpMultiFactorGenerator.getAssertionForEnrollment(
      secret,
      verificationCode.trim(),
    );
    await user.multiFactor.enroll(assertion, displayName: displayName);
  }

  Future<MultiFactorSession> getMultiFactorSession() async {
    final user = _firebaseAuth.currentUser;
    if (user == null) {
      throw StateError('Must be signed in to start MFA enrollment.');
    }
    return user.multiFactor.getSession();
  }

  Future<void> finishPhoneEnrollment(
    String verificationId,
    String smsCode, {
    String displayName = 'SMS Backup',
  }) async {
    final user = _firebaseAuth.currentUser;
    if (user == null) {
      throw StateError('Must be signed in to complete SMS MFA enrollment.');
    }
    final credential = PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: smsCode.trim(),
    );
    final assertion = PhoneMultiFactorGenerator.getAssertion(credential);
    await user.multiFactor.enroll(assertion, displayName: displayName);
  }

  Future<void> unenrollFactor(MultiFactorInfo factor) async {
    final user = _firebaseAuth.currentUser;
    if (user == null) {
      throw StateError('Must be signed in to remove an MFA factor.');
    }
    await user.multiFactor.unenroll(multiFactorInfo: factor);
  }

  // ---------------------------------------------------------------------------
  // One-Time Recovery Codes (Salted SHA-256)
  // ---------------------------------------------------------------------------

  /// Generates [count] cryptographically random recovery codes formatted as
  /// `XXXX-XXXX` using an unambiguous uppercase alphanumeric alphabet.
  List<String> generateRecoveryCodes({int count = 8}) {
    final codes = <String>{};
    while (codes.length < count) {
      final buffer = StringBuffer();
      for (int i = 0; i < 8; i++) {
        if (i == 4) buffer.write('-');
        buffer.write(_codeAlphabet[_random.nextInt(_codeAlphabet.length)]);
      }
      codes.add(buffer.toString());
    }
    return codes.toList(growable: false);
  }

  /// Normalizes a recovery code (strips hyphens/whitespace, uppercases) and
  /// computes its salted SHA-256 hex digest.
  static String hashRecoveryCode(String code, String salt) {
    final normalized =
        code.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final bytes = utf8.encode('$salt:$normalized');
    return sha256.convert(bytes).toString();
  }

  /// Persists salted SHA-256 hashes of [codes] to Firestore. Plaintext codes
  /// are never written to storage.
  Future<void> saveRecoveryCodes(String uid, List<String> codes) async {
    final saltBytes = List<int>.generate(16, (_) => _random.nextInt(256));
    final salt = base64UrlEncode(saltBytes);
    final now = DateTime.now();
    final hashedEntries = codes
        .map((code) => {
              'hash': hashRecoveryCode(code, salt),
              'usedAt': null,
            })
        .toList();

    await _recoveryDocRef(uid).set({
      'salt': salt,
      'codes': hashedEntries,
      'totalCount': codes.length,
      'remainingCount': codes.length,
      'generatedAt': Timestamp.fromDate(now),
    });
  }

  /// Atomically verifies [inputCode] against unused hashed recovery codes and
  /// marks the matching code as consumed. Returns `true` if valid and unused.
  Future<bool> verifyAndConsumeRecoveryCode(
    String uid,
    String inputCode,
  ) async {
    final normalized =
        inputCode.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (normalized.isEmpty) return false;

    final docRef = _recoveryDocRef(uid);
    return _firestore.runTransaction<bool>((tx) async {
      final snap = await tx.get(docRef);
      if (!snap.exists) return false;
      final data = snap.data();
      if (data == null) return false;

      final salt = data['salt'] as String?;
      final rawCodes = data['codes'] as List<dynamic>?;
      if (salt == null || rawCodes == null) return false;

      final candidateHash = hashRecoveryCode(normalized, salt);
      int matchIndex = -1;
      for (int i = 0; i < rawCodes.length; i++) {
        final entry = rawCodes[i];
        if (entry is Map &&
            entry['usedAt'] == null &&
            entry['hash'] == candidateHash) {
          matchIndex = i;
          break;
        }
      }
      if (matchIndex == -1) return false;

      final updatedCodes =
          rawCodes.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      updatedCodes[matchIndex]['usedAt'] = Timestamp.fromDate(DateTime.now());
      final remaining = updatedCodes.where((e) => e['usedAt'] == null).length;

      tx.update(docRef, {
        'codes': updatedCodes,
        'remainingCount': remaining,
      });
      return true;
    });
  }

  Future<RecoveryCodeStatus> getRecoveryCodeStatus(String uid) async {
    final snap = await _recoveryDocRef(uid).get();
    if (!snap.exists || snap.data() == null) {
      return RecoveryCodeStatus.empty;
    }
    final data = snap.data()!;
    final rawCodes = (data['codes'] as List<dynamic>?) ?? const [];
    final total = (data['totalCount'] as int?) ?? rawCodes.length;
    final remaining = (data['remainingCount'] as int?) ??
        rawCodes.where((e) => e is Map && e['usedAt'] == null).length;
    final generatedRaw = data['generatedAt'];
    DateTime? generatedAt;
    if (generatedRaw is Timestamp) {
      generatedAt = generatedRaw.toDate();
    } else if (generatedRaw is DateTime) {
      generatedAt = generatedRaw;
    }
    return RecoveryCodeStatus(
      hasCodes: rawCodes.isNotEmpty,
      totalCount: total,
      remainingCount: remaining,
      generatedAt: generatedAt,
    );
  }

  // ---------------------------------------------------------------------------
  // Trusted Devices
  // ---------------------------------------------------------------------------

  /// Returns a stable per-install device identifier stored in
  /// [SecureTokenStorage].
  Future<String> getOrCreateDeviceId() async {
    final existing = await _secureStorage.read(key: _deviceIdStorageKey);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final generated = _uuid.v4();
    await _secureStorage.write(key: _deviceIdStorageKey, value: generated);
    return generated;
  }

  /// Resolves a human-readable device name and platform string for the current
  /// device.
  Future<({String deviceName, String platform})>
      getCurrentDeviceMetadata() async {
    final provider = _deviceMetadataProvider;
    if (provider != null) {
      return provider();
    }
    final platformName = kIsWeb ? 'web' : defaultTargetPlatform.name;
    try {
      final plugin = DeviceInfoPlugin();
      if (kIsWeb) {
        final info = await plugin.webBrowserInfo;
        return (
          deviceName: info.browserName.name,
          platform: 'web',
        );
      }
      switch (defaultTargetPlatform) {
        case TargetPlatform.iOS:
          final info = await plugin.iosInfo;
          return (
            deviceName: info.name.isNotEmpty ? info.name : info.utsname.machine,
            platform: 'iOS',
          );
        case TargetPlatform.android:
          final info = await plugin.androidInfo;
          final label = '${info.manufacturer} ${info.model}'.trim();
          return (
            deviceName: label.isNotEmpty ? label : 'Android Device',
            platform: 'Android',
          );
        case TargetPlatform.macOS:
          final info = await plugin.macOsInfo;
          return (
            deviceName:
                info.computerName.isNotEmpty ? info.computerName : 'Mac',
            platform: 'macOS',
          );
        default:
          return (deviceName: 'RealizeAlpha Device', platform: platformName);
      }
    } catch (_) {
      return (deviceName: 'RealizeAlpha Device', platform: platformName);
    }
  }

  Future<TrustedDevice> trustCurrentDevice(
    String uid, {
    String? deviceName,
    String? platform,
    Duration ttl = defaultTrustDuration,
  }) async {
    final deviceId = await getOrCreateDeviceId();
    final meta = (deviceName == null || platform == null)
        ? await getCurrentDeviceMetadata()
        : (deviceName: deviceName, platform: platform);
    final now = DateTime.now();
    final device = TrustedDevice(
      id: deviceId,
      deviceName: deviceName ?? meta.deviceName,
      platform: platform ?? meta.platform,
      trustedAt: now,
      lastSeenAt: now,
      expiresAt: now.add(ttl),
      isCurrentDevice: true,
    );
    await _trustedDevicesRef(uid).doc(deviceId).set(device.toMap());
    return device;
  }

  Future<bool> isCurrentDeviceTrusted(String uid) async {
    final deviceId = await getOrCreateDeviceId();
    final docRef = _trustedDevicesRef(uid).doc(deviceId);
    final snap = await docRef.get();
    if (!snap.exists || snap.data() == null) return false;

    final device = TrustedDevice.fromMap(
      snap.id,
      snap.data()!,
      currentDeviceId: deviceId,
    );
    if (device.isExpired) {
      await docRef.delete();
      return false;
    }
    await docRef.update({'lastSeenAt': Timestamp.fromDate(DateTime.now())});
    return true;
  }

  Future<List<TrustedDevice>> listTrustedDevices(String uid) async {
    final deviceId = await getOrCreateDeviceId();
    final snap = await _trustedDevicesRef(uid).get();
    final devices = snap.docs
        .map((d) => TrustedDevice.fromMap(
              d.id,
              d.data(),
              currentDeviceId: deviceId,
            ))
        .where((d) => !d.isExpired)
        .toList();
    devices.sort((a, b) => b.lastSeenAt.compareTo(a.lastSeenAt));
    return devices;
  }

  Future<void> revokeTrustedDevice(String uid, String deviceId) async {
    await _trustedDevicesRef(uid).doc(deviceId).delete();
  }

  Future<void> revokeAllTrustedDevices(String uid) async {
    final snap = await _trustedDevicesRef(uid).get();
    if (snap.docs.isEmpty) return;
    final batch = _firestore.batch();
    for (final doc in snap.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();
  }
}
