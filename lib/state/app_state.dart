import 'dart:async';
import 'dart:io' show InternetAddress, SocketException;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:vibration/vibration.dart';

import '../data/auth_repository.dart';
import '../data/distribution_repository.dart';
import '../data/item_repository.dart';
import '../data/penerimaan_repository.dart';
import '../data/sync_log_repository.dart';
import '../models/sync_log.dart';
import '../services/api_service.dart';
import '../services/notification_service.dart';

enum ConnectionMode { online, offline, waitingSync }

/// State jaringan & mesin sinkronisasi otomatis ke REST API (Modul C — FR-16 s.d. FR-20).
class AppState extends ChangeNotifier {
  AppState._();
  static final AppState instance = AppState._();

  static const _probeHost = 'google.com';
  static const _probeTimeout = Duration(seconds: 3);
  static const _retryEvery = Duration(seconds: 10);

  bool _online = false;
  bool _syncing = false;
  DateTime? _lastSyncAt;

  StreamSubscription<List<ConnectivityResult>>? _subscription;
  Timer? _retryTimer;
  int _checkId = 0;

  bool get isOnline => _online;
  bool get isSyncing => _syncing;
  DateTime? get lastSyncAt => _lastSyncAt;

  ConnectionMode get mode {
    if (!_online) return ConnectionMode.offline;
    if (_syncing) return ConnectionMode.waitingSync;
    return ConnectionMode.online;
  }

  int get pendingCount => ItemRepository.instance.pendingCount;

  Future<void> startMonitoring() async {
    if (_subscription != null) return;
    final connectivity = Connectivity();
    _subscription = connectivity.onConnectivityChanged.listen(_onChanged);
    _onChanged(await connectivity.checkConnectivity());
  }

  Future<void> stopMonitoring() async {
    await _subscription?.cancel();
    _subscription = null;
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  Future<void> _onChanged(List<ConnectivityResult> results) async {
    _retryTimer?.cancel();
    final id = ++_checkId;

    final hasLink = results.any((r) => r != ConnectivityResult.none);
    if (!hasLink) {
      setOnline(false);
      return;
    }

    final reachable = await _canReachInternet();
    if (id != _checkId) return;
    setOnline(reachable);

    if (!reachable) {
      _retryTimer = Timer(_retryEvery, () => _onChanged(results));
    }
  }

  Future<bool> _canReachInternet() async {
    if (kIsWeb) return true;
    // Prioritaskan pengecekan server lokal/mandiri (bekerja di LAN/USB tanpa DNS internet)
    if (await ApiService.instance.checkHealth()) return true;
    try {
      final found =
          await InternetAddress.lookup(_probeHost).timeout(_probeTimeout);
      return found.isNotEmpty && found.first.rawAddress.isNotEmpty;
    } on SocketException {
      return false;
    } on TimeoutException {
      return false;
    }
  }

  void toggleOnline() => setOnline(!_online);

  void setOnline(bool value) {
    if (_online == value) return;
    _online = value;
    notifyListeners();
    if (value) syncNow();
  }

  /// Sinkronisasi otomatis maupun manual ke REST API mandiri (FR-17 s.d. FR-20).
  Future<bool> syncNow() async {
    if (_syncing) return false;

    final pendingKebutuhan = ItemRepository.instance.pendingItems;
    final pendingPenerimaan = PenerimaanRepository.instance.pendingItems;
    final pendingPenyaluran = DistributionRepository.instance.pendingItems;
    final totalAttempted = pendingKebutuhan.length +
        pendingPenerimaan.length +
        pendingPenyaluran.length;

    if (!_online) {
      if (totalAttempted > 0) {
        SyncLogRepository.instance.add(
          SyncLog(
            syncedAt: DateTime.now(),
            totalAttempted: totalAttempted,
            successCount: 0,
            failedCount: totalAttempted,
            isSuccess: false,
            message: 'Sinkronisasi tertunda karena perangkat sedang offline.',
          ),
        );
      }
      return false;
    }

    if (totalAttempted == 0) {
      return true;
    }

    _syncing = true;
    notifyListeners();

    final result = await ApiService.instance.syncBatch(
      account: AuthRepository.instance.activeOrDemoAccount,
      kebutuhan: pendingKebutuhan,
      penerimaan: pendingPenerimaan,
      penyaluran: pendingPenyaluran,
    );

    final now = DateTime.now();

    if (result.success && _online) {
      ItemRepository.instance.markAllSynced();
      PenerimaanRepository.instance.markAllSynced();
      DistributionRepository.instance.markAllSynced();
      _lastSyncAt = now;
      SyncLogRepository.instance.add(
        SyncLog(
          syncedAt: now,
          totalAttempted: totalAttempted,
          successCount: result.totalSynced,
          failedCount: 0,
          isSuccess: true,
          message: result.message,
        ),
      );
    } else {
      ItemRepository.instance.markPendingAsFailed();
      SyncLogRepository.instance.add(
        SyncLog(
          syncedAt: now,
          totalAttempted: totalAttempted,
          successCount: 0,
          failedCount: totalAttempted,
          isSuccess: false,
          message: result.message,
        ),
      );
    }

    _syncing = false;
    notifyListeners();

    if (result.success && _online) {
      await _vibrateOnSyncSuccess();
      await NotificationService.instance.showSyncResultNotification(
        success: true,
        syncedCount: result.totalSynced,
        customMessage: result.message,
      );
      return true;
    } else {
      await NotificationService.instance.showSyncResultNotification(
        success: false,
        syncedCount: 0,
        customMessage: result.message,
      );
      return false;
    }
  }

  Future<void> _vibrateOnSyncSuccess() async {
    try {
      if (await Vibration.hasVibrator() == true) {
        await Vibration.vibrate(duration: 500);
      }
    } catch (_) {}
  }
}
