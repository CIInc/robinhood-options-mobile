import 'package:barcode_widget/barcode_widget.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/services/two_factor_auth_service.dart';

/// Interactive Two-Factor Authentication (2FA) setup & management screen.
///
/// Supports:
/// - Authenticator App (TOTP) enrollment & removal
/// - SMS Backup factor enrollment & removal
/// - One-time recovery code generation & status tracking
/// - Trusted device registration, listing, and revocation
class TwoFactorAuthWidget extends StatefulWidget {
  final TwoFactorAuthService? service;
  final String? uidOverride;
  final String? emailOverride;

  const TwoFactorAuthWidget({
    super.key,
    this.service,
    this.uidOverride,
    this.emailOverride,
  });

  @override
  State<TwoFactorAuthWidget> createState() => _TwoFactorAuthWidgetState();
}

class _TwoFactorAuthWidgetState extends State<TwoFactorAuthWidget> {
  late final TwoFactorAuthService _service;

  bool _isLoading = true;
  bool _isBusy = false;
  List<MultiFactorInfo> _enrolledFactors = const [];
  RecoveryCodeStatus _recoveryStatus = RecoveryCodeStatus.empty;
  List<TrustedDevice> _trustedDevices = const [];
  bool _isCurrentDeviceTrusted = false;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? TwoFactorAuthService();
    _loadState();
  }

  String? get _uid =>
      widget.uidOverride ?? FirebaseAuth.instance.currentUser?.uid;

  String get _accountLabel =>
      widget.emailOverride ??
      FirebaseAuth.instance.currentUser?.email ??
      'RealizeAlpha';

  Future<void> _loadState({bool showLoader = false}) async {
    if (!mounted) return;
    if (showLoader) {
      setState(() => _isLoading = true);
    }
    try {
      final uid = _uid;
      final factors = widget.uidOverride != null
          ? const <MultiFactorInfo>[]
          : await _service.getEnrolledFactors();
      final recovery = uid != null
          ? await _service.getRecoveryCodeStatus(uid)
          : RecoveryCodeStatus.empty;
      final devices = uid != null
          ? await _service.listTrustedDevices(uid)
          : const <TrustedDevice>[];
      final currentTrusted =
          uid != null ? await _service.isCurrentDeviceTrusted(uid) : false;

      if (!mounted) return;
      setState(() {
        _enrolledFactors = factors;
        _recoveryStatus = recovery;
        _trustedDevices = devices;
        _isCurrentDeviceTrusted = currentTrusted;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSnackBar('Failed to load 2FA settings: $e', isError: true);
    }
  }

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  Future<void> _startTotpSetup() async {
    setState(() => _isBusy = true);
    try {
      final secret = await _service.startTotpEnrollment();
      final qrUrl = await secret.generateQrCodeUrl(
        accountName: _accountLabel,
        issuer: 'RealizeAlpha',
      );
      if (!mounted) return;
      setState(() => _isBusy = false);

      final controller = TextEditingController();
      String? dialogError;
      bool submitting = false;

      final enrolled = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: const Text('Set Up Authenticator App'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Scan this QR code with Google Authenticator, Authy, or 1Password, then enter the 6-digit code.',
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: BarcodeWidget(
                      barcode: Barcode.qrCode(),
                      data: qrUrl,
                      width: 160,
                      height: 160,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.copy, size: 16),
                        label: const Text('Copy Secret'),
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: secret.secretKey),
                          );
                          if (dialogContext.mounted) {
                            ScaffoldMessenger.of(dialogContext).showSnackBar(
                              const SnackBar(
                                content: Text('Secret key copied'),
                              ),
                            );
                          }
                        },
                      ),
                      if (!kIsWeb)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.open_in_new, size: 16),
                          label: const Text('Open OTP App'),
                          onPressed: () => secret.openInOtpApp(qrUrl),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: controller,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 22,
                      letterSpacing: 6,
                      fontWeight: FontWeight.bold,
                    ),
                    decoration: InputDecoration(
                      labelText: '6-digit verification code',
                      hintText: '123456',
                      border: const OutlineInputBorder(),
                      errorText: dialogError,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: submitting
                    ? null
                    : () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: submitting
                    ? null
                    : () async {
                        final code = controller.text.trim();
                        if (code.length != 6) {
                          setDialogState(() {
                            dialogError = 'Enter a 6-digit code';
                          });
                          return;
                        }
                        setDialogState(() {
                          submitting = true;
                          dialogError = null;
                        });
                        try {
                          await _service.finishTotpEnrollment(secret, code);
                          if (dialogContext.mounted) {
                            Navigator.of(dialogContext).pop(true);
                          }
                        } catch (e) {
                          if (!dialogContext.mounted) return;
                          setDialogState(() {
                            submitting = false;
                            dialogError = 'Invalid code or enrollment failed';
                          });
                        }
                      },
                child: submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Verify & Enable'),
              ),
            ],
          ),
        ),
      );
      controller.dispose();

      if (enrolled == true) {
        _showSnackBar('Authenticator App 2FA enabled');
        await _loadState();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _showSnackBar('Could not start TOTP setup: $e', isError: true);
    }
  }

  Future<void> _startSmsSetup() async {
    final phoneController = TextEditingController();
    final phone = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Add SMS Backup'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Enter your mobile number in E.164 format (for example, +15551234567).',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone Number',
                hintText: '+15551234567',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(phoneController.text.trim()),
            child: const Text('Send Code'),
          ),
        ],
      ),
    );
    phoneController.dispose();

    if (!mounted || phone == null || phone.isEmpty) return;

    setState(() => _isBusy = true);
    try {
      final session = await _service.getMultiFactorSession();
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: phone,
        multiFactorSession: session,
        verificationCompleted: (PhoneAuthCredential credential) async {
          final user = FirebaseAuth.instance.currentUser;
          if (user != null) {
            await user.multiFactor.enroll(
              PhoneMultiFactorGenerator.getAssertion(credential),
              displayName: 'SMS Backup',
            );
            if (mounted) {
              setState(() => _isBusy = false);
              _showSnackBar('SMS Backup 2FA enabled');
              await _loadState();
            }
          }
        },
        verificationFailed: (FirebaseAuthException e) {
          if (!mounted) return;
          setState(() => _isBusy = false);
          _showSnackBar(
            'SMS verification failed: ${e.message ?? e.code}',
            isError: true,
          );
        },
        codeSent: (String verificationId, int? resendToken) async {
          if (!mounted) return;
          setState(() => _isBusy = false);
          final codeController = TextEditingController();
          final smsCode = await showDialog<String>(
            context: context,
            barrierDismissible: false,
            builder: (dialogContext) => AlertDialog(
              title: const Text('Enter SMS Code'),
              content: TextField(
                controller: codeController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                decoration: const InputDecoration(
                  hintText: '123456',
                  border: OutlineInputBorder(),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext)
                      .pop(codeController.text.trim()),
                  child: const Text('Verify'),
                ),
              ],
            ),
          );
          codeController.dispose();
          if (!mounted || smsCode == null || smsCode.isEmpty) return;

          setState(() => _isBusy = true);
          try {
            await _service.finishPhoneEnrollment(verificationId, smsCode);
            if (!mounted) return;
            setState(() => _isBusy = false);
            _showSnackBar('SMS Backup 2FA enabled');
            await _loadState();
          } catch (e) {
            if (!mounted) return;
            setState(() => _isBusy = false);
            _showSnackBar('Failed to enroll SMS factor: $e', isError: true);
          }
        },
        codeAutoRetrievalTimeout: (_) {},
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _showSnackBar('Could not start SMS setup: $e', isError: true);
    }
  }

  Future<void> _confirmUnenrollFactor(MultiFactorInfo factor) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove 2FA Method?'),
        content: Text(
          'Remove "${factor.displayName ?? factor.factorId}" from your account?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
              foregroundColor: Theme.of(dialogContext).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    setState(() => _isBusy = true);
    try {
      await _service.unenrollFactor(factor);
      _showSnackBar('2FA method removed');
      await _loadState();
    } catch (e) {
      _showSnackBar('Failed to remove factor: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _generateRecoveryCodes() async {
    final uid = _uid;
    if (uid == null) {
      _showSnackBar('Sign in required to generate recovery codes.',
          isError: true);
      return;
    }

    setState(() => _isBusy = true);
    try {
      final codes = _service.generateRecoveryCodes(count: 8);
      await _service.saveRecoveryCodes(uid, codes);
      if (!mounted) return;
      setState(() => _isBusy = false);

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Save Your Recovery Codes'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Store these one-time codes in a safe place. Each code can be used once if you lose access to your authenticator or phone. They will not be shown again.',
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(dialogContext)
                        .colorScheme
                        .surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: codes
                        .map(
                          (code) => SelectableText(
                            code,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            OutlinedButton.icon(
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('Copy All'),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: codes.join('\n')));
                if (dialogContext.mounted) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(content: Text('Recovery codes copied')),
                  );
                }
              },
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      );
      await _loadState();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      _showSnackBar('Failed to generate recovery codes: $e', isError: true);
    }
  }

  Future<void> _toggleTrustCurrentDevice() async {
    final uid = _uid;
    if (uid == null) return;
    setState(() => _isBusy = true);
    try {
      if (_isCurrentDeviceTrusted) {
        final deviceId = await _service.getOrCreateDeviceId();
        await _service.revokeTrustedDevice(uid, deviceId);
        _showSnackBar('Removed this device from trusted devices');
      } else {
        await _service.trustCurrentDevice(uid);
        _showSnackBar('Device trusted for 30 days');
      }
      await _loadState();
    } catch (e) {
      _showSnackBar('Failed to update trusted device: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _revokeDevice(TrustedDevice device) async {
    final uid = _uid;
    if (uid == null) return;
    setState(() => _isBusy = true);
    try {
      await _service.revokeTrustedDevice(uid, device.id);
      _showSnackBar('Revoked ${device.deviceName}');
      await _loadState();
    } catch (e) {
      _showSnackBar('Failed to revoke device: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _revokeAllDevices() async {
    final uid = _uid;
    if (uid == null) return;
    setState(() => _isBusy = true);
    try {
      await _service.revokeAllTrustedDevices(uid);
      _showSnackBar('All trusted devices revoked');
      await _loadState();
    } catch (e) {
      _showSnackBar('Failed to revoke devices: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final totpFactors =
        _enrolledFactors.whereType<TotpMultiFactorInfo>().toList();
    final phoneFactors =
        _enrolledFactors.whereType<PhoneMultiFactorInfo>().toList();
    final is2faEnabled = _enrolledFactors.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Two-Factor Authentication'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadState,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Semantics(
                    label: is2faEnabled
                        ? 'Two-Factor Authentication Active, ${_enrolledFactors.length} factor enrolled'
                        : 'Two-Factor Authentication Not Configured',
                    child: Card(
                      elevation: 0,
                      color: is2faEnabled
                          ? theme.colorScheme.primaryContainer
                          : theme.colorScheme.surfaceContainerHighest,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Icon(
                              is2faEnabled
                                  ? Icons.verified_user
                                  : Icons.shield_outlined,
                              size: 32,
                              color: is2faEnabled
                                  ? theme.colorScheme.onPrimaryContainer
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    is2faEnabled
                                        ? '2FA Protection Active'
                                        : '2FA Not Configured',
                                    style:
                                        theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    is2faEnabled
                                        ? '${_enrolledFactors.length} verification ${_enrolledFactors.length == 1 ? 'method' : 'methods'} active'
                                        : 'Add an authenticator app or SMS backup to protect your account.',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Authenticator App (TOTP)
                  Card(
                    elevation: 0,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.qr_code_2),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Authenticator App (TOTP)',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (totpFactors.isEmpty) ...[
                            const Text(
                              'Use an authenticator app to generate time-based 6-digit verification codes.',
                            ),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: _isBusy ? null : _startTotpSetup,
                              icon: const Icon(Icons.add),
                              label: const Text('Set Up Authenticator App'),
                            ),
                          ] else
                            ...totpFactors.map(
                              (factor) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  factor.displayName ?? 'Authenticator App',
                                ),
                                subtitle: Text(
                                  'Enrolled ${DateFormat.yMMMd().format(DateTime.fromMillisecondsSinceEpoch((factor.enrollmentTimestamp * 1000).round()))}',
                                ),
                                trailing: TextButton(
                                  onPressed: _isBusy
                                      ? null
                                      : () => _confirmUnenrollFactor(factor),
                                  child: const Text('Remove'),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // SMS Backup
                  Card(
                    elevation: 0,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.sms_outlined),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'SMS Backup',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          if (phoneFactors.isEmpty) ...[
                            const Text(
                              'Add a backup phone number to receive SMS verification codes.',
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: _isBusy ? null : _startSmsSetup,
                              icon: const Icon(Icons.phone_android),
                              label: const Text('Add SMS Backup'),
                            ),
                          ] else
                            ...phoneFactors.map(
                              (factor) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(factor.phoneNumber),
                                subtitle: Text(
                                  factor.displayName ?? 'SMS Backup',
                                ),
                                trailing: TextButton(
                                  onPressed: _isBusy
                                      ? null
                                      : () => _confirmUnenrollFactor(factor),
                                  child: const Text('Remove'),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Recovery Codes
                  Card(
                    elevation: 0,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.key_outlined),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Recovery Codes',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _recoveryStatus.hasCodes
                                ? '${_recoveryStatus.remainingCount} of ${_recoveryStatus.totalCount} one-time recovery codes remaining.'
                                : 'Generate one-time backup codes in case you lose access to your 2FA device.',
                          ),
                          if (_recoveryStatus.generatedAt != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Last generated: ${DateFormat.yMMMd().format(_recoveryStatus.generatedAt!)}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: _isBusy ? null : _generateRecoveryCodes,
                            icon: const Icon(Icons.refresh),
                            label: Text(
                              _recoveryStatus.hasCodes
                                  ? 'Regenerate Recovery Codes'
                                  : 'Generate Recovery Codes',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Trusted Devices
                  Card(
                    elevation: 0,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.devices_outlined),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Trusted Devices',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (_trustedDevices.isNotEmpty)
                                TextButton(
                                  onPressed: _isBusy ? null : _revokeAllDevices,
                                  child: const Text('Revoke All'),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Trust this device (30 days)'),
                            subtitle: const Text(
                              'Skip routine 2FA prompts on this device for 30 days',
                            ),
                            value: _isCurrentDeviceTrusted,
                            onChanged: _isBusy
                                ? null
                                : (_) => _toggleTrustCurrentDevice(),
                          ),
                          if (_trustedDevices.isEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                'No trusted devices registered.',
                                style: theme.textTheme.bodySmall,
                              ),
                            )
                          else
                            ..._trustedDevices.map(
                              (device) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(
                                  device.platform.toLowerCase() == 'ios' ||
                                          device.platform.toLowerCase() ==
                                              'android'
                                      ? Icons.smartphone
                                      : Icons.laptop_mac,
                                ),
                                title: Wrap(
                                  spacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(device.deviceName),
                                    if (device.isCurrentDevice)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: theme
                                              .colorScheme.secondaryContainer,
                                          borderRadius:
                                              BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          'Current',
                                          style: theme.textTheme.labelSmall,
                                        ),
                                      ),
                                  ],
                                ),
                                subtitle: Text(
                                  '${device.platform} · Expires ${DateFormat.yMMMd().format(device.expiresAt)}',
                                ),
                                trailing: IconButton(
                                  tooltip: 'Revoke device',
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: _isBusy
                                      ? null
                                      : () => _revokeDevice(device),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
