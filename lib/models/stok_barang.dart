class StokBarang {
  final String nama;
  final String satuan;

  /// Total barang yang diterima posko (dari Penerimaan Bantuan / Modul D).
  final int awal;
  int tersalur;

  StokBarang({
    required this.nama,
    required this.satuan,
    required this.awal,
    this.tersalur = 0,
  });

  /// Sisa stok tidak pernah bernilai negatif (NFR-06).
  int get sisa {
    final diff = awal - tersalur;
    return diff < 0 ? 0 : diff;
  }

  /// Menipis jika sisa kurang dari 50% total diterima.
  bool get menipis => awal <= 0 ? true : (sisa / awal) < 0.5;

  /// Kritis jika sisa <= 20% dari total diterima atau sisa <= 5.
  bool get kritis => awal <= 0 || (sisa / awal) <= 0.2 || sisa <= 5;
}
