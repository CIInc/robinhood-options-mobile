// Copyright 2022, the Chromium project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:io';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:collection/collection.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:provider/provider.dart';
// import 'package:flutter_facebook_auth/flutter_facebook_auth.dart';
import 'package:smart_auth/smart_auth.dart';
import 'package:robinhood_options_mobile/main.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';

typedef OAuthSignIn = void Function();

enum AuthButtonType { apple, google }

// If set to true, the app will request notification permissions to use
// silent verification for SMS MFA instead of Recaptcha.
const withSilentVerificationSMSMFA = true;

/// Helper class to show a snackbar using the passed context.
class ScaffoldSnackbar {
  // ignore: public_member_api_docs
  ScaffoldSnackbar(this._context);

  /// The scaffold of current context.
  factory ScaffoldSnackbar.of(BuildContext context) {
    return ScaffoldSnackbar(context);
  }

  final BuildContext _context;

  /// Helper method to show a SnackBar.
  void show(String message) {
    ScaffoldMessenger.of(_context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}

/// The mode of the current auth session, either [AuthMode.login] or [AuthMode.register].
// ignore: public_member_api_docs
enum AuthMode { login, register, phone }

extension on AuthMode {
  String get label => this == AuthMode.login
      ? 'Sign in'
      : this == AuthMode.phone
          ? 'Sign in'
          : 'Register';
}

/// Entrypoint example for various sign-in flows with Firebase.
class AuthGate extends StatefulWidget {
  final Function(User?)? onSignin;
  final ScrollController? scrollController;
  const AuthGate({super.key, this.onSignin, this.scrollController});
  static String? appleAuthorizationCode;
  @override
  State<StatefulWidget> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  TextEditingController emailController = TextEditingController();
  TextEditingController passwordController = TextEditingController();
  TextEditingController phoneController = TextEditingController();

  GlobalKey<FormState> formKey = GlobalKey<FormState>();
  String error = '';
  String verificationId = '';

  AuthMode mode = AuthMode.phone;

  bool isLoading = false;
  bool _obscurePassword = true;
  bool _showEmailPhoneSignIn = false;
  User? _anonymousUserBeforeAuth;
  String? _anonymousIdTokenBeforeAuth;

  Future<void> _requestPhoneNumberHint() async {
    if (!kIsWeb && Platform.isAndroid) {
      try {
        final res = await SmartAuth.instance.requestPhoneNumberHint();
        if (res.hasData && res.data != null) {
          setState(() {
            phoneController.text = res.data!;
          });
        }
      } catch (e) {
        debugPrint('Phone hint failed: $e');
      }
    }
  }

  void setIsLoading() {
    if (!mounted) return;
    setState(() {
      isLoading = !isLoading;
    });
  }

  late Map<AuthButtonType, OAuthSignIn> authButtons;

  @override
  void initState() {
    super.initState();

    // Skip notification permission request during integration tests
    const bool isIntegrationTest = bool.fromEnvironment('INTEGRATION_TEST');
    if (withSilentVerificationSMSMFA && !kIsWeb && !isIntegrationTest) {
      FirebaseMessaging messaging = FirebaseMessaging.instance;
      // Throws on unsigned/debug desktop builds; it is not awaited, so it must not go unhandled.
      messaging.requestPermission().then<void>((_) {}).catchError((Object e) {
        debugPrint('Notification permission request failed: $e');
      });
    }

    if (!kIsWeb && Platform.isMacOS) {
      authButtons = {
        AuthButtonType.apple: () => _handleMultiFactorException(
              _signInWithApple,
            ),
      };
    } else {
      authButtons = {
        AuthButtonType.apple: () => _handleMultiFactorException(
              _signInWithApple,
            ),
        AuthButtonType.google: () => _handleMultiFactorException(
              _signInWithGoogle,
            ),
      };
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: FocusScope.of(context).unfocus,
      child: Scaffold(
        body: Center(
          child: SingleChildScrollView(
            controller: widget.scrollController,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: SafeArea(
                  child: AutofillGroup(
                    child: Form(
                      key: formKey,
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 400),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(height: 40),
                            Image.asset(
                              'assets/images/icon.png',
                              height: 80,
                              width: 80,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'RealizeAlpha',
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineMedium
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                            ),
                            const SizedBox(height: 32),
                            Visibility(
                              visible: error.isNotEmpty,
                              child: MaterialBanner(
                                backgroundColor: Theme.of(context)
                                    .colorScheme
                                    .errorContainer,
                                content: SelectableText(error),
                                actions: [
                                  TextButton(
                                    onPressed: () {
                                      setState(() {
                                        error = '';
                                      });
                                    },
                                    child: Text(
                                      'Dismiss',
                                      style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onErrorContainer),
                                    ),
                                  ),
                                ],
                                contentTextStyle: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onErrorContainer),
                                padding: const EdgeInsets.all(10),
                              ),
                            ),
                            const SizedBox(height: 20),
                            if (authButtons.isNotEmpty) ...[
                              ...authButtons.keys.map(
                                (button) => Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 5),
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 200),
                                    child: isLoading
                                        ? Container(
                                            color: Colors.grey[200],
                                            height: 50,
                                            width: double.infinity,
                                          )
                                        : SizedBox(
                                            width: double.infinity,
                                            height: 50,
                                            child: _buildAuthButton(
                                              context,
                                              button,
                                              authButtons[button],
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 20),
                              TextButton.icon(
                                onPressed: () {
                                  setState(() {
                                    _showEmailPhoneSignIn =
                                        !_showEmailPhoneSignIn;
                                  });
                                },
                                icon: Icon(
                                  _showEmailPhoneSignIn
                                      ? Icons.expand_less
                                      : Icons.expand_more,
                                ),
                                label: Text(
                                  _showEmailPhoneSignIn
                                      ? 'Hide phone or email sign-in'
                                      : 'Or sign in with',
                                ),
                              ),
                            ],
                            if (_showEmailPhoneSignIn) ...[
                              const SizedBox(height: 12),
                              SegmentedButton(
                                expandedInsets: const EdgeInsets.all(8),
                                style: SegmentedButton.styleFrom(
                                    textStyle: TextStyle(fontSize: 18)),
                                segments: [
                                  ButtonSegment(
                                      value: 'phone',
                                      icon: Icon(Icons.phone),
                                      label: Text(
                                        'Phone',
                                      )),
                                  ButtonSegment(
                                      value: 'email',
                                      icon: Icon(Icons.email),
                                      label: Text('Email')),
                                ],
                                selected: {
                                  mode == AuthMode.phone ? 'phone' : 'email'
                                },
                                onSelectionChanged: (p0) {
                                  setState(() {
                                    mode = p0.contains('phone')
                                        ? AuthMode.phone
                                        : AuthMode.login;
                                  });
                                  if (mode == AuthMode.phone) {
                                    _requestPhoneNumberHint();
                                  }
                                },
                              ),
                              const SizedBox(height: 10),
                              AnimatedCrossFade(
                                  // excludeBottomFocus: false,
                                  firstChild: Padding(
                                    padding: const EdgeInsets.only(top: 10),
                                    child: Column(
                                      children: [
                                        TextFormField(
                                          controller: emailController,
                                          decoration: const InputDecoration(
                                            hintText: 'Email',
                                            labelText: 'Email',
                                            border: OutlineInputBorder(),
                                            prefixIcon:
                                                Icon(Icons.email_outlined),
                                            filled: true,
                                          ),
                                          keyboardType:
                                              TextInputType.emailAddress,
                                          autofillHints: const [
                                            AutofillHints.email
                                          ],
                                          validator: (value) {
                                            if (mode == AuthMode.phone) {
                                              return null;
                                            }
                                            if (value == null ||
                                                value.isEmpty) {
                                              return 'Email is required';
                                            }
                                            // Basic email validation
                                            final emailRegex = RegExp(
                                              r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$',
                                            );
                                            if (!emailRegex.hasMatch(value)) {
                                              return 'Please enter a valid email address';
                                            }
                                            return null;
                                          },
                                        ),
                                        const SizedBox(height: 20),
                                        TextFormField(
                                          controller: passwordController,
                                          obscureText: _obscurePassword,
                                          decoration: InputDecoration(
                                            hintText: 'Password',
                                            labelText: 'Password',
                                            border: const OutlineInputBorder(),
                                            filled: true,
                                            suffixIcon: IconButton(
                                              icon: Icon(
                                                _obscurePassword
                                                    ? Icons.visibility_off
                                                    : Icons.visibility,
                                              ),
                                              onPressed: () {
                                                setState(() {
                                                  _obscurePassword =
                                                      !_obscurePassword;
                                                });
                                              },
                                            ),
                                          ),
                                          validator: (value) {
                                            if (mode == AuthMode.phone) {
                                              return null;
                                            }
                                            if (value == null ||
                                                value.isEmpty) {
                                              return 'Password is required';
                                            }
                                            if (mode == AuthMode.register &&
                                                value.length < 6) {
                                              return 'Password must be at least 6 characters';
                                            }
                                            return null;
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                  secondChild: Padding(
                                    padding: const EdgeInsets.only(top: 10),
                                    child: Column(
                                      children: [
                                        TextFormField(
                                          controller: phoneController,
                                          decoration: InputDecoration(
                                            hintText: '+1 234 567 8910',
                                            labelText:
                                                'Phone number with country code',
                                            helperText:
                                                'Format: +[country code] [number]',
                                            border: const OutlineInputBorder(),
                                            prefixIcon: const Icon(
                                                Icons.phone_outlined),
                                            filled: true,
                                            suffixIcon: IconButton(
                                              icon: const Icon(
                                                  Icons.contact_phone),
                                              onPressed:
                                                  _requestPhoneNumberHint,
                                            ),
                                          ),
                                          keyboardType: TextInputType.phone,
                                          autofillHints: const [
                                            AutofillHints.telephoneNumber,
                                            AutofillHints.telephoneNumberDevice
                                          ],
                                          validator: (value) {
                                            if (mode != AuthMode.phone) {
                                              return null;
                                            }
                                            if (value == null ||
                                                value.isEmpty) {
                                              return 'Phone number is required';
                                            }
                                            if (!value.startsWith('+')) {
                                              return 'Please include country code (e.g., +1)';
                                            }
                                            if (value.length < 10) {
                                              return 'Please enter a valid phone number';
                                            }
                                            return null;
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                  crossFadeState: mode != AuthMode.phone
                                      ? CrossFadeState.showFirst
                                      : CrossFadeState.showSecond,
                                  duration: Duration(milliseconds: 200)),
                              const SizedBox(height: 20),
                              SizedBox(
                                width: double.infinity,
                                height: 50,
                                child: FilledButton(
                                  onPressed: isLoading
                                      ? null
                                      : () => _handleMultiFactorException(
                                            _emailAndPassword,
                                          ),
                                  child: isLoading
                                      ? Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            const SizedBox(
                                              width: 20,
                                              height: 20,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                valueColor:
                                                    AlwaysStoppedAnimation<
                                                        Color>(Colors.white),
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Text('Signing in...'),
                                          ],
                                        )
                                      : Text(mode.label),
                                ),
                              ),
                              AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 200),
                                  child: mode != AuthMode.phone
                                      ? Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            TextButton(
                                              onPressed: _resetPassword,
                                              child: const Text(
                                                  'Forgot password?'),
                                            ),
                                            TextButton(
                                              onPressed: () {
                                                setState(() {
                                                  mode = mode == AuthMode.login
                                                      ? AuthMode.register
                                                      : AuthMode.login;
                                                });
                                              },
                                              child: Text(mode == AuthMode.login
                                                  ? 'Register'
                                                  : 'Login'),
                                            ),
                                          ],
                                        )
                                      : null),
                              const SizedBox(height: 20),
                            ],
                            // Removing Guest login option to force users to register
                            // SizedBox(
                            //   width: double.infinity,
                            //   height: 50,
                            //   child: FilledButton.tonal(
                            //     onPressed: _anonymousAuth,
                            //     child: const Text('Continue as guest'),
                            //   ),
                            // ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future _resetPassword() async {
    String email = emailController.text.isNotEmpty ? emailController.text : '';
    final formKey = GlobalKey<FormState>();

    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Reset Password'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState?.validate() ?? false) {
                  Navigator.of(context).pop();
                }
              },
              child: const Text('Send Reset Email'),
            ),
          ],
          content: Form(
            key: formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Enter your email address and we\'ll send you a link to reset your password.',
                ),
                const SizedBox(height: 20),
                TextFormField(
                  initialValue: email,
                  decoration: const InputDecoration(
                    hintText: 'Email',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.email_outlined),
                    filled: true,
                  ),
                  keyboardType: TextInputType.emailAddress,
                  autofocus: true,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Email is required';
                    }
                    final emailRegex = RegExp(
                      r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$',
                    );
                    if (!emailRegex.hasMatch(value)) {
                      return 'Please enter a valid email address';
                    }
                    return null;
                  },
                  onChanged: (value) {
                    email = value;
                  },
                ),
              ],
            ),
          ),
        );
      },
    );

    if (email.isNotEmpty) {
      try {
        await auth.sendPasswordResetEmail(email: email);
        if (mounted) {
          ScaffoldSnackbar.of(context).show(
            '✓ Password reset email sent! Check your inbox.',
          );
        }
      } on FirebaseAuthException catch (e) {
        if (mounted) {
          String errorMsg = 'Error sending reset email';
          if (e.code == 'user-not-found') {
            errorMsg = 'No account found with this email';
          } else if (e.code == 'invalid-email') {
            errorMsg = 'Invalid email address';
          }
          ScaffoldSnackbar.of(context).show(errorMsg);
        }
      } catch (e) {
        if (mounted) {
          ScaffoldSnackbar.of(context).show('Error sending reset email');
        }
      }
    }
  }

  // Do not remove this comment as we might want to reintroduce guest access at some point.
  // Removed for now to force users to create an account and avoid "spammers".
  // Future<void> _anonymousAuth() async {
  //   setIsLoading();

  //   try {
  //     await auth.signInAnonymously();
  //     if (widget.onSignin != null && auth.currentUser != null) {
  //       widget.onSignin!(auth.currentUser!);
  //     }
  //   } on FirebaseAuthException catch (e) {
  //     setState(() {
  //       error = '${e.message}';
  //     });
  //   } catch (e) {
  //     setState(() {
  //       error = '$e';
  //     });
  //   } finally {
  //     setIsLoading();
  //   }
  // }

  Future<void> _handleMultiFactorException(
    Future<void> Function() authFunction,
  ) async {
    setIsLoading();
    try {
      _anonymousUserBeforeAuth =
          auth.currentUser?.isAnonymous == true ? auth.currentUser : null;
      try {
        _anonymousIdTokenBeforeAuth =
            await _anonymousUserBeforeAuth?.getIdToken();
      } catch (e) {
        debugPrint('Could not capture anonymous paper session: $e');
        _anonymousIdTokenBeforeAuth = null;
      }
      await authFunction();
      if (auth.currentUser != null && !auth.currentUser!.isAnonymous) {
        // Show success message
        if (mounted) {
          ScaffoldSnackbar.of(context).show('✓ Successfully signed in!');
        }
        await _completeSignIn(auth.currentUser!);
      }
    } on FirebaseAuthMultiFactorException catch (e) {
      setState(() {
        error = '${e.message}';
      });
      final firstTotpHint = e.resolver.hints
          .firstWhereOrNull((element) => element is TotpMultiFactorInfo);
      if (firstTotpHint != null) {
        if (mounted) {
          final code = await getSmsCodeFromUser(context);
          if (code != null) {
            final assertion =
                await TotpMultiFactorGenerator.getAssertionForSignIn(
              firstTotpHint.uid,
              code,
            );
            await e.resolver.resolveSignIn(assertion);
            if (auth.currentUser != null) {
              await _completeSignIn(auth.currentUser!);
            }
            return;
          }
        }
      }

      final firstPhoneHint = e.resolver.hints
          .firstWhereOrNull((element) => element is PhoneMultiFactorInfo);

      if (firstPhoneHint is! PhoneMultiFactorInfo) {
        return;
      }
      await auth.verifyPhoneNumber(
        multiFactorSession: e.resolver.session,
        multiFactorInfo: firstPhoneHint,
        verificationCompleted: (PhoneAuthCredential credential) async {
          try {
            await e.resolver.resolveSignIn(
              PhoneMultiFactorGenerator.getAssertion(
                credential,
              ),
            );
            if (auth.currentUser != null) {
              await _completeSignIn(auth.currentUser!);
            }
          } catch (e) {
            debugPrint('Phone MFA auto-verification failed: $e');
          }
        },
        verificationFailed: print,
        codeSent: (String verificationId, int? resendToken) async {
          final smsCode = await getSmsCodeFromUser(context);

          if (smsCode != null) {
            // Create a PhoneAuthCredential with the code
            final credential = PhoneAuthProvider.credential(
              verificationId: verificationId,
              smsCode: smsCode,
            );

            try {
              await e.resolver.resolveSignIn(
                PhoneMultiFactorGenerator.getAssertion(
                  credential,
                ),
              );
              await _completeSignIn(auth.currentUser!);
            } on FirebaseAuthException catch (e) {
              debugPrint(e.message);
            }
          }
        },
        codeAutoRetrievalTimeout: print,
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'canceled' ||
          e.code == 'cancelled' ||
          e.code == 'popup-closed-by-user') {
        // User cancelled the sign-in modal/dialog
      } else {
        setState(() {
          // Provide more user-friendly error messages
          switch (e.code) {
            case 'user-not-found':
              error =
                  'No account found with this email. Please check or register.';
              break;
            case 'wrong-password':
              error =
                  'Incorrect password. Please try again or reset your password.';
              break;
            case 'email-already-in-use':
              error =
                  'This email is already registered. Try signing in instead.';
              break;
            case 'account-exists-with-different-credential':
              error =
                  'An account already exists with the same email. Please sign in using your existing provider.';
              break;
            case 'weak-password':
              error = 'Password is too weak. Please use at least 6 characters.';
              break;
            case 'invalid-email':
              error = 'Invalid email format. Please check your email address.';
              break;
            case 'network-request-failed':
              error =
                  'Network error. Please check your connection and try again.';
              break;
            case 'too-many-requests':
              error = 'Too many attempts. Please wait a moment and try again.';
              break;
            default:
              error = e.message ?? 'An error occurred. Please try again.';
          }
        });
      }
    } catch (e) {
      if (e is PlatformException &&
          (e.code == 'canceled' ||
              e.code == 'cancelled' ||
              e.code == '1001' ||
              e.message?.toLowerCase().contains('canceled') == true ||
              e.message?.toLowerCase().contains('cancelled') == true)) {
        // User cancelled the sign-in modal/dialog
      } else {
        setState(() {
          debugPrint('Auth unexpected error: $e');
          error = e.toString();
        });
      }
    }
    setIsLoading();
  }

  Future<void> _emailAndPassword() async {
    if (formKey.currentState?.validate() ?? false) {
      TextInput.finishAutofillContext();
      if (mode == AuthMode.login) {
        await auth.signInWithEmailAndPassword(
          email: emailController.text,
          password: passwordController.text,
        );
      } else if (mode == AuthMode.register) {
        await auth.createUserWithEmailAndPassword(
          email: emailController.text,
          password: passwordController.text,
        );
      } else {
        await _phoneAuth();
      }
    }
  }

  Future<void> _completeSignIn(User firebaseUser) async {
    final paperStore = Provider.of<PaperTradingStore>(
      context,
      listen: false,
    );
    String? migrationPolicy;
    try {
      final guestUser = _anonymousUserBeforeAuth;
      final guestToken = _anonymousIdTokenBeforeAuth;
      if (guestUser != null && guestUser.uid != firebaseUser.uid) {
        if (guestToken == null) {
          throw StateError(
            'The previous anonymous session could not be verified.',
          );
        }
        final callable = FirebaseFunctions.instance
            .httpsCallable('migrateGuestPaperAccount');
        final preview = await callable.call({
          'guestIdToken': guestToken,
        });
        final response =
            Map<String, dynamic>.from(preview.data as Map<dynamic, dynamic>);
        if (response['conflict'] == true) {
          migrationPolicy = await _choosePaperMigrationPolicy();
          await callable.call({
            'guestIdToken': guestToken,
            'policy': migrationPolicy,
          });
        }
      }

      if (await paperStore.hasLocalGuestAccount()) {
        final hasConflict =
            await paperStore.localGuestAccountConflictsWith(firebaseUser);
        if (hasConflict && migrationPolicy == null) {
          migrationPolicy = await _choosePaperMigrationPolicy();
        }
        final replaceExisting =
            hasConflict && migrationPolicy == 'replace_with_guest';
        await paperStore.migrateLocalGuestAccount(
          firebaseUser,
          replaceExisting: replaceExisting,
        );
      } else {
        await paperStore.ensureLoaded(firebaseUser);
      }
    } catch (e) {
      try {
        await paperStore.ensureLoaded(firebaseUser);
      } catch (loadError) {
        debugPrint(
          'Could not load the signed-in paper account after migration '
          'failed: $loadError',
        );
      }
      if (mounted) {
        ScaffoldSnackbar.of(context).show(
          'Signed in, but Paper Trading data could not be transferred: $e',
        );
      }
    }

    if (widget.onSignin != null && mounted) {
      await Future.sync(() => widget.onSignin!(firebaseUser));
    }
  }

  Future<String> _choosePaperMigrationPolicy() async {
    return await showDialog<String>(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            title: const Text('Paper Trading data already exists'),
            content: const Text(
              'Choose which balance and positions to keep. Guest order and equity history will be added to the signed-in account either way.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, 'keep_existing'),
                child: const Text('Keep signed-in portfolio'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, 'replace_with_guest'),
                child: const Text('Replace with guest portfolio'),
              ),
            ],
          ),
        ) ??
        'keep_existing';
  }

  Future<void> _phoneAuth() async {
    if (mode != AuthMode.phone) {
      setState(() {
        mode = AuthMode.phone;
      });
    } else {
      if (kIsWeb) {
        final confirmationResult =
            await auth.signInWithPhoneNumber(phoneController.text);
        if (mounted) {
          final smsCode = await getSmsCodeFromUser(context);

          if (smsCode != null) {
            final credential = PhoneAuthProvider.credential(
              verificationId: confirmationResult.verificationId,
              smsCode: smsCode,
            );
            await auth.signInWithCredential(credential);
            if (auth.currentUser != null) {
              await _completeSignIn(auth.currentUser!);
            }
          }
        }
      } else {
        await auth.verifyPhoneNumber(
          phoneNumber: phoneController.text,
          verificationCompleted: (PhoneAuthCredential credential) async {
            try {
              await auth.signInWithCredential(credential);
              if (auth.currentUser != null) {
                await _completeSignIn(auth.currentUser!);
              }
            } catch (e) {
              debugPrint('Phone auto-verification failed: $e');
            }
          },
          verificationFailed: (e) {
            setState(() {
              error = '${e.message}';
            });
          },
          codeSent: (String verificationId, int? resendToken) async {
            final smsCode = await getSmsCodeFromUser(context);

            if (smsCode != null) {
              // Create a PhoneAuthCredential with the code
              final credential = PhoneAuthProvider.credential(
                verificationId: verificationId,
                smsCode: smsCode,
              );

              try {
                // Sign the user in (or link) with the credential
                await auth.signInWithCredential(credential);
                if (auth.currentUser != null) {
                  await _completeSignIn(auth.currentUser!);
                }
              } on FirebaseAuthException catch (e) {
                setState(() {
                  error = e.message ?? '';
                });
              }
            }
          },
          codeAutoRetrievalTimeout: (e) {
            setState(() {
              error = e;
            });
          },
        );
      }
    }
  }

  Future<void> _signInWithGoogle() async {
    try {
      if (kIsWeb) {
        await auth.signInWithPopup(GoogleAuthProvider());
        return;
      }

      // final googleSignIn = GoogleSignIn.instance(scopes: const ['email', 'profile']);

      // Trigger the authentication flow.
      // final googleUser = await googleSignIn.signIn();
      final googleUser = await GoogleSignIn.instance
          .authenticate(scopeHint: const ['email', 'profile']);

      // if (googleUser.authentication. == null) {
      //   return;
      // }

      // Obtain the auth details from the request.
      final googleAuth = googleUser.authentication;

      // Create a new credential.
      final credential = GoogleAuthProvider.credential(
        // accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      // Once signed in, return the UserCredential.
      await auth.signInWithCredential(credential);
    } on GoogleSignInException catch (e) {
      debugPrint('Google sign-in failed (${e.code}): ${e.description}');
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        return;
      }
      setState(() {
        error = e.code == GoogleSignInExceptionCode.clientConfigurationError
            ? 'Google sign-in is not configured for this app build.'
            : e.description ?? 'Google sign-in failed. Please try again.';
      });
    } on FirebaseAuthException catch (e) {
      setState(() {
        error = e.message ?? 'Google sign-in failed. Please try again.';
      });
    } on PlatformException catch (e) {
      setState(() {
        error = e.message ?? 'Google sign-in failed. Please try again.';
      });
    } catch (e) {
      setState(() {
        error = 'Google sign-in failed. Please try again.';
      });
    }
  }

  // Future<void> _signInWithFacebook() async {
  //   // Trigger the authentication flow.
  //   // By default we request the email and public profile permissions.
  //   final LoginResult result = await FacebookAuth.instance.login();

  //   if (result.status == LoginStatus.success) {
  //     // Get access token.
  //     final AccessToken accessToken = result.accessToken!;

  //     // Login with token.
  //     await auth.signInWithCredential(
  //       FacebookAuthProvider.credential(accessToken.tokenString),
  //     );
  //   } else if (result.status == LoginStatus.cancelled) {
  //     return;
  //   } else {
  //     debugPrint('Facebook login did not succeed');
  //     debugPrint(result.status.toString());
  //     debugPrint(result.message);
  //   }
  // }
}

