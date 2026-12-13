import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import 'data/auth_repository.dart';
import 'data/distribution_repository.dart';
import 'data/item_repository.dart';
import 'data/penerimaan_repository.dart';
import 'data/sync_log_repository.dart';
import 'data/sync_meta_repository.dart';
import 'firebase_options.dart';
import 'routes/app_routes.dart';
import 'services/api_service.dart';
import 'services/background_sync.dart';
import 'services/notification_service.dart';
import 'services/push_service.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Firebase hanya dipakai untuk push notification (FCM); data tetap di server mandiri.
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  } catch (e) {
    debugPrint('[FCM] Firebase gagal diinisialisasi: $e');
  }

  await Future.wait([
    AuthRepository.instance.init(),
    ItemRepository.instance.init(),
    PenerimaanRepository.instance.init(),
    DistributionRepository.instance.init(),
    SyncLogRepository.instance.init(),
    SyncMetaRepository.instance.init(),
  ]);
  ApiService.instance.restoreSavedBaseUrl(); // alamat server dari Log Sinkronisasi
  // Sinkron tetap jalan walau aplikasi ditutup (Android WorkManager).
  await BackgroundSync.initialize();
  runApp(const PoskoSyncApp());
  unawaited(NotificationService.instance.init());
  unawaited(PushService.instance.init()); // push notification FCM
  unawaited(
      AppState.instance.startMonitoring()); // pantau jaringan sungguhan (FR-16)
}

class PoskoSyncApp extends StatelessWidget {
  const PoskoSyncApp({super.key, this.initialRoute = AppRoutes.landing});

  final String initialRoute;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PoskoSync',
      debugShowCheckedModeBanner: false,
      navigatorKey: PushService.navigatorKey,
      theme: appTheme,
      initialRoute: initialRoute,
      onGenerateInitialRoutes: (routeName) {
        final settings = RouteSettings(name: routeName);
        return [
          AppRoutes.onGenerateRoute(settings) ??
              AppRoutes.onUnknownRoute(settings),
        ];
      },
      onGenerateRoute: AppRoutes.onGenerateRoute,
      onUnknownRoute: AppRoutes.onUnknownRoute,
    );
  }
}
