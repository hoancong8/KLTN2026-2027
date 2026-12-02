import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kltn2026_2027/app/consts/app_log.dart';
import 'package:kltn2026_2027/app/consts/app_router.dart';
import 'package:kltn2026_2027/app/consts/app_theme.dart';

import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:kltn2026_2027/app/provider/localization_provider.dart';
import 'package:kltn2026_2027/app/l10n_gen/app_localizations.dart';
import 'consts/app_config.dart';
import 'provider.dart';
import 'provider/reputation_provider.dart';
import 'services/push_notification_service.dart';
import 'services/realtime_hub_service.dart';
import 'services/reputation_notification_coordinator.dart';
import 'theme/theme.dart';
import '../ui/screen/club/club_management_vm/club_join_requests_vm.dart';
import '../ui/screen/club/club_management_vm/club_members_vm.dart';
import '../ui/screen/club/club_vm/club_context_vm.dart';
import '../ui/screen/club/session_vm/club_sessions_vm.dart';
import '../ui/screen/club/session_vm/session_detail_vm.dart';
import '../ui/screen/home/tab/dashboard/dashboard_vm/dashboard_vm.dart';
import '../ui/screen/home/tab/report/report_vm/report_vm.dart';
import '../ui/screen/notification/notification_vm/notification_vm.dart';

