import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../models/item.dart';
import 'posko_database.dart';

/// Repositori kebutuhan bantuan posko berbasis SQLite terpadu (Modul A, B, C, D).
class ItemRepository extends ChangeNotifier {
  ItemRepository._();
  static final ItemRepository instance = ItemRepository._();

  factory ItemRepository() => instance;

  static List<Item> _seedItems() => [
        Item(
          id: '1',
          clientId: 'need-seed-1',
          title: 'Beras',
          quantity: 100,
          unit: 'kg',
          urgency: Urgency.tinggi,
          note: 'Untuk dapur umum posko utama.',
          createdAt: DateTime(2026, 10, 9, 8, 30),
          syncStatus: SyncStatus.sent,
          poskoName: 'Posko Demo',
        ),
        Item(
          id: '2',
          clientId: 'need-seed-2',
          title: 'Air Mineral',
          quantity: 50,
          unit: 'dus',
          urgency: Urgency.tinggi,
          note: 'Kebutuhan air minum harian pengungsi.',
          createdAt: DateTime(2026, 10, 9, 9, 10),
          syncStatus: SyncStatus.sent,
          poskoName: 'Posko Demo',
        ),
        Item(
          id: '3',
          clientId: 'need-seed-3',
          title: 'Mie Instan',
          quantity: 50,
          unit: 'dus',
          urgency: Urgency.rendah,
          note: 'Cadangan makanan cepat saji untuk 3 hari.',
          createdAt: DateTime(2026, 10, 9, 10, 45),
          syncStatus: SyncStatus.sent,
          poskoName: 'Posko Demo',
        ),
        Item(
          id: '4',
          clientId: 'need-seed-4',
          title: 'Susu',
          quantity: 5,
          unit: 'dus',
          urgency: Urgency.sedang,
          note: 'Untuk bayi berusia 6 bulan.',
          createdAt: DateTime(2026, 10, 10, 15, 12),
          syncStatus: SyncStatus.pending,
          poskoName: 'Posko Demo',
        ),
        Item(
          id: '5',
          clientId: 'need-seed-5',
          title: 'Selimut',
          quantity: 40,
          unit: 'lembar',
          urgency: Urgency.tinggi,
          note: 'Untuk lansia dan anak-anak di tenda B.',
          createdAt: DateTime(2026, 10, 10, 15, 20),
          syncStatus: SyncStatus.pending,
          poskoName: 'Posko Demo',
        ),
      ];

  final List<Item> _items = _seedItems();
  bool _loaded = false;

  Future<void> init() async {
    if (_loaded) return;
    _loaded = true;
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;

    final rows = await db.query('kebutuhan', orderBy: 'created_at DESC');
    if (rows.isEmpty) {
      final batch = db.batch();
      for (final item in _items) {
        batch.insert(
          'kebutuhan',
          item.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await batch.commit(noResult: true);
    } else {
      _items
        ..clear()
        ..addAll(rows.map(Item.fromMap));
    }
    notifyListeners();
  }

  List<Item> get items => List.unmodifiable(_items);

  /// Antrean offline (`pending` dan `failed`), diurutkan berdasarkan urgensi
  /// tertinggi (Tinggi → Sedang → Rendah) lalu terbaru (Modul B — FR-11).
  List<Item> get pendingItems {
    final queued = _items.where((item) => item.needsSync).toList();
    queued.sort((a, b) {
      final byUrgency =
          b.urgency.priorityRank.compareTo(a.urgency.priorityRank);
      if (byUrgency != 0) return byUrgency;
      return b.createdAt.compareTo(a.createdAt);
    });
    return List.unmodifiable(queued);
  }

  /// Daftar laporan kebutuhan yang sudah terkirim ke server (Modul D — FR-21).
  List<Item> get sentItems {
    final sent =
        _items.where((item) => item.syncStatus == SyncStatus.sent).toList();
    sent.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return List.unmodifiable(sent);
  }

  int get pendingCount => _items.where((item) => item.needsSync).length;

  int get failedCount =>
      _items.where((item) => item.syncStatus == SyncStatus.failed).length;

  int get sentCount =>
      _items.where((item) => item.syncStatus == SyncStatus.sent).length;

  Item? byId(String id) {
    for (final item in _items) {
      if (item.id == id) return item;
    }
    return null;
  }

  String nextId() => DateTime.now().microsecondsSinceEpoch.toString();

  Future<List<Item>> fetchItems({bool simulateError = false}) async {
    await Future.delayed(const Duration(seconds: 1));
    if (simulateError) {
      throw Exception('Gagal memuat data. Periksa koneksi internet.');
    }
    return items;
  }

  void add(Item item) {
    _items.insert(0, item);
    unawaited(_upsertItem(item));
    notifyListeners();
  }

  /// Memperbarui data kebutuhan.
  /// Secara default status dikembalikan ke `pending` agar disinkronkan ulang,
  /// kecuali `preserveSyncStatus: true` (misalnya pembaruan keterangan di Modul D).
  void update(Item item, {bool preserveSyncStatus = false}) {
    final index = _items.indexWhere((e) => e.id == item.id);
    if (index == -1) return;
    final updated = item.copyWith(
      syncStatus: preserveSyncStatus ? item.syncStatus : SyncStatus.pending,
      updatedAt: DateTime.now(),
    );
    _items[index] = updated;
    unawaited(_upsertItem(updated));
    notifyListeners();
  }

  void remove(String id) {
    _items.removeWhere((item) => item.id == id);
    unawaited(_deleteItem(id));
    notifyListeners();
  }

  /// Menandai seluruh item `pending`/`failed` sebagai `sent` dan mengembalikan jumlahnya.
  int markAllSynced() {
    var synced = 0;
    final now = DateTime.now();
    for (var i = 0; i < _items.length; i++) {
      if (_items[i].needsSync) {
        _items[i] = _items[i].copyWith(
          syncStatus: SyncStatus.sent,
          updatedAt: now,
        );
        unawaited(_upsertItem(_items[i]));
        synced++;
      }
    }
    if (synced > 0) notifyListeners();
    return synced;
  }

  /// Menandai seluruh item `pending` menjadi `failed` ketika pengiriman gagal (FR-17).
  int markPendingAsFailed() {
    var failed = 0;
    final now = DateTime.now();
    for (var i = 0; i < _items.length; i++) {
      if (_items[i].syncStatus == SyncStatus.pending) {
        _items[i] = _items[i].copyWith(
          syncStatus: SyncStatus.failed,
          updatedAt: now,
        );
        unawaited(_upsertItem(_items[i]));
        failed++;
      }
    }
    if (failed > 0) notifyListeners();
    return failed;
  }

  Future<void> _upsertItem(Item item) async {
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;
    await db.insert(
      'kebutuhan',
      item.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> _deleteItem(String id) async {
    final db = await PoskoDatabase.instance.database;
    if (db == null) return;
    await db.delete('kebutuhan', where: 'id = ?', whereArgs: [id]);
  }
}
