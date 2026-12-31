import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:cloud_functions/cloud_functions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/constants.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/extensions.dart';
import 'package:robinhood_options_mobile/main.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/portfolio_store.dart';
import 'package:robinhood_options_mobile/model/portfolio_historicals_store.dart';
import 'package:robinhood_options_mobile/model/forex_holding_store.dart';
import 'package:robinhood_options_mobile/model/futures_position_store.dart';
import 'package:robinhood_options_mobile/model/option_position_store.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/model/user_info.dart';
import 'package:robinhood_options_mobile/services/biometric_service.dart';
import 'package:robinhood_options_mobile/widgets/two_factor_auth_widget.dart';
import 'package:robinhood_options_mobile/services/secure_token_storage.dart';
import 'package:robinhood_options_mobile/services/feature_access_service.dart';
import 'package:robinhood_options_mobile/services/firebase_service.dart';
import 'package:robinhood_options_mobile/services/firestore_service.dart';
import 'package:robinhood_options_mobile/utils/auth.dart';
import 'package:robinhood_options_mobile/widgets/beta_labs_widget.dart';
import 'package:robinhood_options_mobile/widgets/agentic_trading_settings_widget.dart';
import 'package:robinhood_options_mobile/widgets/futures_trading_settings_widget.dart';
import 'package:robinhood_options_mobile/widgets/more_menu_widget.dart';
import 'package:robinhood_options_mobile/widgets/shared/live_brokerage_switch_confirmation.dart';
import 'package:robinhood_options_mobile/widgets/shared/reset_paper_account_dialog.dart';
import 'package:robinhood_options_mobile/widgets/trade_signal_notification_settings_widget.dart';
import 'package:robinhood_options_mobile/widgets/custom_alerts_widget.dart';
import 'package:robinhood_options_mobile/widgets/backtesting_widget.dart';
import 'package:robinhood_options_mobile/widgets/day_trade_monitor_widget.dart';
import 'package:robinhood_options_mobile/widgets/margin_health_widget.dart';
import 'package:robinhood_options_mobile/widgets/stock_loan_widget.dart';
import 'package:robinhood_options_mobile/widgets/banking_widget.dart';
import 'package:robinhood_options_mobile/widgets/risk_circuit_breaker_settings_widget.dart';
import 'package:robinhood_options_mobile/widgets/automated_drip_settings_widget.dart';
import 'package:robinhood_options_mobile/widgets/tax_documents_widget.dart';
import 'package:robinhood_options_mobile/widgets/corporate_actions_widget.dart';
import 'package:robinhood_options_mobile/widgets/retirement_widget.dart';
import 'package:robinhood_options_mobile/widgets/connected_agents_widget.dart';
import 'package:robinhood_options_mobile/widgets/notification_center_widget.dart';
import 'package:robinhood_options_mobile/model/portfolio_privacy_settings.dart';
import 'package:robinhood_options_mobile/model/user_follow.dart';
import 'package:robinhood_options_mobile/model/instrument_order.dart';
import 'package:robinhood_options_mobile/model/verified_track_record.dart';
import 'package:robinhood_options_mobile/widgets/copy_trade_button_widget.dart';
import 'package:robinhood_options_mobile/widgets/portfolio_privacy_sheet.dart';
import 'package:robinhood_options_mobile/widgets/user_follow_list_dialog.dart';
import 'package:robinhood_options_mobile/widgets/widgets_live_activities_settings_sheet.dart';
import 'package:robinhood_options_mobile/services/github_feedback_service.dart';
import 'package:robinhood_options_mobile/widgets/github_feedback_widget.dart';

import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/widgets/sliverappbar_widget.dart';
import 'package:robinhood_options_mobile/widgets/user_info_widget.dart';
import 'package:robinhood_options_mobile/widgets/users_widget.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:package_info_plus/package_info_plus.dart';

class UserWidget extends StatefulWidget {
  final firebase_auth.FirebaseAuth auth;
  final String? userId;
  final bool isProfileView;
  final Function()? onSignout;
  final FirebaseAnalytics analytics;
  final FirebaseAnalyticsObserver observer;
  final BrokerageUser? brokerageUser;
  final UserInfo? userInfo;
  final ScrollController? scrollController;
  final IBrokerageService? service;
  final FirestoreService? firestoreService;
  final BiometricService? biometricService;

  const UserWidget(this.auth,
      {super.key,
      required this.userId,
      this.isProfileView = false,
      this.onSignout,
      required this.analytics,
      required this.observer,
      required this.brokerageUser,
      this.userInfo,
      this.scrollController,
      this.firestoreService,
      this.biometricService,
      required this.service});

  @override
  State<UserWidget> createState() => _UserWidgetState();
}

class _UserWidgetState extends State<UserWidget> {
  late final FirestoreService _firestoreService;
  late final BiometricService _biometricService;
  late CollectionReference<User> usersCollection;
  late DocumentReference<User>? userDocumentReference;
  late Stream<DocumentSnapshot<User>>? userStream;
  late Future<SharedPreferences> futurePrefs;
  late UserRole selectedRole;
  bool _isLoading = false;
  bool isExpanded = false;
  bool _biometricAvailable = false;
  bool _biometricEnabled = false;
  PackageInfo? packageInfo;
  final GlobalKey _referralShareKey = GlobalKey();

  bool get isCurrentUserProfileView =>
      widget.isProfileView &&
      (widget.auth.currentUser == null ||
          widget.userId == null ||
          widget.auth.currentUser!.uid == widget.userId);

  void _onFeatureAccessChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void initState() {
    super.initState();
    FeatureAccessService.instance.addListener(_onFeatureAccessChanged);
    _firestoreService = widget.firestoreService ?? FirestoreService();
    _biometricService = widget.biometricService ?? BiometricService();
    _checkBiometrics();

    PackageInfo.fromPlatform().then((value) {
      if (mounted) {
        setState(() {
          packageInfo = value;
        });
      }
    });

    usersCollection = _firestoreService.userCollection;
    userDocumentReference = usersCollection.doc(widget.userId);
    userStream = userDocumentReference!.snapshots();
    futurePrefs = SharedPreferences.getInstance();
  }

  Future<void> _checkBiometrics() async {
    final available = await _biometricService.isBiometricAvailable();
    final enabled = await _biometricService.isBiometricEnabled();
    if (mounted) {
      setState(() {
        _biometricAvailable = available;
        _biometricEnabled = enabled;
      });
    }
  }