Future<void> _signInWithApple() async {
  final appleProvider = AppleAuthProvider();
  appleProvider.addScope('email');
  appleProvider.addScope('name');

  try {
    if (kIsWeb) {
      // Once signed in, return the UserCredential
      await auth.signInWithPopup(appleProvider);
    } else {
      final userCred = await auth.signInWithProvider(appleProvider);
      AuthGate.appleAuthorizationCode =
          userCred.additionalUserInfo?.authorizationCode;
    }
  } on FirebaseAuthException catch (e) {
    if (e.code == 'canceled' ||
        e.code == 'cancelled' ||
        e.code == 'popup-closed-by-user') {
      return;
    }
    rethrow;
  } on PlatformException catch (e) {
    if (e.code == 'canceled' ||
        e.code == 'cancelled' ||
        e.code == '1001' ||
        e.message?.toLowerCase().contains('canceled') == true ||
        e.message?.toLowerCase().contains('cancelled') == true) {
      return;
    }
    rethrow;
  }
}

Future<String?> getSmsCodeFromUser(BuildContext context) async {
  String? smsCode;
  final controller = TextEditingController();

  // Update the UI - wait for the user to enter the SMS code
  await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (context) {
      return AlertDialog(
        title: const Text('Enter Verification Code'),
        content: Container(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Please enter the verification code sent to your device',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              TextField(
                controller: controller,
                onChanged: (value) {
                  smsCode = value;
                },
                decoration: const InputDecoration(
                  hintText: '123456',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.sms_outlined),
                ),
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                autofocus: true,
                maxLength: 6,
                style: const TextStyle(
                  fontSize: 24,
                  letterSpacing: 8,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () {
              smsCode = null;
              Navigator.of(context).pop();
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
            },
            child: const Text('Verify'),
          ),
        ],
      );
    },
  );

  return smsCode;
}

