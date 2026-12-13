class StokBarang {
  final String nama;
  final String satuan;

  final int awal;
  int tersalur;

  StokBarang({
    required this.nama,
    required this.satuan,
    required this.awal,
    this.tersalur = 0,
  });

  int get sisa {
    final diff = awal - tersalur;
    return diff < 0 ? 0 : diff;
  }

  bool get menipis => awal <= 0 ? true : (sisa / awal) < 0.5;

  bool get kritis => awal <= 0 || (sisa / awal) <= 0.2 || sisa <= 5;
}
