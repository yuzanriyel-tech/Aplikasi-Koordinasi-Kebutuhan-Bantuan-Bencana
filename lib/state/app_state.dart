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
import '../data/sync_meta_repository.dart';
import '../models/posko_account.dart';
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
  Future<bool>? _running;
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
  ///
  /// Urutan: unggah foto → push (`POST /api/sync`, termasuk tombstone hapus)
  /// → pull (`GET /api/sync?since=`) lalu gabungkan ke SQLite lokal.
  ///
  /// Pemanggilan bersamaan diantrekan (serial) agar data yang disimpan saat
  /// sinkronisasi berjalan tidak terlewat.
  Future<bool> syncNow() {
    final previous = _running;
    final next = previous == null
        ? _syncOnce()
        : previous.catchError((_) => false).then((_) => _syncOnce());
    _running = next;
    next.whenComplete(() {
      if (identical(_running, next)) _running = null;
    });
    return next;
  }

  Future<bool> _syncOnce() async {
    final meta = SyncMetaRepository.instance;

    if (!_online) {
      final attempted = ItemRepository.instance.pendingItems.length +
          PenerimaanRepository.instance.pendingItems.length +
          DistributionRepository.instance.pendingItems.length +
          meta.tombstones.length;
      if (attempted > 0) {
        SyncLogRepository.instance.add(
          SyncLog(
            syncedAt: DateTime.now(),
            totalAttempted: attempted,
            successCount: 0,
            failedCount: attempted,
            isSuccess: false,
            message: 'Sinkronisasi tertunda karena perangkat sedang offline.',
          ),
        );
      }
      return false;
    }

    _syncing = true;
    notifyListeners();

    final account = AuthRepository.instance.activeOrDemoAccount;

    // 1. Unggah foto lokal agar `photo_url` / `foto_url` ikut terkirim.
    await _uploadPendingPhotos(account);

    // 2. Push data pending + tombstone penghapusan.
    final pendingKebutuhan = ItemRepository.instance.pendingItems;
    final pendingPenerimaan = PenerimaanRepository.instance.pendingItems;
    final pendingPenyaluran = DistributionRepository.instance.pendingItems;
    final tombstones = meta.tombstones;
    final totalAttempted = pendingKebutuhan.length +
        pendingPenerimaan.length +
        pendingPenyaluran.length +
        tombstones.length;

    ApiSyncResult? push;
    if (totalAttempted > 0) {
      push = await ApiService.instance.syncBatch(
        account: account,
        kebutuhan: pendingKebutuhan,
        penerimaan: pendingPenerimaan,
        penyaluran: pendingPenyaluran,
        tombstones: tombstones,
      );
    }

    final pushResult = push;
    final pushed = pushResult != null;
    final pushOk = pushResult == null || (pushResult.success && _online);
    final now = DateTime.now();

    if (pushed && pushOk) {
      ItemRepository.instance.markSynced(pendingKebutuhan);
      PenerimaanRepository.instance.markSynced(pendingPenerimaan);
      DistributionRepository.instance.markSynced(pendingPenyaluran);
      meta.clearTombstones(tombstones);
      _lastSyncAt = now;
    } else if (pushed) {
      ItemRepository.instance.markPendingAsFailed();
    }

    // 3. Pull perubahan server (hanya jika push tidak gagal).
    ApiPullResult? pull;
    var pulledChanges = 0;
    if (pushOk && _online) {
      pull = await ApiService.instance.pullChanges(
        account: account,
        since: meta.lastPullAt(account.phone),
      );
      if (pull.success) {
        pulledChanges = ItemRepository.instance.mergeRemote(pull.kebutuhan) +
            PenerimaanRepository.instance.mergeRemote(pull.penerimaan) +
            DistributionRepository.instance.mergeRemote(pull.penyaluran);
        if (pull.serverTime > 0) {
          await meta.setLastPullAt(account.phone, pull.serverTime);
        }
        _lastSyncAt = DateTime.now();
      }
    }

    final pullNote = pull == null
        ? ''
        : pull.success
            ? (pulledChanges > 0
                ? ' Tarik server: $pulledChanges perubahan diterapkan.'
                : '')
            : ' ${pull.message}';

    if (pushResult != null) {
      SyncLogRepository.instance.add(
        SyncLog(
          syncedAt: now,
          totalAttempted: totalAttempted,
          successCount: pushOk ? pushResult.totalSynced : 0,
          failedCount: pushOk ? 0 : totalAttempted,
          isSuccess: pushOk,
          message: '${pushResult.message}$pullNote',
        ),
      );
    } else if (pull != null && pull.success && pulledChanges > 0) {
      SyncLogRepository.instance.add(
        SyncLog(
          syncedAt: now,
          totalAttempted: pulledChanges,
          successCount: pulledChanges,
          failedCount: 0,
          isSuccess: true,
          message: 'Tarik data dari server: $pulledChanges perubahan diterapkan.',
        ),
      );
    }

    _syncing = false;
    notifyListeners();

    if (pushResult != null && pushOk) {
      await _vibrateOnSyncSuccess();
      await NotificationService.instance.showSyncResultNotification(
        success: true,
        syncedCount: pushResult.totalSynced,
        customMessage: '${pushResult.message}$pullNote',
      );
      return true;
    }
    if (pushResult != null) {
      await NotificationService.instance.showSyncResultNotification(
        success: false,
        syncedCount: 0,
        customMessage: pushResult.message,
      );
      return false;
    }
    // Tidak ada yang dikirim: berhasil bila tarik data berhasil (tanpa notifikasi).
    return pull?.success ?? false;
  }

  /// Mengunggah foto lokal (kebutuhan & penyaluran) yang belum punya URL server.
  /// Berhenti pada kegagalan jaringan pertama agar sinkronisasi tidak tertahan.
  Future<void> _uploadPendingPhotos(PoskoAccount account) async {
    final kebutuhan = ItemRepository.instance.itemsNeedingPhotoUpload;
    final penyaluran = DistributionRepository.instance.itemsNeedingPhotoUpload;
    if (kebutuhan.isEmpty && penyaluran.isEmpty) return;

    for (final item in kebutuhan) {
      final result =
          await ApiService.instance.uploadPhoto(account, item.photoPath!);
      if (result.ok) {
        ItemRepository.instance.attachPhotoUrl(item.clientId, result.url!);
      } else if (result.retryable) {
        return;
      }
    }
    for (final p in penyaluran) {
      final result =
          await ApiService.instance.uploadPhoto(account, p.fotoPath!);
      if (result.ok) {
        DistributionRepository.instance.attachPhotoUrl(p.clientId, result.url!);
      } else if (result.retryable) {
        return;
      }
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
