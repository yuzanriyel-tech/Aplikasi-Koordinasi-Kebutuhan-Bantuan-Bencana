import 'dart:async';

import 'package:flutter/material.dart';

import 'data/auth_repository.dart';
import 'data/distribution_repository.dart';
import 'data/item_repository.dart';
import 'data/penerimaan_repository.dart';
import 'data/sync_log_repository.dart';
import 'data/sync_meta_repository.dart';
import 'routes/app_routes.dart';
import 'services/notification_service.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Future.wait([
    AuthRepository.instance.init(),
    ItemRepository.instance.init(),
    PenerimaanRepository.instance.init(),
    DistributionRepository.instance.init(),
    SyncLogRepository.instance.init(),
    SyncMetaRepository.instance.init(),
  ]);
  runApp(const PoskoSyncApp());
  unawaited(NotificationService.instance.init());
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
