import 'dart:async';
import 'dart:io' show Platform;
import 'dart:isolate';
import 'dart:ui' show IsolateNameServer;

import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';

import '../data/auth_repository.dart';
import '../data/distribution_repository.dart';
import '../data/item_repository.dart';
import '../data/penerimaan_repository.dart';
import '../data/sync_log_repository.dart';
import '../data/sync_meta_repository.dart';
import '../state/app_state.dart';
import 'api_service.dart';
import 'notification_service.dart';

/// Sinkronisasi saat aplikasi DITUTUP (FR-17).
///
/// Saat aplikasi masuk latar belakang dan masih ada antrean, Android
/// WorkManager dijadwalkan dengan syarat "ada internet". Begitu internet
/// tersedia, Android menjalankan [backgroundSyncDispatcher] walaupun aplikasi
/// sudah ditutup: data dikirim, lalu notifikasi hasil muncul (FCM dari server
/// saat berhasil, lokal saat gagal).
///
/// Jika aplikasi ternyata masih hidup di memori, tugas hanya memberi sinyal
/// ke aplikasi agar sinkron dengan datanya sendiri (tidak ada dua proses
/// yang mengirim data yang sama).
class BackgroundSync {
  BackgroundSync._();

  static const taskName = 'poskosync.sync_pending';
  static const _uniqueName = 'poskosync-sync-pending';
  static const _mainPortName = 'poskosync_main_isolate';

  static ReceivePort? _mainPort;

  static bool get _supported => !kIsWeb && Platform.isAndroid;

  /// Dipanggil sekali di `main()` aplikasi.
  static Future<void> initialize() async {
    if (!_supported) return;
    try {
      await Workmanager().initialize(backgroundSyncDispatcher);
    } catch (e) {
      debugPrint('[BG] WorkManager gagal diinisialisasi: $e');
      return;
    }
    // Daftarkan "alamat" isolate utama agar tugas latar belakang tahu
    // aplikasi sedang hidup.
    final port = ReceivePort();
    IsolateNameServer.removePortNameMapping(_mainPortName);
    IsolateNameServer.registerPortWithName(port.sendPort, _mainPortName);
    port.listen((message) async {
      final done = await AppState.instance.syncWhenSignalled();
      if (message is SendPort) message.send(done);
    });
    _mainPort = port;
  }

  /// Jadwalkan sinkron yang berjalan otomatis begitu ada internet.
  static Future<void> schedule() async {
    if (!_supported || _mainPort == null) return;
    try {
      await Workmanager().registerOneOffTask(
        _uniqueName,
        taskName,
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingWorkPolicy.replace,
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(seconds: 30),
      );
    } catch (e) {
      debugPrint('[BG] Gagal menjadwalkan sinkron latar belakang: $e');
    }
  }

  /// Batalkan jadwal (antrean sudah kosong / aplikasi kembali dibuka).
  static Future<void> cancel() async {
    if (!_supported || _mainPort == null) return;
    try {
      await Workmanager().cancelByUniqueName(_uniqueName);
    } catch (_) {}
  }

  /// Menjalankan sinkron di isolate latar belakang. `false` = minta Android
  /// mencoba lagi nanti (mis. server belum bisa dihubungi).
  static Future<bool> runInBackground() async {
    final main = IsolateNameServer.lookupPortByName(_mainPortName);
    if (main != null) {
      final reply = ReceivePort();
      main.send(reply.sendPort);
      try {
        final done = await reply.first.timeout(const Duration(minutes: 2));
        return done == true; // false -> Android mencoba lagi nanti
      } on TimeoutException {
        return false;
      } finally {
        reply.close();
      }
    }

    await Future.wait([
      AuthRepository.instance.init(),
      ItemRepository.instance.init(),
      PenerimaanRepository.instance.init(),
      DistributionRepository.instance.init(),
      SyncLogRepository.instance.init(),
      SyncMetaRepository.instance.init(),
    ]);
    if (AuthRepository.instance.currentAccount == null) return true;
    ApiService.instance.restoreSavedBaseUrl();
    await NotificationService.instance.init(requestPermission: false);
    return AppState.instance.syncInBackground();
  }
}

@pragma('vm:entry-point')
void backgroundSyncDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task != BackgroundSync.taskName) return true;
    try {
      return await BackgroundSync.runInBackground();
    } catch (e) {
      debugPrint('[BG] Sinkron latar belakang gagal: $e');
      return false;
    }
  });
}
