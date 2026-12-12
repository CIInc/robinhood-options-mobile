import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/services/secure_token_storage.dart';
import 'package:robinhood_options_mobile/services/two_factor_auth_service.dart';
import 'package:robinhood_options_mobile/widgets/two_factor_auth_widget.dart';

class _InMemorySecureTokenStorage implements SecureTokenStorage {
  final Map<String, String> _store = {};

  @override
  Future<void> delete({required String key}) async {
    _store.remove(key);
  }

  @override
  Future<String?> read({required String key}) async => _store[key];

  @override
  Future<void> write({required String key, required String? value}) async {
    if (value == null) {
      _store.remove(key);
    } else {
      _store[key] = value;
    }
  }
}

void main() {
  group('TwoFactorAuthService Tests', () {
    late FakeFirebaseFirestore fakeFirestore;
    late _InMemorySecureTokenStorage secureStorage;
    late TwoFactorAuthService service;
    const uid = 'user-2fa-1';

    setUp(() {
      fakeFirestore = FakeFirebaseFirestore();
      secureStorage = _InMemorySecureTokenStorage();
      service = TwoFactorAuthService(
        firestore: fakeFirestore,
        secureStorage: secureStorage,
      );
    });

    test('generateRecoveryCodes produces unique XXXX-XXXX codes', () {
      final codes = service.generateRecoveryCodes(count: 8);
      expect(codes.length, 8);
      expect(codes.toSet().length, 8);
      final pattern = RegExp(r'^[A-Z2-9]{4}-[A-Z2-9]{4}$');
      for (final code in codes) {
        expect(pattern.hasMatch(code), isTrue, reason: 'Unexpected code $code');
      }
    });

    test(
        'saveRecoveryCodes stores salted SHA-256 hashes (never plaintext) and verifyAndConsumeRecoveryCode enforces one-time use',
        () async {
      final codes = service.generateRecoveryCodes(count: 8);
      await service.saveRecoveryCodes(uid, codes);

      final doc = await fakeFirestore
          .collection('user')
          .doc(uid)
          .collection('security')
          .doc('recovery_codes')
          .get();
      expect(doc.exists, isTrue);
      final rawJson = doc.data().toString();
      for (final code in codes) {
        expect(rawJson.contains(code), isFalse);
        expect(rawJson.contains(code.replaceAll('-', '')), isFalse);
      }

      final initialStatus = await service.getRecoveryCodeStatus(uid);
      expect(initialStatus.hasCodes, isTrue);
      expect(initialStatus.totalCount, 8);
      expect(initialStatus.remainingCount, 8);

      // Verify with lowercase and no hyphen
      final normalizedInput = codes.first.replaceAll('-', '').toLowerCase();
      final firstAttempt =
          await service.verifyAndConsumeRecoveryCode(uid, normalizedInput);
      expect(firstAttempt, isTrue);

      // Replay must fail
      final replayAttempt =
          await service.verifyAndConsumeRecoveryCode(uid, codes.first);
      expect(replayAttempt, isFalse);

      // Invalid code must fail
      final invalidAttempt =
          await service.verifyAndConsumeRecoveryCode(uid, 'INVALID-CODE');
      expect(invalidAttempt, isFalse);

      final updatedStatus = await service.getRecoveryCodeStatus(uid);
      expect(updatedStatus.remainingCount, 7);
    });

    test('trusted device registration, expiry check, and revocation', () async {
      expect(await service.isCurrentDeviceTrusted(uid), isFalse);

      final trusted = await service.trustCurrentDevice(
        uid,
        deviceName: 'iPhone 16 Pro',
        platform: 'iOS',
      );
      expect(trusted.deviceName, 'iPhone 16 Pro');
      expect(trusted.isCurrentDevice, isTrue);
      expect(await service.isCurrentDeviceTrusted(uid), isTrue);

      final list = await service.listTrustedDevices(uid);
      expect(list.length, 1);
      expect(list.first.isCurrentDevice, isTrue);

      // Add an expired device and ensure it is filtered out
      await fakeFirestore
          .collection('user')
          .doc(uid)
          .collection('trusted_devices')
          .doc('expired-dev')
          .set({
        'deviceName': 'Old iPad',
        'platform': 'iOS',
        'trustedAt': Timestamp.fromDate(
            DateTime.now().subtract(const Duration(days: 60))),
        'lastSeenAt': Timestamp.fromDate(
            DateTime.now().subtract(const Duration(days: 40))),
        'expiresAt': Timestamp.fromDate(
            DateTime.now().subtract(const Duration(days: 10))),
      });

      final activeOnly = await service.listTrustedDevices(uid);
      expect(activeOnly.length, 1);
      expect(activeOnly.first.id, trusted.id);

      await service.revokeTrustedDevice(uid, trusted.id);
      expect(await service.isCurrentDeviceTrusted(uid), isFalse);

      await service.trustCurrentDevice(
        uid,
        deviceName: 'MacBook Pro',
        platform: 'macOS',
      );
      await service.revokeAllTrustedDevices(uid);
      expect(await service.listTrustedDevices(uid), isEmpty);
    });
  });

  group('TwoFactorAuthWidget Tests', () {
    testWidgets(
        'renders all 2FA sections cleanly on 360px viewport and supports recovery codes & trusted device toggle',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final fakeFirestore = FakeFirebaseFirestore();
      final secureStorage = _InMemorySecureTokenStorage();
      final service = TwoFactorAuthService(
        firestore: fakeFirestore,
        secureStorage: secureStorage,
        deviceMetadataProvider: () async =>
            (deviceName: 'Test Mac', platform: 'macOS'),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: TwoFactorAuthWidget(
            service: service,
            uidOverride: 'user-widget-1',
            emailOverride: 'trader@realizealpha.com',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Two-Factor Authentication'), findsOneWidget);
      expect(find.text('2FA Not Configured'), findsOneWidget);
      expect(find.text('Authenticator App (TOTP)'), findsOneWidget);
      expect(find.text('SMS Backup'), findsOneWidget);
      expect(find.text('Recovery Codes'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Trusted Devices'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Trusted Devices'), findsOneWidget);

      // Generate recovery codes
      await tester.ensureVisible(find.text('Generate Recovery Codes'));
      await tester.tap(find.text('Generate Recovery Codes'));
      await tester.pumpAndSettle();

      expect(find.text('Save Your Recovery Codes'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(
        find.text('8 of 8 one-time recovery codes remaining.'),
        findsOneWidget,
      );

      // Trust current device
      await tester.scrollUntilVisible(
        find.text('Trust this device (30 days)'),
        200,
      );
      await tester.ensureVisible(find.text('Trust this device (30 days)'));
      await tester.tap(find.text('Trust this device (30 days)'));
      await tester.pumpAndSettle();

      expect(find.text('Current'), findsOneWidget);
      await tester.ensureVisible(find.text('Revoke All'));
      expect(find.text('Revoke All'), findsOneWidget);
    });
  });
}
