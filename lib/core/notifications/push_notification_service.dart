import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../app/router/app_routes.dart';
import '../../firebase_options.dart';
import '../permissions/app_permission_service.dart';

const _notificationChannel = MethodChannel('io.hellodev.app/push_notifications');

@pragma('vm:entry-point')
Future<void> hellodevPushBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (error) {
    debugPrint('HelloDev background push initialization failed: $error');
  }
}

abstract final class PushNotificationService {
  static SupabaseClient? _client;
  static GoRouter? _router;
  static String? _pendingLocation;
  static Future<void>? _initialization;
  static StreamSubscription<AuthState>? _authSubscription;
  static StreamSubscription<String>? _tokenSubscription;
  static StreamSubscription<RemoteMessage>? _foregroundSubscription;
  static StreamSubscription<RemoteMessage>? _openedSubscription;

  static String? get _platform => switch (defaultTargetPlatform) {
    TargetPlatform.android => 'android',
    TargetPlatform.iOS => 'ios',
    _ => null,
  };

  static Future<void> initialize(SupabaseClient client) async {
    if (kIsWeb || _platform == null) return;
    _client = client;
    final existing = _initialization;
    if (existing != null) {
      await existing;
      return;
    }
    final future = _initialize();
    _initialization = future;
    await future;
  }