  @override
  void dispose() {
    FeatureAccessService.instance.removeListener(_onFeatureAccessChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // TODO: Migrate the user preferences to this FutureBuilder.
    // SharedPreferences prefs;
    // return FutureBuilder(
    //     future: futurePrefs,
    //     builder: (context, prefsSnapshot) {
    //       if (prefsSnapshot.hasData) {
    //         prefs = prefsSnapshot.data!;
    //         // newCameraEnabled = prefs.getBool('newCameraEnabled') ?? false;
    //         // final videoPref = prefs.getInt('videoPlayerChoice');
    //       }
    return StreamBuilder<firebase_auth.User?>(
        stream: widget.auth.authStateChanges(),
        builder: (context, snapshot) {
          return StreamBuilder(
              stream: userStream,
              builder: (context,
                  AsyncSnapshot<DocumentSnapshot<User>> userSnapshot) {
                User? user;
                if (userSnapshot.hasData && userSnapshot.data!.exists) {
                  user = userSnapshot.data!.data() as User;
                  selectedRole = user.role;
                }

                String? primaryProviderId = user?.providerId;
                final List<String> providerDisplayNames = [];

                if (isCurrentUserProfileView &&
                    widget.auth.currentUser != null) {
                  final currentFirebaseUser = widget.auth.currentUser!;
                  try {
                    if (currentFirebaseUser.isAnonymous) {
                      primaryProviderId ??= 'anonymous';
                      providerDisplayNames.add('Guest');
                    }
                  } catch (_) {}

                  try {
                    if (currentFirebaseUser.providerData.isNotEmpty) {
                      primaryProviderId ??=
                          currentFirebaseUser.providerData.first.providerId;
                      for (var p in currentFirebaseUser.providerData) {
                        final name = _getProviderDisplayName(p.providerId);
                        if (!providerDisplayNames.contains(name)) {
                          providerDisplayNames.add(name);
                        }
                      }
                    }
                  } catch (_) {}
                }

                if (providerDisplayNames.isEmpty) {
                  if (primaryProviderId != null &&
                      primaryProviderId.isNotEmpty) {
                    providerDisplayNames
                        .add(_getProviderDisplayName(primaryProviderId));
                  }
                }

                final isDemoMode =
                    widget.brokerageUser?.source == BrokerageSource.demo;

                final loginTypeDisplay = providerDisplayNames.isNotEmpty
                    ? providerDisplayNames.join(', ')
                    : 'Unknown';

                final loginName = user?.email ??
                    user?.phoneNumber ??
                    (isCurrentUserProfileView
                        ? (widget.auth.currentUser?.email ??
                            widget.auth.currentUser?.phoneNumber)
                        : null);
                final isEmail = loginName?.contains('@') ?? false;
                final loginLabel = isEmail ? 'Email' : 'Phone Number';

                // final groupsStream = queryGroups(
                //     getGroupCollectionReference(),
                //     owner: widget.userId,
                //     sort: 'dateUpdated',
                //     sortDescending: true);

                // final eventsStream = queryEvents(
                //     getEventCollectionReference(),
                //     owner: widget.userId);

                return Scaffold(
                    backgroundColor: Theme.of(context).colorScheme.surface,
                    body: CustomScrollView(
                        controller: widget.scrollController,
                        slivers: [
                          if (!widget.isProfileView) ...[
                            SliverAppBar(
                                floating: true,
                                snap: true,
                                pinned: false,
                                centerTitle: false,
                                title: const Text('User'),
                                actions: [
                                  IconButton(
                                      icon: isDemoMode
                                          ? const Icon(Icons.account_circle)
                                          : widget.auth.currentUser != null
                                              ? ((widget.auth.currentUser!
                                                              .photoURL ??
                                                          (widget.auth.currentUser!
                                                                      .uid ==
                                                                  widget.userId
                                                              ? user?.photoUrl
                                                              : null)) ==
                                                      null
                                                  ? const Icon(
                                                      Icons.account_circle)
                                                  : CircleAvatar(
                                                      maxRadius: 12,
                                                      backgroundImage:
                                                          CachedNetworkImageProvider((widget
                                                                  .auth
                                                                  .currentUser!
                                                                  .photoURL ??
                                                              user
                                                                  ?.photoUrl)!)))
                                              : const Icon(Icons
                                                  .account_circle_outlined),
                                      onPressed: () async {
                                        showProfile(
                                            context,
                                            widget.auth,
                                            _firestoreService,
                                            widget.analytics,
                                            widget.observer,
                                            widget.brokerageUser,
                                            widget.service);
                                      })
                                ]),
                          ],
                          if (userSnapshot.hasError) ...[
                            if (_isPermissionDenied(userSnapshot.error)) ...[
                              SliverFillRemaining(
                                hasScrollBody: false,
                                child: Center(
                                  child: SingleChildScrollView(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 32.0, vertical: 24.0),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.center,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(24),
                                          decoration: BoxDecoration(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .surfaceContainerHighest
                                                .withValues(alpha: 0.6),
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            Icons.lock_outline_rounded,
                                            size: 64,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary,
                                          ),
                                        ),
                                        const SizedBox(height: 24),
                                        Text(
                                          'This Profile is Private',
                                          style: Theme.of(context)
                                              .textTheme
                                              .headlineSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                              ),
                                          textAlign: TextAlign.center,
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          'This user has set their profile to private. Their activity, portfolio, and settings are not visible.',
                                          textAlign: TextAlign.center,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                                height: 1.4,
                                              ),
                                        ),
                                        const SizedBox(height: 28),
                                        FilledButton.tonalIcon(
                                          onPressed: () =>
                                              Navigator.of(context).maybePop(),
                                          icon: const Icon(Icons.arrow_back,
                                              size: 18),
                                          label: const Text('Go Back'),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ] else ...[
                              SliverToBoxAdapter(
                                child: Padding(
                                  padding: const EdgeInsets.all(24.0),
                                  child: Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.error_outline,
                                            size: 48,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .error),
                                        const SizedBox(height: 16),
                                        Text(
                                          'Unable to load profile',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                  fontWeight: FontWeight.bold),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          '${userSnapshot.error}',
                                          textAlign: TextAlign.center,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                          if (userSnapshot.connectionState ==
                              ConnectionState.waiting) ...[
                            const SliverToBoxAdapter(
                                child:
                                    Center(child: CircularProgressIndicator()))
                          ],
                          SliverToBoxAdapter(
                              child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12.0, vertical: 8.0),
                                  child: Card(
                                      elevation: 2,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: Column(
                                        children: [
                                          if (!isDemoMode &&
                                              user?.photoUrl != null) ...[
                                            Padding(
                                                padding:
                                                    const EdgeInsets.all(10),
                                                child: Center(
                                                    child: Hero(
                                                        tag: user != null &&
                                                                userDocumentReference !=
                                                                    null
                                                            ? 'user_${userDocumentReference!.id}'
                                                            : 'new',
                                                        child: Stack(
                                                          children: [
                                                            if (user != null &&
                                                                userDocumentReference !=
                                                                    null &&
                                                                user.photoUrl !=
                                                                    null) ...[
                                                              CircleAvatar(
                                                                maxRadius: 60,
                                                                backgroundImage:
                                                                    CachedNetworkImageProvider(
                                                                  user.photoUrl ??
                                                                      Constants
                                                                          .placeholderImage,
                                                                ),
                                                              ),

                                                              // CachedNetworkImage(imageUrl:
                                                              //     user.photoUrl!,
                                                              //     fit: BoxFit.fill),
                                                            ] else ...[
                                                              Container()
                                                            ],
                                                          ],
                                                        )))),
                                          ],
                                          if (user != null) ...[
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      vertical: 8.0),
                                              child: Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  InkWell(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    onTap: () {
                                                      UserFollowListDialog.show(
                                                        context,
                                                        userId:
                                                            widget.userId ?? '',
                                                        userName: user?.name ??
                                                            'Trader',
                                                        type: FollowListType
                                                            .followers,
                                                        firestoreService:
                                                            _firestoreService,
                                                        auth: widget.auth,
                                                        analytics:
                                                            widget.analytics,
                                                        observer:
                                                            widget.observer,
                                                        brokerageUser: widget
                                                            .brokerageUser,
                                                        service: widget.service,
                                                      );
                                                    },
                                                    child: Padding(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          horizontal: 16,
                                                          vertical: 6),
                                                      child: Column(
                                                        children: [
                                                          Text(
                                                            '${user.followersCount}',
                                                            style: const TextStyle(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                                fontSize: 16),
                                                          ),
                                                          const Text(
                                                              'Followers',
                                                              style: TextStyle(
                                                                  fontSize:
                                                                      12)),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                  Container(
                                                      width: 1,
                                                      height: 24,
                                                      color: Theme.of(context)
                                                          .dividerColor),
                                                  InkWell(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    onTap: () {
                                                      UserFollowListDialog.show(
                                                        context,
                                                        userId:
                                                            widget.userId ?? '',
                                                        userName: user?.name ??
                                                            'Trader',
                                                        type: FollowListType
                                                            .following,
                                                        firestoreService:
                                                            _firestoreService,
                                                        auth: widget.auth,
                                                        analytics:
                                                            widget.analytics,
                                                        observer:
                                                            widget.observer,
                                                        brokerageUser: widget
                                                            .brokerageUser,
                                                        service: widget.service,
                                                      );
                                                    },
                                                    child: Padding(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          horizontal: 16,
                                                          vertical: 6),
                                                      child: Column(
                                                        children: [
                                                          Text(
                                                            '${user.followingCount}',
                                                            style: const TextStyle(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                                fontSize: 16),
                                                          ),
                                                          const Text(
                                                              'Following',
                                                              style: TextStyle(
                                                                  fontSize:
                                                                      12)),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            if (!isCurrentUserProfileView &&
                                                widget.auth.currentUser !=
                                                    null &&
                                                widget.userId != null) ...[
                                              StreamBuilder<bool>(
                                                stream: _firestoreService
                                                    .isFollowingStream(
                                                        widget.auth.currentUser!
                                                            .uid,
                                                        widget.userId!),
                                                builder: (context, followSnap) {
                                                  final isFollowing =
                                                      followSnap.data ?? false;
                                                  return Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                            bottom: 12.0),
                                                    child: Row(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .center,
                                                      children: [
                                                        FilledButton.icon(
                                                          style: isFollowing
                                                              ? FilledButton
                                                                  .styleFrom(
                                                                  backgroundColor: Theme.of(
                                                                          context)
                                                                      .colorScheme
                                                                      .surfaceContainerHighest,
                                                                  foregroundColor: Theme.of(
                                                                          context)
                                                                      .colorScheme
                                                                      .onSurfaceVariant,
                                                                )
                                                              : FilledButton
                                                                  .styleFrom(),
                                                          onPressed: () async {
                                                            final currentUid =
                                                                widget
                                                                    .auth
                                                                    .currentUser!
                                                                    .uid;
                                                            final currentName = widget
                                                                    .auth
                                                                    .currentUser!
                                                                    .displayName ??
                                                                'Trader';
                                                            final currentPhoto =
                                                                widget
                                                                    .auth
                                                                    .currentUser!
                                                                    .photoURL;
                                                            final targetUserName =
                                                                user?.name ??
                                                                    'Trader';
                                                            final targetPhoto =
                                                                user?.photoUrl;
                                                            if (isFollowing) {
                                                              await _firestoreService
                                                                  .unfollowUser(
                                                                      currentUid,
                                                                      widget
                                                                          .userId!);
                                                            } else {
                                                              await _firestoreService
                                                                  .followUser(
                                                                currentUserId:
                                                                    currentUid,
                                                                currentUserName:
                                                                    currentName,
                                                                currentUserPhotoUrl:
                                                                    currentPhoto,
                                                                targetUserId:
                                                                    widget
                                                                        .userId!,
                                                                targetUserName:
                                                                    targetUserName,
                                                                targetUserPhotoUrl:
                                                                    targetPhoto,
                                                              );
                                                            }
                                                          },
                                                          icon: Icon(
                                                              isFollowing
                                                                  ? Icons.check
                                                                  : Icons
                                                                      .person_add,
                                                              size: 18),
                                                          label: Text(isFollowing
                                                              ? 'Following'
                                                              : 'Follow Portfolio'),
                                                        ),
                                                        if (isFollowing) ...[
                                                          const SizedBox(
                                                              width: 8),
                                                          StreamBuilder<
                                                              List<UserFollow>>(
                                                            stream: _firestoreService
                                                                .getFollowingStream(
                                                                    widget
                                                                        .auth
                                                                        .currentUser!
                                                                        .uid),
                                                            builder: (context,
                                                                followingListSnap) {
                                                              final myFollow =
                                                                  (followingListSnap
                                                                              .data ??
                                                                          [])
                                                                      .firstWhere(
                                                                (f) =>
                                                                    f.followingId ==
                                                                    widget
                                                                        .userId,
                                                                orElse: () =>
                                                                    UserFollow(
                                                                  id: '',
                                                                  followerId:
                                                                      '',
                                                                  followerName:
                                                                      '',
                                                                  followingId:
                                                                      '',
                                                                  followingName:
                                                                      '',
                                                                  createdAt:
                                                                      DateTime
                                                                          .now(),
                                                                  notificationsEnabled:
                                                                      true,
                                                                ),
                                                              );
                                                              final notifsEnabled =
                                                                  myFollow
                                                                      .notificationsEnabled;
                                                              return IconButton
                                                                  .filledTonal(
                                                                tooltip: notifsEnabled
                                                                    ? 'Trade notifications enabled'
                                                                    : 'Trade notifications muted',
                                                                icon: Icon(
                                                                  notifsEnabled
                                                                      ? Icons
                                                                          .notifications_active
                                                                      : Icons
                                                                          .notifications_off_outlined,
                                                                  size: 20,
                                                                ),
                                                                onPressed:
                                                                    () async {
                                                                  await _firestoreService
                                                                      .updateFollowNotification(
                                                                    widget
                                                                        .auth
                                                                        .currentUser!
                                                                        .uid,
                                                                    widget
                                                                        .userId!,
                                                                    !notifsEnabled,
                                                                  );
                                                                },
                                                              );
                                                            },
                                                          ),
                                                        ],
                                                      ],
                                                    ),
                                                  );
                                                },
                                              ),
                                            ],
                                            ExpansionTile(
                                              shape: const Border(),
                                              leading: (isDemoMode ||
                                                      user.photoUrl == null)
                                                  ? const Icon(
                                                      Icons.account_circle,
                                                      size: 32)
                                                  : null,
                                              title: Text(
                                                isDemoMode
                                                    ? 'Demo Account'
                                                    : (user.name ?? 'Profile'),
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium
                                                    ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.bold),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              subtitle: !isDemoMode &&
                                                      (isCurrentUserProfileView ||
                                                          userRole ==
                                                              UserRole.admin)
                                                  ? (user.email != null ||
                                                          user.phoneNumber !=
                                                              null ||
                                                          loginTypeDisplay !=
                                                              'Unknown')
                                                      ? Row(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          children: [
                                                            if (user.email !=
                                                                    null ||
                                                                user.phoneNumber !=
                                                                    null) ...[
                                                              Flexible(
                                                                child: Text(
                                                                  user.email ??
                                                                      user.phoneNumber ??
                                                                      '',
                                                                  overflow:
                                                                      TextOverflow
                                                                          .ellipsis,
                                                                ),
                                                              ),
                                                              if (loginTypeDisplay !=
                                                                  'Unknown') ...[
                                                                const SizedBox(
                                                                    width: 6),
                                                                _buildProviderIcon(
                                                                    primaryProviderId,
                                                                    size: 14),
                                                                const SizedBox(
                                                                    width: 4),
                                                                Text(
                                                                  loginTypeDisplay,
                                                                  style: Theme.of(
                                                                          context)
                                                                      .textTheme
                                                                      .bodySmall
                                                                      ?.copyWith(
                                                                        color: Theme.of(context)
                                                                            .colorScheme
                                                                            .outline,
                                                                      ),
                                                                ),
                                                              ],
                                                            ] else if (loginTypeDisplay !=
                                                                'Unknown') ...[
                                                              _buildProviderIcon(
                                                                  primaryProviderId,
                                                                  size: 14),
                                                              const SizedBox(
                                                                  width: 4),
                                                              Flexible(
                                                                child: Text(
                                                                  loginTypeDisplay,
                                                                  overflow:
                                                                      TextOverflow
                                                                          .ellipsis,
                                                                  style: Theme.of(
                                                                          context)
                                                                      .textTheme
                                                                      .bodySmall
                                                                      ?.copyWith(
                                                                        color: Theme.of(context)
                                                                            .colorScheme
                                                                            .outline,
                                                                      ),
                                                                ),
                                                              ),
                                                            ],
                                                          ],
                                                        )
                                                      : null
                                                  : (user.location != null &&
                                                          user.location!
                                                              .isNotEmpty
                                                      ? Text(user.location!)
                                                      : null),
                                              children: [
                                                ListTile(
                                                  leading: const Icon(
                                                      Icons.badge_outlined),
                                                  title: const Text(
                                                      'Display Name'),
                                                  subtitle: Text(
                                                      user.name ?? 'Not set'),
                                                  onTap:
                                                      isCurrentUserProfileView
                                                          ? () =>
                                                              _editDisplayName(
                                                                  context,
                                                                  user!)
                                                          : null,
                                                  trailing:
                                                      isCurrentUserProfileView
                                                          ? const Icon(
                                                              Icons.edit)
                                                          : null,
                                                ),
                                                if (userRole ==
                                                    UserRole.admin) ...[
                                                  ListTile(
                                                    leading: Icon(user.role ==
                                                            UserRole.user
                                                        ? Icons
                                                            .support_agent_outlined
                                                        : Icons
                                                            .verified_user_outlined),
                                                    title: const Text('Role'),
                                                    subtitle: Text(
                                                        user.role.enumValue()),
                                                    trailing: userRole ==
                                                            UserRole.admin
                                                        ? FilledButton.tonal(
                                                            style: FilledButton
                                                                .styleFrom(
                                                              padding:
                                                                  const EdgeInsets
                                                                      .symmetric(
                                                                      horizontal:
                                                                          12),
                                                              minimumSize:
                                                                  const Size(
                                                                      60, 32),
                                                            ),
                                                            onPressed: () async =>
                                                                showRoleSelection(
                                                                    context,
                                                                    user!),
                                                            child: const Text(
                                                                'Change'))
                                                        : null,
                                                  ),
                                                  ListTile(
                                                    leading: const Icon(Icons
                                                        .workspace_premium),
                                                    title: const Text(
                                                        'Subscription'),
                                                    subtitle: Text(
                                                      user.subscriptionExpiryDate !=
                                                              null
                                                          ? '${user.subscriptionStatus ?? "none"} (until ${user.subscriptionExpiryDate!.toLocal().toString().split(" ").first})'
                                                          : (user.subscriptionStatus ??
                                                              'none'),
                                                      style: const TextStyle(
                                                          fontSize: 14),
                                                    ),
                                                    trailing: userRole ==
                                                            UserRole.admin
                                                        ? TextButton(
                                                            onPressed: () async =>
                                                                showSubscriptionGrantSheet(
                                                                    context,
                                                                    user!),
                                                            child: const Text(
                                                                'Manage'))
                                                        : null,
                                                  ),
                                                ],
                                                if (isCurrentUserProfileView ||
                                                    userRole ==
                                                        UserRole.admin) ...[
                                                  if (loginName != null &&
                                                      loginName.isNotEmpty) ...[
                                                    ListTile(
                                                      leading: Icon(isEmail
                                                          ? Icons
                                                              .alternate_email
                                                          : Icons
                                                              .phone_outlined),
                                                      title: Text(loginLabel),
                                                      subtitle: Text(
                                                        loginName,
                                                        style: const TextStyle(
                                                            fontSize: 14),
                                                      ),
                                                      onTap: () {
                                                        Clipboard.setData(
                                                            ClipboardData(
                                                                text:
                                                                    loginName));
                                                        ScaffoldMessenger.of(
                                                                context)
                                                            .showSnackBar(
                                                          SnackBar(
                                                            content: Text(
                                                                '$loginLabel copied to clipboard'),
                                                            behavior:
                                                                SnackBarBehavior
                                                                    .floating,
                                                          ),
                                                        );
                                                      },
                                                    ),
                                                    if (user.phoneNumber !=
                                                            null &&
                                                        user.phoneNumber!
                                                            .isNotEmpty &&
                                                        loginName !=
                                                            user.phoneNumber)
                                                      ListTile(
                                                        leading: const Icon(Icons
                                                            .phone_outlined),
                                                        title: const Text(
                                                            'Phone Number'),
                                                        subtitle: Text(
                                                          user.phoneNumber!,
                                                          style:
                                                              const TextStyle(
                                                                  fontSize: 14),
                                                        ),
                                                        onTap: () {
                                                          final phone =
                                                              user?.phoneNumber;
                                                          if (phone != null) {
                                                            Clipboard.setData(
                                                                ClipboardData(
                                                                    text:
                                                                        phone));
                                                            ScaffoldMessenger
                                                                    .of(context)
                                                                .showSnackBar(
                                                              const SnackBar(
                                                                content: Text(
                                                                    'Phone number copied to clipboard'),
                                                                behavior:
                                                                    SnackBarBehavior
                                                                        .floating,
                                                              ),
                                                            );
                                                          }
                                                        },
                                                      ),
                                                  ],
                                                ],
                                                ListTile(
                                                  leading: _buildProviderIcon(
                                                      primaryProviderId,
                                                      size: 24),
                                                  title:
                                                      const Text('Login Type'),
                                                  subtitle: Text(
                                                    loginTypeDisplay,
                                                    style: const TextStyle(
                                                        fontSize: 14),
                                                  ),
                                                ),
                                                ListTile(
                                                  leading:
                                                      const Icon(Icons.login),
                                                  title:
                                                      const Text('Signed in'),
                                                  subtitle: Text(
                                                    user.dateUpdated != null
                                                        ? formatLongDateTime
                                                            .format(user
                                                                .dateUpdated!)
                                                        : '',
                                                    style: const TextStyle(
                                                        fontSize: 14),
                                                  ),
                                                ),
                                                ListTile(
                                                  leading: const Icon(
                                                      Icons.person_outline),
                                                  title:
                                                      const Text('Registered'),
                                                  subtitle: Text(
                                                    formatLongDateTime.format(
                                                        user.dateCreated),
                                                    style: const TextStyle(
                                                        fontSize: 14),
                                                  ),
                                                ),
                                                ListTile(
                                                    leading: const Icon(Icons
                                                        .devices_other_outlined),
                                                    title:
                                                        const Text('Devices'),
                                                    subtitle: Text(user.devices
                                                        .where((element) =>
                                                            element.model !=
                                                            null)
                                                        .map((e) => e.model)
                                                        .toSet()
                                                        .join(', ')),
                                                    trailing: userRole ==
                                                            UserRole.admin
                                                        ? FilledButton
                                                            .tonalIcon(
                                                                style: FilledButton
                                                                    .styleFrom(
                                                                  padding: const EdgeInsets
                                                                      .symmetric(
                                                                      horizontal:
                                                                          12),
                                                                  minimumSize:
                                                                      const Size(
                                                                          60,
                                                                          32),
                                                                ),
                                                                onPressed: () => showSmsConfirmationBeforeSend(
                                                                    context,
                                                                    user != null
                                                                        ? user
                                                                            .devices
                                                                            .where((element) => element.fcmToken != null)
                                                                            .map((e) => e.fcmToken)
                                                                            .toList()
                                                                        : [''],
                                                                    'Welcome to RealizeAlpha! Next up, link your brokerage account.'),
                                                                icon: const Icon(Icons.sms_outlined, size: 18),
                                                                label: const Text('Compose'))
                                                        : null),
                                                if (isCurrentUserProfileView &&
                                                    widget.auth.currentUser !=
                                                        null) ...[
                                                  ListTile(
                                                    leading: Icon(
                                                        Icons.logout_outlined,
                                                        color: Theme.of(context)
                                                            .colorScheme
                                                            .error),
                                                    title:
                                                        const Text('Sign out'),
                                                    trailing: _isLoading
                                                        ? Container(
                                                            width: 24,
                                                            height: 24,
                                                            padding:
                                                                const EdgeInsets
                                                                    .all(2.0),
                                                            child:
                                                                const CircularProgressIndicator(),
                                                          )
                                                        : null,
                                                    onTap: _isLoading
                                                        ? null
                                                        : () {
                                                            showDialog(
                                                              context: context,
                                                              builder:
                                                                  (BuildContext
                                                                      context) {
                                                                return AlertDialog(
                                                                  title: const Text(
                                                                      'Sign out?'),
                                                                  content:
                                                                      const Text(
                                                                          'Are you sure you want to sign out?'),
                                                                  actions: [
                                                                    TextButton(
                                                                      onPressed:
                                                                          () =>
                                                                              Navigator.pop(context),
                                                                      child: const Text(
                                                                          'Cancel'),
                                                                    ),
                                                                    FilledButton(
                                                                      onPressed:
                                                                          () {
                                                                        Navigator.pop(
                                                                            context);
                                                                        _signOut();
                                                                      },
                                                                      style: FilledButton
                                                                          .styleFrom(
                                                                        backgroundColor: Theme.of(context)
                                                                            .colorScheme
                                                                            .error,
                                                                        foregroundColor: Theme.of(context)
                                                                            .colorScheme
                                                                            .onError,
                                                                      ),
                                                                      child: const Text(
                                                                          'Sign out'),
                                                                    ),
                                                                  ],
                                                                );
                                                              },
                                                            );
                                                          },
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ],
                                        ],
                                      )))),
                          if (isCurrentUserProfileView) ...[
                            SliverToBoxAdapter(
                                child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12.0, vertical: 8.0),
                              child: Card(
                                  elevation: 2,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Column(
                                    children: [
                                      ListTile(
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                  horizontal: 20, vertical: 8),
                                          leading:
                                              const Icon(Icons.account_balance),
                                          title: Text(
                                            'Brokerage Accounts',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(
                                                    fontWeight:
                                                        FontWeight.bold),
                                          ),
                                          trailing: FilledButton.tonalIcon(
                                              style: FilledButton.styleFrom(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 12),
                                                minimumSize: const Size(60, 32),
                                              ),
                                              onPressed: () {
                                                Navigator.pop(context);
                                                final authUtil = AuthUtil(auth);
                                                authUtil.openLogin(
                                                    context,
                                                    _firestoreService,
                                                    widget.analytics,
                                                    widget.observer);
                                              },
                                              icon: const Icon(
                                                  Icons.person_add_outlined,
                                                  size: 18),
                                              label: const Text('Link'))),
                                      if (user != null) ...[
                                        for (var brokerageUser
                                            in user.brokerageUsers) ...[
                                          Builder(
                                            builder: (context) {
                                              final colorScheme =
                                                  Theme.of(context).colorScheme;
                                              final isActive = widget
                                                          .brokerageUser !=
                                                      null &&
                                                  widget.brokerageUser!
                                                          .userName ==
                                                      brokerageUser.userName &&
                                                  widget.brokerageUser!
                                                          .source ==
                                                      brokerageUser.source;
                                              final sourceLabel = brokerageUser
                                                  .source
                                                  .enumValue()
                                                  .capitalize();
                                              return Semantics(
                                                label:
                                                    '${brokerageUser.userName}, $sourceLabel, ${isActive ? 'active account' : 'inactive account'}',
                                                child: Padding(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 8,
                                                    vertical: 3,
                                                  ),
                                                  child: Material(
                                                    color: isActive
                                                        ? colorScheme
                                                            .primaryContainer
                                                            .withValues(
                                                            alpha: 0.25,
                                                          )
                                                        : Colors.transparent,
                                                    shape:
                                                        RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        12,
                                                      ),
                                                      side: BorderSide(
                                                        color: isActive
                                                            ? colorScheme
                                                                .primary
                                                                .withValues(
                                                                alpha: 0.55,
                                                              )
                                                            : Colors
                                                                .transparent,
                                                        width: 1.2,
                                                      ),
                                                    ),
                                                    clipBehavior:
                                                        Clip.antiAlias,
                                                    child: ExpansionTile(
                                                      shape: const Border(),
                                                      collapsedShape:
                                                          const Border(),
                                                      tilePadding:
                                                          const EdgeInsets
                                                              .symmetric(
                                                        horizontal: 12,
                                                        vertical: 2,
                                                      ),
                                                      leading: CircleAvatar(
                                                        backgroundColor: isActive
                                                            ? colorScheme
                                                                .primary
                                                            : colorScheme
                                                                .surfaceContainerHighest,
                                                        foregroundColor: isActive
                                                            ? colorScheme
                                                                .onPrimary
                                                            : colorScheme
                                                                .onSurfaceVariant,
                                                        child: isActive
                                                            ? const Icon(
                                                                Icons
                                                                    .check_rounded,
                                                                size: 20,
                                                              )
                                                            : Text(
                                                                brokerageUser
                                                                    .source
                                                                    .enumValue()
                                                                    .substring(
                                                                        0, 1)
                                                                    .toUpperCase(),
                                                                style:
                                                                    const TextStyle(
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                ),
                                                              ),
                                                      ),
                                                      title: Text(
                                                        brokerageUser.userName!,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        maxLines: 1,
                                                        style: TextStyle(
                                                          fontWeight: isActive
                                                              ? FontWeight.w700
                                                              : FontWeight.w500,
                                                        ),
                                                      ),
                                                      subtitle: Row(
                                                        children: [
                                                          Text(
                                                            sourceLabel,
                                                            style: TextStyle(
                                                              color: isActive
                                                                  ? colorScheme
                                                                      .onSurface
                                                                      .withValues(
                                                                      alpha:
                                                                          0.85,
                                                                    )
                                                                  : colorScheme
                                                                      .onSurfaceVariant,
                                                            ),
                                                          ),
                                                          if (isActive) ...[
                                                            const SizedBox(
                                                                width: 8),
                                                            Container(
                                                              padding:
                                                                  const EdgeInsets
                                                                      .symmetric(
                                                                horizontal: 7,
                                                                vertical: 2,
                                                              ),
                                                              decoration:
                                                                  BoxDecoration(
                                                                color: colorScheme
                                                                    .primaryContainer,
                                                                borderRadius:
                                                                    BorderRadius
                                                                        .circular(
                                                                  999,
                                                                ),
                                                              ),
                                                              child: Row(
                                                                mainAxisSize:
                                                                    MainAxisSize
                                                                        .min,
                                                                children: [
                                                                  Icon(
                                                                    Icons
                                                                        .check_circle_rounded,
                                                                    size: 11,
                                                                    color: colorScheme
                                                                        .onPrimaryContainer,
                                                                  ),
                                                                  const SizedBox(
                                                                    width: 3,
                                                                  ),
                                                                  Text(
                                                                    'Active',
                                                                    style:
                                                                        TextStyle(
                                                                      fontSize:
                                                                          10,
                                                                      color: colorScheme
                                                                          .onPrimaryContainer,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .bold,
                                                                    ),
                                                                  ),
                                                                ],
                                                              ),
                                                            ),
                                                          ],
                                                        ],
                                                      ),
                                                      trailing:
                                                          isCurrentUserProfileView &&
                                                                  !isActive
                                                              ? Row(
                                                                  mainAxisSize:
                                                                      MainAxisSize
                                                                          .min,
                                                                  children: [
                                                                    FilledButton.tonal(
                                                                        style: FilledButton.styleFrom(
                                                                          padding: const EdgeInsets
                                                                              .symmetric(
                                                                              horizontal: 12),
                                                                          minimumSize: const Size(
                                                                              60,
                                                                              32),
                                                                        ),
                                                                        onPressed: () async {
                                                                          var userStore = Provider.of<BrokerageUserStore>(
                                                                              context,
                                                                              listen: false);
                                                                          var userIndex = userStore.items.indexWhere((u) =>
                                                                              u.userName == brokerageUser.userName &&
                                                                              u.source == brokerageUser.source);
                                                                          if (userIndex !=
                                                                              -1) {
                                                                            final confirmed =
                                                                                await confirmLiveBrokerageSwitch(context, brokerageUser);
                                                                            if (!confirmed ||
                                                                                !context.mounted) {
                                                                              return;
                                                                            }
                                                                            final accountStore =
                                                                                Provider.of<AccountStore>(context, listen: false);
                                                                            accountStore.removeAll();
                                                                            accountStore.clearSelection();
                                                                            Provider.of<PortfolioStore>(context, listen: false).removeAll();
                                                                            Provider.of<PortfolioHistoricalsStore>(context, listen: false).removeAll();
                                                                            Provider.of<ForexHoldingStore>(context, listen: false).removeAll();
                                                                            Provider.of<OptionPositionStore>(context, listen: false).removeAll();
                                                                            Provider.of<InstrumentPositionStore>(context, listen: false).removeAll();
                                                                            try {
                                                                              Provider.of<FuturesPositionStore>(context, listen: false).removeAll();
                                                                            } catch (_) {}

                                                                            userStore.setAggregateAllAccounts(false);
                                                                            userStore.setCurrentUserIndex(userIndex);
                                                                            await userStore.save();
                                                                            if (context.mounted) {
                                                                              Navigator.pop(context); // close the user widget
                                                                            }
                                                                          }
                                                                        },
                                                                        child: const Text('Switch')),
                                                                    const SizedBox(
                                                                        width:
                                                                            8),
                                                                    const Icon(Icons
                                                                        .expand_more)
                                                                  ],
                                                                )
                                                              : null,
                                                      children: [
                                                        if (brokerageUser
                                                                    .source ==
                                                                BrokerageSource
                                                                    .paper &&
                                                            isCurrentUserProfileView) ...[
                                                          Consumer<
                                                              PaperTradingStore>(
                                                            builder: (context,
                                                                paperStore, _) {
                                                              final posCount = paperStore
                                                                      .positions
                                                                      .length +
                                                                  paperStore
                                                                      .optionPositions
                                                                      .length +
                                                                  paperStore
                                                                      .futuresPositions
                                                                      .length;
                                                              return ListTile(
                                                                leading: Icon(
                                                                  Icons
                                                                      .restart_alt,
                                                                  color: Theme.of(
                                                                          context)
                                                                      .colorScheme
                                                                      .error,
                                                                ),
                                                                title: const Text(
                                                                    'Paper Account'),
                                                                subtitle: Text(
                                                                  'Cash: ${NumberFormat.simpleCurrency().format(paperStore.cashBalance)} • $posCount open position${posCount == 1 ? '' : 's'}',
                                                                ),
                                                                trailing:
                                                                    OutlinedButton
                                                                        .icon(
                                                                  key: const ValueKey(
                                                                      'resetPaperAccountButton'),
                                                                  icon:
                                                                      const Icon(
                                                                    Icons
                                                                        .restart_alt,
                                                                    size: 16,
                                                                  ),
                                                                  label: const Text(
                                                                      'Reset'),
                                                                  style: OutlinedButton
                                                                      .styleFrom(
                                                                    foregroundColor: Theme.of(
                                                                            context)
                                                                        .colorScheme
                                                                        .error,
                                                                    side:
                                                                        BorderSide(
                                                                      color: Theme.of(
                                                                              context)
                                                                          .colorScheme
                                                                          .error,
                                                                    ),
                                                                  ),
                                                                  onPressed: () =>
                                                                      showResetPaperAccountDialog(
                                                                    context,
                                                                    store:
                                                                        paperStore,
                                                                  ),
                                                                ),
                                                              );
                                                            },
                                                          ),
                                                        ] else if (brokerageUser
                                                                .userInfo !=
                                                            null) ...[
                                                          Padding(
                                                            padding:
                                                                const EdgeInsets
                                                                    .all(8.0),
                                                            child:
                                                                UserInfoWidget(
                                                              user: brokerageUser
                                                                  .userInfo!,
                                                              brokerageUser:
                                                                  brokerageUser,
                                                              firestoreService:
                                                                  _firestoreService,
                                                              service: widget
                                                                  .service,
                                                              analytics: widget
                                                                  .analytics,
                                                              observer: widget
                                                                  .observer,
                                                            ),
                                                          )
                                                        ] else if (isCurrentUserProfileView &&
                                                            widget.userInfo !=
                                                                null) ...[
                                                          Padding(
                                                            padding:
                                                                const EdgeInsets
                                                                    .all(8.0),
                                                            child:
                                                                UserInfoWidget(
                                                              user: widget
                                                                  .userInfo!,
                                                              brokerageUser:
                                                                  brokerageUser,
                                                              firestoreService:
                                                                  _firestoreService,
                                                              service: widget
                                                                  .service,
                                                              analytics: widget
                                                                  .analytics,
                                                              observer: widget
                                                                  .observer,
                                                            ),
                                                          )
                                                        ] else ...[
                                                          Padding(
                                                            padding:
                                                                const EdgeInsets
                                                                    .all(16.0),
                                                            child: Text(
                                                                'No user info available.'),
                                                          )
                                                        ]
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        ]
                                      ]
                                    ],
                                  )),
                            )),
                            // const SliverToBoxAdapter(child: SizedBox(height: 20.0)),

                            // SliverToBoxAdapter(
                            //     child: ListTile(
                            //         leading: const Icon(Icons.devices_other_outlined),
                            //         title: const Text('Devices'),
                            //         subtitle: Text(user != null
                            //             ? user.devices
                            //                 .where((element) => element.model != null)
                            //                 .map((e) => e.model)
                            //                 .toSet()
                            //                 .join(', ')
                            //             : ''),
                            //         trailing: userRole == UserRole.admin
                            //             ? TextButton.icon(
                            //                 onPressed: () =>
                            //                     showSmsConfirmationBeforeSend(
                            //                         context,
                            //                         user != null
                            //                             ? user.devices
                            //                                 .where((element) =>
                            //                                     element.fcmToken !=
                            //                                     null)
                            //                                 .map((e) => e.fcmToken)
                            //                                 .toList()
                            //                             : [''],
                            //                         'Your personalized SwingSauce video from our PGA teaching professional is now available.'),
                            //                 icon: const Icon(Icons.sms_outlined),
                            //                 label: const Text('Compose'))
                            //             : null)),
                            if (isCurrentUserProfileView) ...[
                              SliverToBoxAdapter(
                                  child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12.0, vertical: 8.0),
                                child: Card(
                                  elevation: 2,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Column(
                                    children: [
                                      ListTile(
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                  horizontal: 20, vertical: 8),
                                          leading: const Icon(Icons.settings),
                                          title: Text(
                                            'App Settings',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(
                                                    fontWeight:
                                                        FontWeight.bold),
                                          )),
                                      if (user != null &&
                                          widget.brokerageUser != null) ...[
                                        SwitchListTile(
                                          title: const Text(
                                            "Refresh Market Data",
                                          ),
                                          subtitle: const Text(
                                              "Stream live prices & sync balances"),
                                          value: widget
                                              .brokerageUser!.refreshEnabled,
                                          onChanged: (bool value) async {
                                            setState(() {
                                              user!.refreshQuotes = value;
                                            });
                                            widget.brokerageUser!
                                                .refreshEnabled = value;
                                            await saveBrokerageUser(context);
                                            _onSettingsChanged(user: user);
                                          },
                                          secondary: CircleAvatar(
                                            backgroundColor: Theme.of(context)
                                                .colorScheme
                                                .surfaceContainerHighest,
                                            foregroundColor: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                            child: const Icon(Icons.refresh),
                                          ),
                                        ),
                                      ],
                                      if (widget.brokerageUser != null)
                                        ExpansionTile(
                                          shape: const Border(),
                                          leading: CircleAvatar(
                                            backgroundColor: Theme.of(context)
                                                .colorScheme
                                                .surfaceContainerHighest,
                                            foregroundColor: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                            child: const Icon(Icons.tune),
                                          ),
                                          title: const Text('Display Settings'),
                                          children: [
                                            SizedBox(
                                              height: 250,
                                              child: MoreMenuBottomSheet(
                                                widget.brokerageUser!,
                                                analytics: widget.analytics,
                                                observer: widget.observer,
                                                onSettingsChanged: (settings) =>
                                                    debugPrint(
                                                        jsonEncode(settings)),
                                                physics:
                                                    const NeverScrollableScrollPhysics(),
                                                showStockSettings: true,
                                                showOptionsSettings: true,
                                                showCryptoSettings: true,
                                              ),
                                            )
                                          ],
                                        ),
                                    ],
                                  ),
                                ),
                              )),
                              SliverToBoxAdapter(
                                child: Builder(
                                  builder: (context) {
                                    final featureCategories = <Widget?>[
                                      // -------------------------------------------------------------
                                      // 1. TRADING & AUTOMATION
                                      // -------------------------------------------------------------
                                      _buildFeatureCategory(
                                        context,
                                        title: 'Trading & Automation',
                                        icon: Icons.auto_graph,
                                        tiles: [
                                          // Automated Trading
                                          _buildFeatureTile(
                                            context,
                                            icon: Icons.auto_graph,
                                            title: 'Automated Trading',
                                            subtitle: const Text(
                                                'Configure automated trading settings'),
                                            requiresLogin: true,
                                            requiresUserDoc: true,
                                            requiresBrokerage: true,
                                            featureBundle:
                                                FeatureBundle.automatedTrading,
                                            userRole: userRole,
                                            supportedSources: const {
                                              BrokerageSource.robinhood,
                                              BrokerageSource.schwab,
                                              BrokerageSource.demo,
                                              BrokerageSource.paper,
                                            },
                                            user: user,
                                            onTap: () async {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      AgenticTradingSettingsWidget(
                                                    user: user!,
                                                    userDocRef:
                                                        userDocumentReference!,
                                                    service: widget.service,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                          _buildFeatureTile(
                                            context,
                                            icon: Icons.smart_toy_outlined,
                                            title: 'Futures Auto-Trading',
                                            subtitle: const Text(
                                                'Configure futures automated trading settings'),
                                            requiresLogin: true,
                                            requiresUserDoc: true,
                                            requiresBrokerage: true,
                                            featureBundle:
                                                FeatureBundle.automatedTrading,
                                            userRole: userRole,
                                            supportedSources: const {
                                              BrokerageSource.robinhood,
                                              BrokerageSource.schwab,
                                              BrokerageSource.demo,
                                              BrokerageSource.paper,
                                            },
                                            user: user,
                                            onTap: () async {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      FuturesTradingSettingsWidget(
                                                    user: user!,
                                                    userDocRef:
                                                        userDocumentReference!,
                                                    service: widget.service,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                          // Backtesting Interface
                                          _buildFeatureTile(
                                            context,
                                            icon: Icons.history_outlined,
                                            title: 'Backtesting',
                                            subtitle: const Text(
                                                'Test strategies on historical data'),
                                            requiresLogin: true,
                                            requiresUserDoc: true,
                                            requiresBrokerage: true,
                                            featureBundle:
                                                FeatureBundle.backtesting,
                                            userRole: userRole,
                                            user: user,
                                            onTap: () async {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      BacktestingWidget(
                                                    user: user,
                                                    userDocRef:
                                                        userDocumentReference,
                                                    brokerageUser:
                                                        widget.brokerageUser,
                                                    service: widget.service,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                          // Automated DRIP with Threshold
                                          _buildFeatureTile(
                                            context,
                                            icon: Icons.autorenew_outlined,
                                            title:
                                                'Automated DRIP with Threshold',
                                            subtitle: Text(
                                              user?.automatedDripConfig
                                                          ?.enabled ==
                                                      true
                                                  ? 'Active • ${user?.automatedDripConfig?.instrumentRules.length ?? 0} Custom Rules'
                                                  : 'Disabled • Reinvest dividends on price dips',
                                            ),
                                            requiresLogin: true,
                                            requiresUserDoc: true,
                                            requiresBrokerage: true,
                                            featureBundle:
                                                FeatureBundle.accountTools,
                                            userRole: userRole,
                                            supportedSources: const {
                                              BrokerageSource.robinhood,
                                              BrokerageSource.schwab,
                                              BrokerageSource.demo,
                                            },
                                            user: user,
                                            onTap: () async {
                                              await Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      AutomatedDripSettingsWidget(
                                                    user: user,
                                                    firestoreService:
                                                        _firestoreService,
                                                    brokerageUser:
                                                        widget.brokerageUser,
                                                    brokerageService:
                                                        widget.service,
                                                  ),
                                                ),
                                              );
                                              setState(() {});
                                            },
                                          ),
                                        ],
                                      ),

                                      // -------------------------------------------------------------
                                      // 2. RISK & MARGIN SAFEGUARDS
                                      // -------------------------------------------------------------
                                      _buildFeatureCategory(
                                        context,
                                        title: 'Risk & Margin Safeguards',
                                        icon: Icons.security_outlined,
                                        tiles: [
                                          // Risk Circuit Breakers
                                          _buildFeatureTile(
                                            context,
                                            icon: Icons.shield_outlined,
                                            title:
                                                'Risk Circuit Breakers & Tilt Guardrails',
                                            subtitle: Text(
                                              user?.riskCircuitBreakerConfig
                                                          ?.isExecutionBlocked ==
                                                      true
                                                  ? 'Active (Trading Suspended)'
                                                  : user?.riskCircuitBreakerConfig
                                                              ?.enabled ==
                                                          true
                                                      ? 'Guarded & Active'
                                                      : 'Configure account safety thresholds',
                                            ),
                                            requiresLogin: true,
                                            requiresUserDoc: true,
                                            featureBundle:
                                                FeatureBundle.riskGuardrails,
                                            userRole: userRole,
                                            user: user,
                                            onTap: () async {
                                              await Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      RiskCircuitBreakerSettingsWidget(
                                                    user: user,
                                                    firestoreService:
                                                        _firestoreService,
                                                  ),
                                                ),
                                              );
                                              setState(() {});
                                            },
                                          ),
                                          // Margin Health & Collateral
                                          _buildFeatureTile(
                                            context,
                                            icon: Icons.speed,
                                            title: 'Margin Health & Collateral',
                                            subtitle: const Text(
                                                'Margin buffer, buying power & collateral holds'),
                                            requiresBrokerage: true,
                                            featureBundle:
                                                FeatureBundle.accountTools,
                                            userRole: userRole,
                                            supportedSources: const {
                                              BrokerageSource.robinhood,
                                              BrokerageSource.schwab,
                                              BrokerageSource.demo,
                                            },
                                            user: user,
                                            onTap: () async {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      MarginHealthWidget(
                                                    brokerageUser:
                                                        widget.brokerageUser!,
                                                    service: widget.service!,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                          // Day Trade & PDT Monitor
                                          _buildFeatureTile(
                                            context,
                                            icon: Icons.shield_outlined,
                                            title: 'Day Trade & PDT Monitor',
                                            subtitle: const Text(
                                                'Rolling 5-day counter & FINRA Rule 4210 protection'),
                                            requiresBrokerage: true,
                                            featureBundle:
                                                FeatureBundle.accountTools,
                                            userRole: userRole,
                                            supportedSources: const {
                                              BrokerageSource.robinhood,
                                              BrokerageSource.schwab,
                                              BrokerageSource.demo,
                                            },
                                            user: user,
                                            onTap: () async {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      DayTradeMonitorWidget(
                                                    brokerageUser:
                                                        widget.brokerageUser!,
                                                    service: widget.service!,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        ],
                                      ),

                                      // -------------------------------------------------------------
                                      // 3. ALERTS & NOTIFICATIONS
                                      // -------------------------------------------------------------
                                      _buildFeatureCategory(
                                        context,
                                        title: 'Alerts & Notifications',
                                        icon:
                                            Icons.notifications_active_outlined,
                                        tiles: [
                                          // Trade Signal Notification Settings
                                          _buildFeatureTile(
                                            context,
                                            icon: Icons.notifications_outlined,
                                            title: 'Trade Signal Notifications',
                                            subtitle: const Text(
                                                'Configure push notifications for trade signals'),
                                            requiresLogin: true,
                                            requiresUserDoc: true,
                                            user: user,
                                            onTap: () async {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      TradeSignalNotificationSettingsWidget(
                                                    user: user!,
                                                    userDocRef:
                                                        userDocumentReference!,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                          // Widgets & Live Activities
                                          _buildFeatureTile(
                                            context,
                                            icon: Icons.widgets_outlined,
                                            title: 'Widgets & Live Activities',
                                            subtitle: const Text(
                                                'Privacy mode, snooze & active Lock Screen sessions'),
                                            user: user,
                                            onTap: () async {
                                              final showBalances =
                                                  Provider.of<AccountStore>(
                                                context,
                                                listen: false,
                                              ).showBalances;
                                              await WidgetsLiveActivitiesSettingsSheet
                                                  .show(
                                                context,
                                                showBalances: showBalances,
                                              );
                                            },
                                          ),
                                          // Custom Alerts
                                          _buildFeatureTile(
                                            context,
                                            icon: Icons.add_alert_outlined,
                                            title: 'Custom Alerts',
                                            subtitle: const Text(
                                                'Manage price, volume, and volatility alerts'),
                                            requiresLogin: true,
                                            requiresUserDoc: true,
                                            requiresBrokerage: true,
                                            user: user,
                                            onTap: () async {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      const CustomAlertsWidget(),
                                                ),
                                              );
                                            },
                                          ),
                                          // Notification Center
                                          _buildFeatureTile(
                                            context,
                                            icon: Icons.inbox_outlined,
                                            title: 'Notification Center',
                                            subtitle: const Text(
                                                'Robinhood announcements, market notices & inbox'),
                                            requiresBrokerage: true,
                                            supportedSources: const {
                                              BrokerageSource.robinhood,
                                              BrokerageSource.demo,
                                            },
                                            user: user,
                                            onTap: () async {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      NotificationCenterWidget(
                                                    brokerageUser:
                                                        widget.brokerageUser!,
                                                    service: widget.service!,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        ],
                                      ),

                                      // -------------------------------------------------------------
                                      // 4. BANKING & DOCUMENTS
                                      // -------------------------------------------------------------
                                      _buildFeatureCategory(
                                        context,
                                        title: 'Banking & Documents',
                                        icon: Icons.account_balance_outlined,
                                        tiles: [
                                          // Banking & Transfers
                                          _buildFeatureTile(
                                            context,
                                            icon: Icons.account_balance,
                                            title: 'Banking & Transfers',
                                            subtitle: const Text(
                                                'Manage deposits, withdrawals & linked bank accounts'),
                                            requiresBrokerage: true,
                                            featureBundle:
                                                FeatureBundle.accountTools,
                                            userRole: userRole,
                                            supportedSources: const {
                                              BrokerageSource.robinhood,
                                              BrokerageSource.demo,
                                            },
                                            user: user,
                                            onTap: () async {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      BankingWidget(
                                                    brokerageUser:
                                                        widget.brokerageUser!,
                                                    service: widget.service!,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                          // Tax Documents & Statements
                                          _buildFeatureTile(
                                            context,
                                            icon: Icons.receipt_long,
                                            title: 'Tax Documents & Statements',
                                            subtitle: const Text(
                                                'Download Form 1099, monthly statements & ADR fees'),
                                            requiresBrokerage: true,
                                            featureBundle:
                                                FeatureBundle.accountTools,
                                            userRole: userRole,
                                            supportedSources: const {
                                              BrokerageSource.robinhood,
                                              BrokerageSource.demo,
                                            },
                                            user: user,
                                            onTap: () async {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      TaxDocumentsWidget(
                                                    brokerageUser:
                                                        widget.brokerageUser!,
                                                    service: widget.service!,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                          // Corporate Actions & Stock Splits
                                          _buildFeatureTile(
                                            context,
                                            icon: Icons.call_split,
                                            title: 'Corporate Actions & Splits',
                                            subtitle: const Text(
                                                'Stock split adjustments, cash-in-lieu & ratios'),
                                            requiresBrokerage: true,
                                            featureBundle:
                                                FeatureBundle.accountTools,
                                            userRole: userRole,
                                            supportedSources: const {
                                              BrokerageSource.robinhood,
                                              BrokerageSource.demo,
                                            },
                                            user: user,
                                            onTap: () async {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      CorporateActionsWidget(
                                                    brokerageUser:
                                                        widget.brokerageUser!,
                                                    service: widget.service!,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                          // Stock Lending & Cash Sweeps
                                          _buildFeatureTile(
                                            context,
                                            icon: Icons.currency_exchange,
                                            title:
                                                'Stock Lending & Cash Sweeps',
                                            subtitle: const Text(
                                                'Earn yield on loaned shares & FDIC cash sweeps'),
                                            requiresBrokerage: true,
                                            featureBundle:
                                                FeatureBundle.accountTools,
                                            userRole: userRole,
                                            supportedSources: const {
                                              BrokerageSource.robinhood,
                                              BrokerageSource.demo,
                                            },
                                            user: user,
                                            onTap: () async {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      StockLoanWidget(
                                                    brokerageUser:
                                                        widget.brokerageUser!,
                                                    service: widget.service!,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                          // Retirement & IRA
                                          _buildFeatureTile(
                                            context,
                                            icon: Icons.savings_outlined,
                                            title: 'Retirement & IRA',
                                            subtitle: const Text(
                                                'IRA contributions, Robinhood match & IRS limits'),
                                            requiresBrokerage: true,
                                            featureBundle:
                                                FeatureBundle.accountTools,
                                            userRole: userRole,
                                            supportedSources: const {
                                              BrokerageSource.robinhood,
                                              BrokerageSource.demo,
                                            },
                                            user: user,
                                            onTap: () async {
                                              final accountStore =
                                                  Provider.of<AccountStore>(
                                                      context,
                                                      listen: false);
                                              var currentAccount =
                                                  accountStore.selectedAccount;
                                              if (currentAccount == null ||
                                                  !currentAccount
                                                      .isRetirement) {
                                                final iraAccount = accountStore
                                                    .items
                                                    .where(
                                                        (a) => a.isRetirement)
                                                    .firstOrNull;
                                                if (iraAccount != null) {
                                                  currentAccount = iraAccount;
                                                }
                                              }
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      RetirementWidget(
                                                    brokerageUser:
                                                        widget.brokerageUser!,
                                                    service: widget.service!,
                                                    account: currentAccount,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        ],
                                      ),

                                      // -------------------------------------------------------------
                                      // 5. COMMUNITY & SOCIAL
                                      // -------------------------------------------------------------
                                      _buildFeatureCategory(
                                        context,
                                        title: 'Community & Social',
                                        icon: Icons.groups_outlined,
                                        tiles: [
                                          // Portfolio & Social Privacy
                                          _buildFeatureTile(
                                            context,
                                            icon: Icons.privacy_tip_outlined,
                                            title: 'Portfolio & Social Privacy',
                                            subtitle: Text(
                                              user?.portfolioPrivacy
                                                          ?.isPublic ==
                                                      true
                                                  ? 'Public Portfolio'
                                                  : 'Private Portfolio',
                                            ),
                                            requiresLogin: true,
                                            requiresUserDoc: true,
                                            featureBundle:
                                                FeatureBundle.socialCopy,
                                            userRole: userRole,
                                            user: user,
                                            onTap: () async {
                                              final currentPrivacy = user
                                                      ?.portfolioPrivacy ??
                                                  const PortfolioPrivacySettings();
                                              final updated =
                                                  await PortfolioPrivacyBottomSheet
                                                      .show(
                                                context,
                                                userId: widget.userId ?? '',
                                                currentSettings: currentPrivacy,
                                                firestoreService:
                                                    _firestoreService,
                                              );
                                              if (updated != null && mounted) {
                                                setState(() {
                                                  user?.portfolioPrivacy =
                                                      updated;
                                                });
                                              }
                                            },
                                          ),
                                          // Share & Referrals
                                          _buildFeatureTile(
                                            context,
                                            key: _referralShareKey,
                                            icon: Icons.share_outlined,
                                            title: 'Share & Referrals',
                                            subtitle: const Text(
                                                'Invite friends and track your referral code'),
                                            requiresLogin: true,
                                            user: user,
                                            onTap: () async {
                                              if (widget.auth.currentUser !=
                                                  null) {
                                                final refCode = widget
                                                    .auth.currentUser!.uid;
                                                final url =
                                                    'https://realizealpha.web.app/?ref=$refCode';
                                                final shareText =
                                                    'Join me on RealizeAlpha for advanced trading insights! Use my link: $url';

                                                final RenderBox? renderBox =
                                                    _referralShareKey
                                                            .currentContext
                                                            ?.findRenderObject()
                                                        as RenderBox?;
                                                Rect? sharePositionOrigin;
                                                if (renderBox != null &&
                                                    renderBox.size.width > 0 &&
                                                    renderBox.size.height > 0) {
                                                  final size = renderBox.size;
                                                  final offset =
                                                      renderBox.localToGlobal(
                                                          Offset.zero);
                                                  sharePositionOrigin =
                                                      Rect.fromLTWH(
                                                    offset.dx,
                                                    offset.dy,
                                                    size.width,
                                                    size.height,
                                                  );
                                                }

                                                SharePlus.instance.share(
                                                  ShareParams(
                                                    text: shareText,
                                                    sharePositionOrigin:
                                                        sharePositionOrigin,
                                                  ),
                                                );
                                              }
                                            },
                                          ),
                                        ],
                                      ),

                                      // -------------------------------------------------------------
                                      // 6. LABS & INTEGRATIONS
                                      // -------------------------------------------------------------
                                      _buildFeatureCategory(
                                        context,
                                        title: 'Labs & Integrations',
                                        icon: Icons.science_outlined,
                                        tiles: [
                                          // Beta Labs (Experimental Features)
                                          _buildFeatureTile(
                                            context,
                                            icon: Icons.science_outlined,
                                            title: 'Beta Labs',
                                            subtitle: const Text(
                                                'Opt in to experimental features & trading tools'),
                                            user: user,
                                            userRole: userRole,
                                            onTap: () async {
                                              await Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      BetaLabsWidget(
                                                    userRole: userRole,
                                                    user: user,
                                                    userDocRef:
                                                        userDocumentReference,
                                                    service: widget.service,
                                                  ),
                                                ),
                                              );
                                              if (mounted) setState(() {});
                                            },
                                          ),
                                          // Connected Agents & Apps
                                          _buildFeatureTile(
                                            context,
                                            icon: Icons.extension_outlined,
                                            title: 'Connected Agents & Apps',
                                            subtitle: const Text(
                                                'Manage OAuth tokens, trading agents & app access'),
                                            requiresBrokerage: true,
                                            featureBundle:
                                                FeatureBundle.accountTools,
                                            userRole: userRole,
                                            supportedSources: const {
                                              BrokerageSource.robinhood,
                                              BrokerageSource.demo,
                                            },
                                            user: user,
                                            onTap: () async {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      ConnectedAgentsWidget(
                                                    brokerageUser:
                                                        widget.brokerageUser!,
                                                    service: widget.service!,
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                        ],
                                      ),
                                    ].whereType<Widget>().toList();

                                    return Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12.0, vertical: 8.0),
                                      child: Card(
                                        elevation: 2,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(16),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            ListTile(
                                              contentPadding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 20,
                                                      vertical: 8),
                                              leading: const Icon(Icons.stars),
                                              title: Text(
                                                'Features',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium
                                                    ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.bold),
                                              ),
                                              subtitle: const Text(
                                                'Trading tools, account operations & risk safeguards',
                                              ),
                                            ),
                                            const Divider(height: 1),
                                            for (int i = 0;
                                                i < featureCategories.length;
                                                i++) ...[
                                              featureCategories[i],
                                              if (i <
                                                  featureCategories.length - 1)
                                                const Divider(
                                                    height: 1,
                                                    indent: 16,
                                                    endIndent: 16),
                                            ],
                                            const SizedBox(height: 8),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              )
                            ],
                          ],
                          if (isCurrentUserProfileView) ...[
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12.0, vertical: 8.0),
                                child: Card(
                                  elevation: 2,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Column(
                                    children: [
                                      ListTile(
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                                horizontal: 20, vertical: 8),
                                        leading: const Icon(Icons.security),
                                        title: Text(
                                          'Security',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                  fontWeight: FontWeight.bold),
                                        ),
                                        subtitle: const Text(
                                          '2FA, hardware key storage & biometrics',
                                        ),
                                      ),
                                      if (auth.currentUser != null &&
                                          !auth.currentUser!.isAnonymous)
                                        ListTile(
                                          leading: CircleAvatar(
                                            backgroundColor: Theme.of(context)
                                                .colorScheme
                                                .surfaceContainerHighest,
                                            foregroundColor: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                            child: const Icon(
                                                Icons.verified_user_outlined),
                                          ),
                                          title: const Text(
                                              'Two-Factor Authentication'),
                                          subtitle: const Text(
                                              'TOTP, SMS backup, recovery codes & trusted devices'),
                                          trailing:
                                              const Icon(Icons.chevron_right),
                                          onTap: () {
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (context) =>
                                                    const TwoFactorAuthWidget(),
                                              ),
                                            );
                                          },
                                        ),
                                      ListTile(
                                        leading: CircleAvatar(
                                          backgroundColor: Theme.of(context)
                                              .colorScheme
                                              .surfaceContainerHighest,
                                          foregroundColor: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                          child: const Icon(
                                              Icons.enhanced_encryption),
                                        ),
                                        title: const Text(
                                            'Hardware-Backed Key Storage'),
                                        subtitle: const Text(
                                            'Verify Secure Enclave / Android Keystore integrity'),
                                        trailing:
                                            const Icon(Icons.chevron_right),
                                        onTap: () async {
                                          const verifier =
                                              HardwareSecurityVerifier();
                                          final status = await verifier.inspect(
                                            storage: PlatformSecureTokenStorage
                                                .forBackgroundBrokerage(),
                                          );
                                          if (!context.mounted) return;
                                          await showDialog<void>(
                                            context: context,
                                            builder: (dialogContext) =>
                                                AlertDialog(
                                              title: const Text(
                                                  'Hardware Key Storage'),
                                              content: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    'Backend: ${status.storageBackend}',
                                                  ),
                                                  const SizedBox(height: 6),
                                                  Text(
                                                    'Security Tier: ${status.summaryLabel}',
                                                  ),
                                                  const SizedBox(height: 6),
                                                  Text(
                                                    'Hardware-Backed: ${status.hardwareBacked ? "Yes" : "No (Software Fallback)"}',
                                                  ),
                                                  const SizedBox(height: 6),
                                                  Text(
                                                    'Round-Trip Canary: ${status.integrityVerified ? "Verified" : "Failed"}',
                                                  ),
                                                ],
                                              ),
                                              actions: [
                                                FilledButton(
                                                  onPressed: () => Navigator.of(
                                                          dialogContext)
                                                      .pop(),
                                                  child: const Text('Close'),
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                      ),
                                      if (_biometricAvailable)
                                        SwitchListTile(
                                          secondary: CircleAvatar(
                                            backgroundColor: Theme.of(context)
                                                .colorScheme
                                                .surfaceContainerHighest,
                                            foregroundColor: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                            child:
                                                const Icon(Icons.fingerprint),
                                          ),
                                          title: const Text(
                                              'Biometric Authentication'),
                                          subtitle: const Text(
                                              'Use FaceID/TouchID to access app'),
                                          value: _biometricEnabled,
                                          onChanged: (value) async {
                                            if (value) {
                                              final authenticated =
                                                  await _biometricService
                                                      .authenticate();
                                              if (authenticated) {
                                                await _biometricService
                                                    .setBiometricEnabled(true);
                                                setState(() {
                                                  _biometricEnabled = true;
                                                });
                                              }
                                            } else {
                                              await _biometricService
                                                  .setBiometricEnabled(false);
                                              setState(() {
                                                _biometricEnabled = false;
                                              });
                                            }
                                          },
                                        ),
                                      const SizedBox(height: 8),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12.0, vertical: 8.0),
                                child: Card(
                                  elevation: 2,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: ListTile(
                                    key: const Key(
                                        'user_widget_report_bug_tile'),
                                    contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 20, vertical: 8),
                                    leading: CircleAvatar(
                                      backgroundColor: Theme.of(context)
                                          .colorScheme
                                          .surfaceContainerHighest,
                                      foregroundColor: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                      child:
                                          const Icon(Icons.feedback_outlined),
                                    ),
                                    title: Text(
                                      'Feedback & Support',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                              fontWeight: FontWeight.bold),
                                    ),
                                    subtitle: const Text(
                                      'Report a bug or request a feature',
                                    ),
                                    trailing: const Icon(Icons.chevron_right),
                                    onTap: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              const GithubFeedbackWidget(
                                            initialType: FeedbackType.bug,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ),
                          ],
                          if (userRole == UserRole.admin &&
                              isCurrentUserProfileView &&
                              !isDemoMode) ...[
                            SliverToBoxAdapter(
                                child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12.0, vertical: 8.0),
                              child: Card(
                                elevation: 2,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Column(
                                  children: [
                                    ListTile(
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                                horizontal: 20, vertical: 8),
                                        leading: const Icon(
                                            Icons.admin_panel_settings),
                                        title: Text(
                                          'Admin',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                  fontWeight: FontWeight.bold),
                                        )),
                                    ListTile(
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                              horizontal: 20, vertical: 8),
                                      leading: CircleAvatar(
                                        backgroundColor: Theme.of(context)
                                            .colorScheme
                                            .tertiaryContainer,
                                        foregroundColor: Theme.of(context)
                                            .colorScheme
                                            .onTertiaryContainer,
                                        child: const Icon(Icons.person_search),
                                      ),
                                      title: const Text('Users'),
                                      trailing: const Icon(Icons.chevron_right),
                                      onTap: () {
                                        if (widget.brokerageUser != null &&
                                            widget.service != null) {
                                          Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                  builder:
                                                      (BuildContext context) =>
                                                          UsersWidget(
                                                            widget.auth,
                                                            widget.service!,
                                                            analytics: widget
                                                                .analytics,
                                                            observer:
                                                                widget.observer,
                                                            brokerageUser: widget
                                                                .brokerageUser!,
                                                            user: user,
                                                            userDocRef:
                                                                userDocumentReference,
                                                            isAdminView: true,
                                                          )));
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            )),
                          ],
                          if (!isCurrentUserProfileView && user != null) ...[
                            _buildPublicPortfolioView(context, user),
                          ],
                          if (packageInfo != null) ...[
                            SliverToBoxAdapter(
                                child: Container(
                              padding: const EdgeInsets.all(16.0),
                              child: Center(
                                child: Text(
                                  '${packageInfo!.appName} v${packageInfo!.version}',
                                  style: const TextStyle(fontSize: 12.0),
                                ),
                              ),
                            ))
                          ],
                          const SliverToBoxAdapter(
                              child: SizedBox(height: 40.0)),
                        ]));
              });
        });
    // });
  }

  Widget _buildPublicPortfolioView(BuildContext context, User targetUser) {
    final privacy =
        targetUser.portfolioPrivacy ?? const PortfolioPrivacySettings();
    final theme = Theme.of(context);

    if (!privacy.isPublic) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
          child: Card(
            elevation: 2,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(32.0),
              child: Column(
                children: [
                  Icon(Icons.lock_outline,
                      size: 48, color: theme.disabledColor),
                  const SizedBox(height: 16),
                  Text(
                    'This Portfolio is Private',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${targetUser.name ?? "This trader"} has chosen to keep their holdings and trade history private.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: theme.disabledColor),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return SliverList(
      delegate: SliverChildListDelegate([
        // Verified Track Record
        StreamBuilder<QuerySnapshot<VerifiedTrackRecord>>(
          stream: _firestoreService.verifiedTrackRecordCollection
              .where('userId', isEqualTo: widget.userId)
              .limit(1)
              .snapshots(),
          builder: (context, snap) {
            if (snap.hasData && snap.data!.docs.isNotEmpty) {
              final record = snap.data!.docs.first.data();
              return _buildVerifiedTrackRecordCard(context, record);
            }
            return const SizedBox();
          },
        ),

        // Holdings section
        if (privacy.showHoldings && userDocumentReference != null) ...[
          _buildPublicHoldingsCard(context, targetUser, privacy),
        ],

        // Recent trade activity
        if (privacy.showTrades && userDocumentReference != null) ...[
          _buildPublicRecentTradesCard(context, targetUser, privacy),
        ],
      ]),
    );
  }

  Widget _buildVerifiedTrackRecordCard(
      BuildContext context, VerifiedTrackRecord record) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.verified, color: Colors.blue[600], size: 24),
                  const SizedBox(width: 8),
                  Text(
                    'Verified Brokerage Track Record',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _statItem(
                    'Total Return',
                    '${record.verifiedReturnPercent >= 0 ? "+" : ""}${record.verifiedReturnPercent.toStringAsFixed(1)}%',
                    isPositive: record.verifiedReturnPercent >= 0,
                  ),
                  _statItem(
                    'Win Rate',
                    '${record.verifiedWinRate.toStringAsFixed(1)}%',
                  ),
                  _statItem(
                    'Sharpe',
                    record.sharpeRatio.toStringAsFixed(2),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statItem(String label, String value, {bool? isPositive}) {
    Color? valueColor;
    if (isPositive != null) {
      valueColor = isPositive ? Colors.green : Colors.red;
    }
    return Column(
      children: [
        Text(value,
            style: TextStyle(
                fontWeight: FontWeight.bold, fontSize: 16, color: valueColor)),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }

  Widget _buildPublicHoldingsCard(
      BuildContext context, User targetUser, PortfolioPrivacySettings privacy) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.pie_chart_outline),
                  const SizedBox(width: 8),
                  Text(
                    'Portfolio Holdings',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  if (!privacy.showTradeAmounts)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text('Values Masked',
                          style: TextStyle(fontSize: 10)),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: userDocumentReference!
                    .collection(
                        _firestoreService.instrumentPositionCollectionName)
                    .snapshots(),
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(
                        child: Padding(
                      padding: EdgeInsets.all(8.0),
                      child: CircularProgressIndicator(),
                    ));
                  }
                  final docs = snap.data?.docs ?? [];
                  if (docs.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.all(8.0),
                      child: Text('No open stock positions visible.'),
                    );
                  }
                  return ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final data = docs[i].data();
                      final symbol = data['symbol'] ?? docs[i].id;
                      final quantity =
                          (data['quantity'] as num?)?.toDouble() ?? 0.0;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          radius: 16,
                          child: Text(
                            symbol.isNotEmpty ? symbol[0] : '?',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        title: Text(symbol,
                            style:
                                const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(privacy.showTradeAmounts
                            ? '$quantity shares'
                            : '*** shares'),
                        trailing: Text(
                          privacy.showTradeAmounts
                              ? '\$${((data['average_buy_price'] as num?)?.toDouble() ?? 0.0).toStringAsFixed(2)}'
                              : '\$***',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      );
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPublicRecentTradesCard(
      BuildContext context, User targetUser, PortfolioPrivacySettings privacy) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.history_outlined),
                  const SizedBox(width: 8),
                  Text(
                    'Recent Trades',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              StreamBuilder<List<InstrumentOrder>>(
                stream: userDocumentReference!
                    .collection(_firestoreService.instrumentOrderCollectionName)
                    .orderBy('created_at', descending: true)
                    .limit(10)
                    .snapshots()
                    .map((snap) => snap.docs
                        .map((d) => InstrumentOrder.fromJson(d.data()))
                        .toList()),
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(
                        child: Padding(
                      padding: EdgeInsets.all(8.0),
                      child: CircularProgressIndicator(),
                    ));
                  }
                  final orders = snap.data ?? [];
                  if (orders.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.all(8.0),
                      child: Text('No recent trade transactions visible.'),
                    );
                  }
                  return ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: orders.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final order = orders[i];
                      final isBuy = order.side.toLowerCase() == 'buy';
                      final symbol = order.instrumentObj?.symbol ?? 'Trade';
                      final dateStr = order.createdAt != null
                          ? formatLocalDateTime(order.createdAt!)
                          : '';
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          radius: 16,
                          backgroundColor: (isBuy ? Colors.green : Colors.red)
                              .withValues(alpha: 0.15),
                          child: Icon(
                            isBuy ? Icons.arrow_downward : Icons.arrow_upward,
                            size: 16,
                            color: isBuy ? Colors.green : Colors.red,
                          ),
                        ),
                        title: Text(
                          '$symbol ${order.side.toUpperCase()}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(dateStr),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              privacy.showTradeAmounts
                                  ? (order.cumulativeQuantity != null
                                      ? '${order.cumulativeQuantity!.toStringAsFixed(0)} shs'
                                      : '')
                                  : '*** shs',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            if (widget.brokerageUser != null &&
                                widget.service != null) ...[
                              const SizedBox(width: 8),
                              FilledButton.tonal(
                                style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 2),
                                  minimumSize: const Size(50, 28),
                                ),
                                onPressed: () {
                                  showCopyTradeDialog(
                                    context: context,
                                    brokerageService: widget.service!,
                                    currentUser: widget.brokerageUser!,
                                    instrumentOrder: order,
                                  );
                                },
                                child: const Text('Copy',
                                    style: TextStyle(fontSize: 11)),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> saveBrokerageUser(BuildContext context) async {
    if (widget.brokerageUser == null) return;
    var userStore = Provider.of<BrokerageUserStore>(context, listen: false);
    userStore.addOrUpdate(widget.brokerageUser!);
    await userStore.save();
  }

  String _brokerLabel(BrokerageSource source) {
    switch (source) {
      case BrokerageSource.robinhood:
        return 'Robinhood';
      case BrokerageSource.schwab:
        return 'Charles Schwab';
      case BrokerageSource.fidelity:
        return 'Fidelity';
      case BrokerageSource.plaid:
        return 'Plaid';
      case BrokerageSource.demo:
        return 'Demo Account';
      case BrokerageSource.paper:
        return 'Paper Trading';
      case BrokerageSource.public:
        return 'Public.com';
    }
  }

  Widget? _buildFeatureCategory(
    BuildContext context, {
    required String title,
    IconData? icon,
    required List<Widget?> tiles,
  }) {
    final visibleTiles = tiles.whereType<Widget>().toList();
    if (visibleTiles.isEmpty) {
      return null;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildFeatureCategoryHeader(
          context,
          title,
          icon: icon,
        ),
        ...visibleTiles,
      ],
    );
  }

  Widget? _buildFeatureTile(
    BuildContext context, {
    Key? key,
    required IconData icon,
    required String title,
    required Widget subtitle,
    required Future<void> Function() onTap,
    bool requiresLogin = false,
    bool requiresUserDoc = false,
    bool requiresBrokerage = false,
    Set<BrokerageSource>? supportedSources,
    bool hideUnsupported = true,
    FeatureBundle? featureBundle,
    UserRole? userRole,
    User? user,
  }) {
    final theme = Theme.of(context);
    final isBundleAllowed = featureBundle == null ||
        FeatureAccessService.instance
            .isFeatureEnabled(featureBundle, userRole: userRole, user: user);
    if (!isBundleAllowed) {
      return null;
    }

    final isLoginSatisfied = requiresUserDoc
        ? (widget.auth.currentUser != null && user != null)
        : requiresLogin
            ? (widget.auth.currentUser != null)
            : true;
    final isBrokerageSatisfied = !requiresBrokerage ||
        (widget.brokerageUser != null && widget.service != null);
    final isSourceSupported = supportedSources == null ||
        widget.brokerageUser == null ||
        supportedSources.contains(widget.brokerageUser!.source);

    if (hideUnsupported && !isSourceSupported) {
      return null;
    }

    final isEnabled =
        isLoginSatisfied && isBrokerageSatisfied && isSourceSupported;

    String? disabledReason;
    String? badgeText;

    if (!isLoginSatisfied) {
      disabledReason = 'Requires account login';
    } else if (!isBrokerageSatisfied) {
      disabledReason = 'Requires linked brokerage account';
      badgeText = 'Brokerage Required';
    } else if (!isSourceSupported) {
      final brokerName = _brokerLabel(widget.brokerageUser!.source);
      disabledReason = 'Not supported by $brokerName';
    } else if (featureBundle != null) {
      final mode = FeatureAccessService.instance.getRolloutMode(featureBundle);
      if (mode == FeatureRolloutMode.betaOptIn) {
        badgeText = 'Beta';
      }
    }

    final Widget effectiveSubtitle = (!isEnabled && disabledReason != null)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              subtitle,
              const SizedBox(height: 2),
              Text(
                disabledReason,
                style: TextStyle(
                  fontSize: 11,
                  color: theme.colorScheme.error.withValues(alpha: 0.8),
                ),
              ),
            ],
          )
        : subtitle;

    return ListTile(
      key: key,
      leading: CircleAvatar(
        backgroundColor: isEnabled
            ? theme.colorScheme.secondaryContainer
            : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        foregroundColor: isEnabled
            ? theme.colorScheme.onSecondaryContainer
            : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
        child: Icon(icon),
      ),
      title: Text(
        title,
        style: isEnabled
            ? null
            : TextStyle(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
      ),
      subtitle: effectiveSubtitle,
      trailing: isEnabled
          ? const Icon(Icons.chevron_right)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (badgeText != null) ...[
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: theme.colorScheme.outline.withValues(alpha: 0.3),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      badgeText,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                Icon(
                  Icons.lock_outline,
                  size: 16,
                  color: theme.colorScheme.outline,
                ),
              ],
            ),
      onTap: () async {
        if (!isEnabled) {
          String message;
          if (!isLoginSatisfied) {
            message = 'Please sign in to your account to use $title.';
          } else if (!isBrokerageSatisfied) {
            message = 'Please link a brokerage account to use $title.';
          } else {
            final brokerName = _brokerLabel(widget.brokerageUser!.source);
            message = '$title is not supported by $brokerName.';
          }
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(message),
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }
        await onTap();
      },
    );
  }

  Widget _buildFeatureCategoryHeader(
    BuildContext context,
    String title, {
    IconData? icon,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 15,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 8),
          ],
          Text(
            title.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.bold,
              letterSpacing: 1.1,
              color: theme.colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _onSettingsChanged({User? user, bool persistUser = true}) async {
    if (persistUser && user != null) {
      await _firestoreService.updateUser(userDocumentReference!, user);
    }
  }

  Future<void> showRoleSelection(BuildContext context, User user) async {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: false,
      useSafeArea: false,
      showDragHandle: true,
      builder: (BuildContext context) {
        return StatefulBuilder(
            builder: (BuildContext context, StateSetter state) {
          return GestureDetector(
              onTap: () {
                FocusScope.of(context).requestFocus(FocusNode());
              },
              child: Scaffold(
                  // appBar: AppBar(
                  //     leading: const CloseButton(),
                  //     title: const Text('Change Role')),
                  body: Column(
                    children: [
                      const SizedBox(
                        height: 20.0,
                      ),
                      Expanded(
                          child: RadioGroup<UserRole>(
                        groupValue: selectedRole,
                        onChanged: (val) {
                          if (val != null) {
                            state(() {
                              selectedRole = val;
                            });
                          }
                        },
                        child: ListView(
                          scrollDirection: Axis.vertical,
                          shrinkWrap: true,
                          children: const [
                            RadioListTile(
                              title: Text('User'),
                              value: UserRole.user,
                            ),
                            RadioListTile(
                              title: Text('Admin'),
                              value: UserRole.admin,
                            ),
                          ],
                        ),
                      ))
                    ],
                  ),
                  persistentFooterButtons: [
                    FilledButton.tonalIcon(
                        icon: _isLoading
                            ? Container(
                                width: 24,
                                height: 24,
                                padding: const EdgeInsets.all(2.0),
                                child: const CircularProgressIndicator(
                                    // color: Colors.white,
                                    // strokeWidth: 3,
                                    ),
                              )
                            : const Icon(Icons.verified_user_outlined),
                        label: const Text('Change Role'),
                        onPressed: () async {
                          state(() {
                            _isLoading = true;
                          });
                          // Make this call to cloud function
                          // https://changeuserrole-2rbii4cnha-uc.a.run.app/?uid=XowQesHcrZO5J7ej54GrEzGiMNA2&role=pro
                          HttpsCallable callable = FirebaseFunctions.instance
                              .httpsCallable('changeUserRole');
                          final resp = await callable.call(<String, dynamic>{
                            'uid': userDocumentReference!.id,
                            'role': selectedRole.enumValue()
                          });
                          debugPrint("result: ${resp.data}");
                          var snackbarText = 'Role updated.';
                          if (resp.data != 'Not authorized.') {
                            user.role = selectedRole;
                            await _firestoreService.updateUser(
                                userDocumentReference!, user);
                          } else {
                            snackbarText = resp.data;
                          }
                          state(() {
                            _isLoading = false;
                          });
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                content: Text(snackbarText),
                                behavior: SnackBarBehavior.floating));
                            Navigator.pop(context);
                          }
                        })
                  ],
                  persistentFooterAlignment: AlignmentDirectional.center));
        });
      },
    );
  }

  Future<void> showSubscriptionGrantSheet(
      BuildContext parentContext, User targetUser) async {
    var selectedStatus = targetUser.subscriptionStatus ?? 'active';
    if (!const ['active', 'trial', 'none', 'expired']
        .contains(selectedStatus)) {
      selectedStatus = 'active';
    }
    var selectedDays = 365;
    await showModalBottomSheet<void>(
      context: parentContext,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
            builder: (BuildContext context, StateSetter state) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('Grant Subscription'),
            ),
            body: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RadioGroup<String>(
                    groupValue: selectedStatus,
                    onChanged: (String? value) {
                      if (value != null) {
                        state(() {
                          selectedStatus = value;
                        });
                      }
                    },
                    child: const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        RadioListTile(
                          title: Text('Active (Pro)'),
                          value: 'active',
                        ),
                        RadioListTile(
                          title: Text('Trial (Pro)'),
                          value: 'trial',
                        ),
                        RadioListTile(
                          title: Text('None'),
                          value: 'none',
                        ),
                        RadioListTile(
                          title: Text('Expired'),
                          value: 'expired',
                        ),
                      ],
                    ),
                  ),
                  if (selectedStatus == 'active' ||
                      selectedStatus == 'trial') ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text('Duration:'),
                          for (final days in [30, 90, 365, 3650])
                            ChoiceChip(
                              label: Text(days == 3650 ? '10y' : '${days}d'),
                              selected: selectedDays == days,
                              onSelected: (_) {
                                state(() {
                                  selectedDays = days;
                                });
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            persistentFooterButtons: [
              FilledButton.tonalIcon(
                icon: _isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.workspace_premium),
                label: const Text('Apply Subscription'),
                onPressed: _isLoading
                    ? null
                    : () async {
                        if (userDocumentReference == null) return;
                        state(() {
                          _isLoading = true;
                        });
                        String message = 'Subscription updated.';
                        try {
                          await widget.auth.currentUser?.getIdToken(true);
                          final callable = FirebaseFunctions.instance
                              .httpsCallable('grantUserSubscription');
                          final resp = await callable.call(<String, dynamic>{
                            'uid': userDocumentReference!.id,
                            'subscriptionStatus': selectedStatus,
                            if (selectedStatus == 'active' ||
                                selectedStatus == 'trial')
                              'durationDays': selectedDays,
                          });
                          final data = resp.data as Map<dynamic, dynamic>?;
                          final expiryMs =
                              (data?['subscriptionExpiryDateMs'] as num?)
                                  ?.toInt();
                          targetUser.subscriptionStatus = selectedStatus;
                          targetUser.subscriptionExpiryDate = expiryMs != null
                              ? DateTime.fromMillisecondsSinceEpoch(expiryMs)
                              : null;
                        } catch (e) {
                          message = 'Failed to update subscription: $e';
                        } finally {
                          state(() {
                            _isLoading = false;
                          });
                        }
                        if (sheetContext.mounted) {
                          Navigator.pop(sheetContext);
                        }
                        if (parentContext.mounted) {
                          ScaffoldMessenger.of(parentContext).showSnackBar(
                            SnackBar(
                              content: Text(message),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      },
              ),
            ],
            persistentFooterAlignment: AlignmentDirectional.center,
          );
        });
      },
    );
  }

  Future<void> showSmsConfirmationBeforeSend(
      BuildContext context, List<String?> tokens, String messageBody) async {
    final TextEditingController smsBodyController = TextEditingController();
    smsBodyController.text = messageBody;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (BuildContext context) {
        return StatefulBuilder(
            builder: (BuildContext context, StateSetter state) {
          return GestureDetector(
              onTap: () {
                FocusScope.of(context).requestFocus(FocusNode());
              },
              child: Scaffold(
                  resizeToAvoidBottomInset: true,
                  // appBar: AppBar(
                  //     leading: const CloseButton(),
                  //     title: const Text('Send Push Notification')),
                  body: Padding(
                    // padding: MediaQuery.of(context).viewInsets,
                    // EdgeInsets.only(
                    // bottom: MediaQuery.of(context).viewInsets.bottom),
                    padding: const EdgeInsets.all(10.0),
                    child: Column(
                      children: [
                        const SizedBox(
                          height: 20.0,
                        ),
                        TextFormField(
                          controller: smsBodyController,
                          maxLines: null,
                          autofocus: true,
                          decoration: InputDecoration(
                            hintText: 'Message must not be empty.',
                            labelText: 'Text Message',
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(15)),
                          ),
                          validator: (String? value) {
                            if (value == null || value.isEmpty) {
                              return 'Message is required to send SMS';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(
                          height: 20.0,
                        ),
                        FilledButton.tonalIcon(
                            icon: _isLoading
                                ? Container(
                                    width: 24,
                                    height: 24,
                                    padding: const EdgeInsets.all(2.0),
                                    child: const CircularProgressIndicator(
                                        // color: Colors.white,
                                        // strokeWidth: 3,
                                        ),
                                  )
                                : const Icon(Icons.send_outlined),
                            label: const Text('Send Message'),
                            onPressed: () async {
                              state(
                                () {
                                  _isLoading = true;
                                },
                              );
                              HttpsCallableResult<dynamic> resp =
                                  await FirebaseService().sendPushNotification(
                                      tokens, smsBodyController.text);
                              state(
                                () {
                                  _isLoading = false;
                                },
                              );
                              // final value = await sendToTwilio(toNumber, smsBodyController.text);
                              // debugPrint('swndToTwilio value = $value');
                              // smsStatus = value;
                              if (context.mounted) {
                                Navigator.pop(context);
                                ScaffoldMessenger.of(context)
                                    .showSnackBar(SnackBar(
                                  content:
                                      // resp.data['responses'][0]['success'] as bool ?
                                      Text(
                                          'Push notification sent. success: ${resp.data['successCount'].toString()} failure: ${resp.data['failureCount'].toString()}'),
                                  // : const Text(
                                  //     'Failed to send push notification.'),
                                  behavior: SnackBarBehavior.floating,
                                ));
                              }
                            }),
                      ],
                    ),
                  )));
        });
      },
    );
  }

  Future<void> _editDisplayName(BuildContext context, User user) async {
    final TextEditingController nameController =
        TextEditingController(text: user.name);
    return showDialog<void>(
      context: context,
      barrierDismissible: false, // user must tap button!
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Edit Display Name'),
          content: SingleChildScrollView(
            child: ListBody(
              children: <Widget>[
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: 'Display Name'),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              child: const Text('Cancel'),
              onPressed: () {
                Navigator.of(context).pop();
              },
            ),
            TextButton(
              child: const Text('Save'),
              onPressed: () async {
                final newName = nameController.text;
                if (newName.isNotEmpty) {
                  // Update Firestore
                  user.name = newName;
                  user.nameLower = newName.toLowerCase();
                  await _firestoreService.updateUser(
                      userDocumentReference!, user);

                  // Update Firebase Auth
                  await widget.auth.currentUser?.updateDisplayName(newName);
                }
                if (context.mounted) {
                  Navigator.of(context).pop();
                }
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _signOut() async {
    setState(() {
      _isLoading = true;
    });
    try {
      final brokerageUserStore =
          Provider.of<BrokerageUserStore>(context, listen: false);
      await brokerageUserStore.removeAll();
      await brokerageUserStore.save();
      await deleteMcpTokens(secureStorage: PlatformSecureTokenStorage());
    } catch (_) {
      debugPrint('Could not securely clear brokerage credentials.');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not securely clear brokerage credentials.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        setState(() {
          _isLoading = false;
        });
      }
      return;
    }
    await widget.auth.signOut();
    try {
      // await GoogleSignIn().signOut();
      await GoogleSignIn.instance.signOut();
    } catch (e) {
      debugPrint('Google sign-out failed: $e');
    }
    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
    if (widget.onSignout != null) {
      widget.onSignout!();
    }
  }

  bool _isPermissionDenied(dynamic error) {
    if (error == null) return false;
    if (error is FirebaseException && error.code == 'permission-denied') {
      return true;
    }
    final errStr = error.toString().toLowerCase();
    return errStr.contains('permission-denied') ||
        errStr.contains('permission_denied');
  }

  String _getProviderDisplayName(String? providerId) {
    switch (providerId?.toLowerCase()) {
      case 'apple.com':
        return 'Apple';
      case 'google.com':
        return 'Google';
      case 'password':
        return 'Email & Password';
      case 'phone':
        return 'Phone';
      case 'anonymous':
        return 'Guest';
      default:
        if (providerId == null || providerId.isEmpty) return 'Unknown';
        final clean = providerId.replaceAll('.com', '');
        return clean.capitalize();
    }
  }

  Widget _buildProviderIcon(String? providerId,
      {double size = 20, Color? color}) {
    switch (providerId?.toLowerCase()) {
      case 'apple.com':
        return Icon(Icons.apple, size: size, color: color);
      case 'google.com':
        return FaIcon(FontAwesomeIcons.google,
            size: size, color: color ?? Colors.red);
      case 'password':
        return Icon(Icons.email_outlined, size: size, color: color);
      case 'phone':
        return Icon(Icons.phone_outlined, size: size, color: color);
      case 'anonymous':
        return Icon(Icons.person_outline, size: size, color: color);
      default:
        return Icon(Icons.verified_user_outlined, size: size, color: color);
    }
  }
}