class MyApp extends ConsumerStatefulWidget {
  final String initialRoute;
  const MyApp({super.key, required this.initialRoute});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> with WidgetsBindingObserver {
  bool _isInit = false;
  late final GoRouter _router;
  final _reputationNotices = ReputationNotificationCoordinator();
  ReputationNotice? _pendingNotice;
  String? _pendingMonthlyUpgradePath;
  StreamSubscription<Map<String, dynamic>>? _reputationSubscription;
  StreamSubscription<void>? _reconnectionSubscription;
  DateTime? _lastReputationRefresh;
  Timer? _reputationRefreshTimer;

  @override
  void initState() {
    super.initState();
    _router = generateAppRouter(widget.initialRoute);
    _router.routeInformationProvider.addListener(_openPendingReputationNotice);
    _router.routeInformationProvider.addListener(_openPendingMonthlyUpgrade);
    WidgetsBinding.instance.addObserver(this);
    final hub = RealtimeHubService.instance;
    _reputationSubscription = hub.onReputation.listen(_receiveReputationNotice);
    _reconnectionSubscription = hub.onReconnected.listen((_) {
      _refreshReputation();
      if (mounted && ref.read(authTokenProvider) != null) {
        unawaited(ref.read(clubContextViewModelProvider.notifier).refreshMyClubs());
      }
    });
    ref.listenManual(authTokenProvider, (before, after) {
      if (before?.userId != after?.userId) {
        _reputationNotices.reset();
        _reputationRefreshTimer?.cancel();
        _lastReputationRefresh = null;
        if (before != null) _pendingNotice = null;
        if (before != null) _pendingMonthlyUpgradePath = null;
      }
      if (after == null) {
        unawaited(hub.stop());
      } else {
        unawaited(hub.start());
        _openPendingReputationNotice();
        _openPendingMonthlyUpgrade();
      }
    }, fireImmediately: true);
    _initApp();
  }

  Future<void> _initApp() async {
    await _initializeLocalization();
    if (!mounted) return;
    PushNotificationService.instance.initForegroundHandler(
      onReputationNotification: _receiveReputationNotice,
      onNotificationReceived: _syncStateFromPushNotification,
    );
    if (!mounted) return;
    setState(() => _isInit = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        PushNotificationService.instance.initSessionNotificationNavigation(
          _router,
          onReputationOpened: _openReputationNotice,
          onMonthlyUpgradeOpened: _openMonthlyUpgrade,
          onSessionNotificationOpened: _syncStateFromPushNotification,
        );
      }
    });
  }

  void _syncStateFromPushNotification(Map<String, dynamic> data) {
    if (!mounted || ref.read(authTokenProvider) == null) return;
    ref.read(notificationViewModelProvider.notifier).refresh();
    unawaited(ref.read(clubContextViewModelProvider.notifier).refreshMyClubs());

    final rawSessionId = data['sessionId'] ?? data['SessionId'];
    final refType = (data['referenceType'] ?? data['ReferenceType'])?.toString().toUpperCase() ?? '';
    final refId = (data['referenceId'] ?? data['ReferenceId'])?.toString() ?? '';
    final sessionId = (rawSessionId != null && rawSessionId.toString().isNotEmpty)
        ? rawSessionId.toString()
        : (refType == 'SESSION' ? refId : '');

    if (sessionId.isNotEmpty) {
      RealtimeHubService.instance.emitBookingUpdatedFromPush(sessionId: sessionId);
      if (ref.exists(sessionDetailViewModelProvider(sessionId))) {
        ref.read(sessionDetailViewModelProvider(sessionId).notifier).silentRefresh();
      } else {
        ref.invalidate(sessionDetailViewModelProvider(sessionId));
      }
      ref.invalidate(sessionAttendanceProvider(sessionId));
      ref.invalidate(sessionSettlementProvider(sessionId));
    }

    final clubId = (data['groupId'] ?? data['GroupId'] ?? data['clubId'] ?? data['ClubId'])?.toString() ??
        ref.read(activeClubContextProvider)?.clubId ??
        '';
    if (clubId.isNotEmpty) {
      if (ref.exists(clubSessionsViewModelProvider(clubId))) {
        ref.read(clubSessionsViewModelProvider(clubId).notifier).loadSessions(silent: true);
      } else {
        ref.invalidate(clubSessionsViewModelProvider(clubId));
      }
      if (ref.exists(clubJoinRequestsViewModelProvider(clubId))) {
        ref.read(clubJoinRequestsViewModelProvider(clubId).notifier).loadRequests();
      }
      if (ref.exists(clubMembersViewModelProvider)) {
        ref.read(clubMembersViewModelProvider.notifier).loadForClub(clubId);
      }
    }

    final dashboardState = ref.read(dashboardViewModelProvider);
    if (dashboardState.playerProfile != null) {
      ref.read(dashboardViewModelProvider.notifier).refreshData();
    }
    ref.read(reportViewModelProvider.notifier).loadData();
  }

  void _refreshReputation({bool force = false}) {
    if (mounted && ref.read(authTokenProvider) != null) {
      final now = DateTime.now();
      final lastRefresh = _lastReputationRefresh;
      final elapsed = lastRefresh == null ? const Duration(seconds: 30) : now.difference(lastRefresh);
      if (!force && elapsed < const Duration(seconds: 30)) {
        _reputationRefreshTimer ??= Timer(const Duration(seconds: 30) - elapsed, () {
          _reputationRefreshTimer = null;
          _refreshReputation();
        });
        return;
      }
      _reputationRefreshTimer?.cancel();
      _reputationRefreshTimer = null;
      _lastReputationRefresh = now;
      ref.read(reputationRevisionProvider.notifier).state++;
    }
  }

  bool _receiveReputationNotice(Map<String, dynamic> data) {
    final notice = ReputationNotice.fromData(data);
    if (notice == null) return false;
    if (!mounted) return true;
    final userId = ref.read(authTokenProvider)?.userId;
    if (userId == null || !_reputationNotices.claim(notice, userId)) return true;
    _refreshReputation(force: true);
    ref.read(notificationViewModelProvider.notifier).refresh();
    final context = rootNavigatorKey.currentContext;
    if (context != null) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text(notice.isInvitation ? context.l10n.reputation_invitations : context.l10n.reputation_updated),
        action: SnackBarAction(
          label: context.l10n.reputation_title,
          onPressed: () {
            if (mounted && ref.read(authTokenProvider)?.userId == userId) {
              _router.push(notice.route);
            }
          },
        ),
      ));
    }
    return true;
  }

  bool _openReputationNotice(Map<String, dynamic> data) {
    final notice = ReputationNotice.fromData(data);
    if (notice == null) return false;
    _pendingNotice = notice;
    _openPendingReputationNotice();
    return true;
  }

  bool _openMonthlyUpgrade(Map<String, dynamic> data) {
    if (data['type'] != 'MONTHLY_MEMBERSHIP') return false;
    final groupId = data['groupId'];
    final upgradeId = data['upgradeId'];
    if (groupId is String && groupId.isNotEmpty && upgradeId is String && upgradeId.isNotEmpty) {
      _pendingMonthlyUpgradePath = AppConfig.monthlyUpgradeNoticePath(groupId, upgradeId);
      _openPendingMonthlyUpgrade();
    }
    return true;
  }

  void _openPendingMonthlyUpgrade() {
    final path = _pendingMonthlyUpgradePath;
    final userId = mounted ? ref.read(authTokenProvider)?.userId : null;
    if (path == null || userId == null || !_isInit ||
        _router.routeInformationProvider.value.uri.path == AppConfig.loginPath) {
      return;
    }
    _pendingMonthlyUpgradePath = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && ref.read(authTokenProvider)?.userId == userId) {
        _router.push(path);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _openPendingReputationNotice() {
    final notice = _pendingNotice;
    final userId = mounted ? ref.read(authTokenProvider)?.userId : null;
    if (notice == null || userId == null || !_isInit ||
        _router.routeInformationProvider.value.uri.path == AppConfig.loginPath) {
      return;
    }
    _pendingNotice = null;
    if (notice.belongsTo(userId)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ref.read(authTokenProvider)?.userId == userId) {
          _refreshReputation(force: true);
          _router.push(notice.route);
        }
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && ref.read(authTokenProvider) != null) {
      unawaited(RealtimeHubService.instance.start());
      _refreshReputation();
      ref.read(notificationViewModelProvider.notifier).refresh();
      unawaited(ref.read(clubContextViewModelProvider.notifier).refreshMyClubs());
      final activeClubId = ref.read(activeClubContextProvider)?.clubId ?? '';
      if (activeClubId.isNotEmpty && ref.exists(clubSessionsViewModelProvider(activeClubId))) {
        ref.read(clubSessionsViewModelProvider(activeClubId).notifier).loadSessions(silent: true);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _router.routeInformationProvider.removeListener(_openPendingReputationNotice);
    _router.routeInformationProvider.removeListener(_openPendingMonthlyUpgrade);
    _reputationSubscription?.cancel();
    _reconnectionSubscription?.cancel();
    _reputationRefreshTimer?.cancel();
    PushNotificationService.instance.dispose();
    unawaited(RealtimeHubService.instance.stop());
    _router.dispose();
    super.dispose();
  }

  Future<void> _initializeLocalization() async {
    try {
      await ref.read(localizationProvider.notifier).init();
    } catch (e) {
      AppLog.info('[MyApp] Failed to initialize localization: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInit) {
      return const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }

    final locale = ref.watch(localizationProvider);

    // Remove the native splash screen now that first frame is ready
    FlutterNativeSplash.remove();

    return MaterialApp.router(
      title: 'KLTN2026 - Badminton Club',
      routerConfig: _router,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
    );
  }
}
