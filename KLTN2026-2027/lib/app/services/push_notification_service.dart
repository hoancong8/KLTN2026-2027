import 'dart:async';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../consts/app_config.dart';
import '../consts/app_log.dart';
import '../consts/app_router.dart';
import '../theme/theme.dart';

class PushNotificationService {
  PushNotificationService._();
  static final PushNotificationService instance = PushNotificationService._();

  StreamSubscription<RemoteMessage>? _foregroundSubscription;
  StreamSubscription<RemoteMessage>? _openedSubscription;

  Future<void> requestPermission() async {
    try {
      if (kIsWeb) return;
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(
        alert: true,
        announcement: false,
        badge: true,
        carPlay: false,
        criticalAlert: false,
        provisional: false,
        sound: true,
      );
      AppLog.info('[FCM] Permission status: ${settings.authorizationStatus}');

      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (e) {
      AppLog.info('[FCM] requestPermission error: $e');
    }
  }

  Future<String?> getToken() async {
    try {
      if (kIsWeb) return null;
      return await FirebaseMessaging.instance.getToken();
    } catch (e) {
      AppLog.info('[FCM] getToken error: $e');
      return null;
    }
  }

  String getPlatform() {
    if (kIsWeb) return 'WEB';
    if (defaultTargetPlatform == TargetPlatform.iOS) return 'IOS';
    return 'ANDROID';
  }

  void initForegroundHandler({
    void Function(Map<String, dynamic> data)? onNotificationReceived,
    bool Function(Map<String, dynamic>)? onReputationNotification,
  }) {
    if (kIsWeb) return;
    _foregroundSubscription?.cancel();
    _foregroundSubscription = FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      AppLog.info('[FCM Foreground] Received: ${message.notification?.title}');
      if (onReputationNotification?.call(message.data) == true) return;
      onNotificationReceived?.call(message.data);
      _showInAppNotificationBanner(message);
    });
  }

  void initSessionNotificationNavigation(
    GoRouter router, {
    bool Function(Map<String, dynamic>)? onReputationOpened,
    bool Function(Map<String, dynamic>)? onMonthlyUpgradeOpened,
    void Function(Map<String, dynamic> data)? onSessionNotificationOpened,
  }) {
    _onBannerTapData = onSessionNotificationOpened;
    if (kIsWeb) return;
    _openedSubscription?.cancel();
    void open(RemoteMessage? message) {
      if (message == null) return;
      if (onReputationOpened?.call(message.data) == true) return;
      if (onMonthlyUpgradeOpened?.call(message.data) == true) return;
      final sessionId = message.data['sessionId'] ?? message.data['SessionId'];
      final type = (message.data['type'] ?? message.data['Type'])?.toString().toUpperCase();
      final advance = message.data['advanceSessionId'];
      final groupId = message.data['groupId'];
      final requestId = message.data['upgradeId'];
      if (type == 'MONTHLY_MEMBERSHIP' && groupId is String && groupId.isNotEmpty &&
          requestId is String && requestId.isNotEmpty && router.state.uri.path != AppConfig.loginPath) {
        router.push(AppConfig.monthlyUpgradeNoticePath(groupId, requestId));
        return;
      }
      if (type == 'SESSION_ADVANCE' && advance is String && router.state.uri.path != AppConfig.loginPath) {
        onSessionNotificationOpened?.call(message.data);
        router.push(AppConfig.advanceNotificationPath(advance));
        return;
      }
      final sid = sessionId?.toString() ?? '';
      if (sid.isNotEmpty &&
          (type == 'SESSION' ||
              type == 'GUEST_RECRUIT' ||
              type == 'SESSION_SHORTAGE' ||
              type == 'SESSION_NOT_HELD') &&
          router.state.uri.path != AppConfig.loginPath) {
        onSessionNotificationOpened?.call(message.data);
        router.push(AppConfig.sessionDetailRoutePath(
          sid,
          fromShortageNotice: type == 'SESSION_SHORTAGE' || type == 'SESSION_NOT_HELD',
        ));
      }
    }
    _openedSubscription = FirebaseMessaging.onMessageOpenedApp.listen(open);
    unawaited(FirebaseMessaging.instance.getInitialMessage().then(open).catchError((Object error) {
      AppLog.info('[FCM] getInitialMessage error: $error');
    }));
  }

  void dispose() {
    _openedSubscription?.cancel();
    _openedSubscription = null;
    _foregroundSubscription?.cancel();
    _foregroundSubscription = null;
  }

  void Function(Map<String, dynamic> data)? _onBannerTapData;

  void _showInAppNotificationBanner(RemoteMessage message) {
    final context = rootNavigatorKey.currentContext;
    if (context == null) return;

    final title = message.notification?.title ?? message.data['title'] ?? 'Thông báo mới';
    final body = message.notification?.body ?? message.data['body'] ?? message.data['content'] ?? '';
    final colors = context.colors;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(AppSpacing.base),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.base, vertical: AppSpacing.sm),
        backgroundColor: colors.surface,
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: BorderSide(color: colors.cardBorder),
        ),
        duration: const Duration(seconds: 4),
        content: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.notifications_active_rounded, color: colors.primary, size: 20),
            ),
            AppSpacing.gapW12,
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.labelMedium.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (body.isNotEmpty) ...[
                    AppSpacing.gapH4,
                    Text(
                      body,
                      style: AppTypography.bodySmall.copyWith(
                        color: colors.textSecondary,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        action: SnackBarAction(
          label: 'Xem',
          textColor: colors.primary,
          onPressed: () {
            _onBannerTapData?.call(message.data);
            final advance = message.data['advanceSessionId'];
            final groupId = message.data['groupId'];
            final requestId = message.data['upgradeId'];
            if (message.data['type'] == 'MONTHLY_MEMBERSHIP' && groupId is String && groupId.isNotEmpty &&
                requestId is String && requestId.isNotEmpty) {
              context.push(AppConfig.monthlyUpgradeNoticePath(groupId, requestId));
              return;
            }
            if (message.data['type'] == 'SESSION_ADVANCE' && advance is String) {
              context.push(AppConfig.advanceNotificationPath(advance));
              return;
            }
            final sessionId = message.data['sessionId'] ?? message.data['SessionId'];
            if (sessionId != null && sessionId.toString().isNotEmpty) {
              final type = message.data['type']?.toString().toUpperCase();
              context.push(AppConfig.sessionDetailRoutePath(sessionId.toString(),
                fromShortageNotice: type == 'SESSION_SHORTAGE' || type == 'SESSION_NOT_HELD'));
            } else {
              context.push(AppConfig.notificationsPath);
            }
          },
        ),
      ),
    );
  }
}