Future<String?> getTotpFromUser(
  BuildContext context,
  TotpSecret totpSecret,
) async {
  String? smsCode;

  final qrCodeUrl = await totpSecret.generateQrCodeUrl(
    accountName: FirebaseAuth.instance.currentUser!.email,
    issuer: 'Firebase',
  );
  if (!context.mounted) return '';
  // Update the UI - wait for the user to enter the SMS code
  await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (context) {
      return AlertDialog(
        title: const Text('TOTP code:'),
        content: Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BarcodeWidget(
                barcode: Barcode.qrCode(),
                data: qrCodeUrl,
                width: 150,
                height: 150,
              ),
              TextField(
                onChanged: (value) {
                  smsCode = value;
                },
                textAlign: TextAlign.center,
                autofocus: true,
              ),
              ElevatedButton(
                onPressed: () {
                  totpSecret.openInOtpApp(qrCodeUrl);
                },
                child: const Text('Open in OTP App'),
              ),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.of(context).pop();
            },
            child: const Text('Sign in'),
          ),
          OutlinedButton(
            onPressed: () {
              smsCode = null;
              Navigator.of(context).pop();
            },
            child: const Text('Cancel'),
          ),
        ],
      );
    },
  );

  return smsCode;
}

Widget _buildAuthButton(
    BuildContext context, AuthButtonType type, VoidCallback? onPressed) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  switch (type) {
    case AuthButtonType.apple:
      return ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(Icons.apple, color: isDark ? Colors.black : Colors.white),
        label: Text('Sign in with Apple',
            style: TextStyle(color: isDark ? Colors.black : Colors.white)),
        style: ElevatedButton.styleFrom(
          backgroundColor: isDark ? Colors.white : Colors.black,
          minimumSize: const Size(double.infinity, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      );
    case AuthButtonType.google:
      return ElevatedButton.icon(
        onPressed: onPressed,
        icon: const FaIcon(FontAwesomeIcons.google, color: Colors.red),
        label: const Text('Sign in with Google'),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          minimumSize: const Size(double.infinity, 50),
          side: const BorderSide(color: Colors.grey),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
      );
  }
}

/// Helper to build an OAuth provider button for testing and customization.
Widget buildAuthButton(
        BuildContext context, AuthButtonType type, VoidCallback? onPressed) =>
    _buildAuthButton(context, type, onPressed);