  static Future<void> _initialize() async {
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      FirebaseMessaging.onBackgroundMessage(hellodevPushBackgroundHandler);

      if (_platform == 'android') {
        _notificationChannel.setMethodCallHandler((call) async {
          if (call.method == 'notificationTapped') {
            final raw = call.arguments;
            if (raw is Map) {
              _openFromData(Map<String, dynamic>.from(raw));
              await _notificationChannel.invokeMethod<void>(
                'notificationTapHandled',
              );
            }
          }
          return null;
        });
        final pendingTap = await _notificationChannel
            .invokeMapMethod<String, dynamic>('getPendingNotificationTap');
        if (pendingTap != null) {
          _openFromData(pendingTap);
        }
      }

      final messaging = FirebaseMessaging.instance;
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
      _foregroundSubscription = FirebaseMessaging.onMessage.listen(
        _showForegroundNotification,
      );
      _openedSubscription = FirebaseMessaging.onMessageOpenedApp.listen(
        _handleRemoteMessage,
      );
      _tokenSubscription = messaging.onTokenRefresh.listen((token) {
        unawaited(_storeToken(token));
      });
      _authSubscription = _client!.auth.onAuthStateChange.listen((state) {
        if (state.session == null) return;
        unawaited(_requestPermissionAndSync());
      });

      // Ask only after sign-in, not on the welcome/login screen.
      if (_client!.auth.currentUser != null) {
        await _requestPermissionAndSync();
      }

      final initialMessage = await messaging.getInitialMessage();
      if (initialMessage != null) {
        _handleRemoteMessage(initialMessage);
      }
    } catch (error, stackTrace) {
      debugPrint('HelloDev push notifications are not configured yet: $error');
      debugPrintStack(stackTrace: stackTrace);
      _initialization = null;
    }
  }

  static Future<void> _requestPermissionAndSync() async {
    try {
      final messaging = FirebaseMessaging.instance;
      var settings = await messaging.getNotificationSettings();
      if (settings.authorizationStatus == AuthorizationStatus.notDetermined) {
        settings = await messaging.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
      }
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        debugPrint('HelloDev push permission was not granted by the user.');
      } else {
        await _syncCurrentUserToken();
      }
      // Ask for location only after sign-in as well. This method remembers
      // the first prompt so a denial is not followed by unsolicited prompts.
      await AppPermissionService.requestInitialLocationPermission();
    } catch (error) {
      debugPrint('HelloDev could not request push permission: $error');
    }
  }

  /// Called only after a user presses Send in a direct conversation.
  ///
  /// A denial never blocks the message itself. The caller can show an
  /// app-owned explanation and take the user to Settings when the OS no
  /// longer presents its permission sheet.
  static Future<bool> requestPermissionForMessageSend() async {
    if (kIsWeb || _platform == null) return true;
    try {
      final messaging = FirebaseMessaging.instance;
      var settings = await messaging.getNotificationSettings();
      if (settings.authorizationStatus == AuthorizationStatus.notDetermined) {
        settings = await messaging.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
      }
      final granted =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
      if (granted) await _syncCurrentUserToken();
      return granted;
    } catch (error) {
      debugPrint('HelloDev could not recheck message notification permission: $error');
      // Notification delivery must not block E2EE text delivery.
      return true;
    }
  }

  static Future<void> _syncCurrentUserToken() async {
    try {
      final userId = _client?.auth.currentUser?.id;
      if (userId == null) return;
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.isEmpty) return;
      await _storeToken(token, userId: userId);
    } catch (error) {
      // APNs or Firebase credentials may not be finished on a new install.
      // Keep the app usable and retry when Firebase refreshes the token.
      debugPrint('HelloDev could not register this push token yet: $error');
    }
  }

  static Future<void> _storeToken(String token, {String? userId}) async {
    try {
      final client = _client;
      final activeUserId = userId ?? client?.auth.currentUser?.id;
      final platform = _platform;
      if (client == null || activeUserId == null || platform == null) return;
      await client.from('device_push_tokens').upsert(
        {
          'user_id': activeUserId,
          'token': token,
          'platform': platform,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: 'user_id,token',
      );
    } catch (error) {
      debugPrint('HelloDev could not save this push token: $error');
    }
  }

  static Future<void> dispose() async {
    await _authSubscription?.cancel();
    await _tokenSubscription?.cancel();
    await _foregroundSubscription?.cancel();
    await _openedSubscription?.cancel();
    _authSubscription = null;
    _tokenSubscription = null;
    _foregroundSubscription = null;
    _openedSubscription = null;
    _initialization = null;
    _router = null;
    _pendingLocation = null;
  }

  static Future<void> unregisterCurrentDevice() async {
    final client = _client;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null || _initialization == null) return;
    final token = await FirebaseMessaging.instance.getToken();
    if (token == null || token.isEmpty) return;
    await client
        .from('device_push_tokens')
        .delete()
        .eq('user_id', userId)
        .eq('token', token);
  }

  static Future<void> _showForegroundNotification(
    RemoteMessage message,
  ) async {
    if (_platform != 'android') return;
    final title = message.notification?.title ?? 'HelloDev';
    final body = message.notification?.body ?? 'You have a new update.';
    final data = message.data;
    try {
      await _notificationChannel.invokeMethod<bool>(
        'showForegroundNotification',
        {
          'title': title,
          'body': body,
          'notificationId': message.messageId?.hashCode ?? message.hashCode,
          'notification_id': data['notification_id']?.toString() ?? '',
          'event_type': data['event_type']?.toString() ?? '',
          'entity_type': data['entity_type']?.toString() ?? '',
          'entity_id': data['entity_id']?.toString() ?? '',
        },
      );
    } catch (error) {
      debugPrint('Could not show the foreground Android notification: $error');
    }
  }

  static void _handleRemoteMessage(RemoteMessage message) {
    _openFromData(message.data);
  }

  static void _openFromData(Map<String, dynamic> data) {
    final entityType = data['entity_type']?.toString();
    final entityId = data['entity_id']?.toString();
    final location = entityType == 'conversation' &&
            entityId != null &&
            entityId.isNotEmpty
        ? AppRoutes.conversationPath(entityId)
        : AppRoutes.notifications;
    _pendingLocation = location;
    _navigatePendingLocation();
  }

  static void attachRouter(GoRouter router) {
    _router = router;
    _navigatePendingLocation();
  }

  static void _navigatePendingLocation() {
    final location = _pendingLocation;
    final router = _router;
    if (location == null || router == null) return;
    _pendingLocation = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_router == router) router.go(location);
    });
  }
}
