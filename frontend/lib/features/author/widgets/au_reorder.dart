/// Helper murni untuk reorder blok di studio AU Classic.
///
/// Logika dipisah dari UI supaya bisa diuji tanpa merender widget. Semua
/// pemanggil di [classic_studio_screen] memakai fungsi ini agar hanya ada satu
/// implementasi perpindahan blok.
library;

/// Memindahkan satu item dari indeks [from] ke indeks [to].
///
/// Semantik:
/// - Indeks di luar rentang aman diabaikan: mengembalikan salinan daftar apa
///   adanya (tidak error, tidak mengubah item asli).
/// - Indeks [from] sama dengan [to] tidak mengubah urutan.
/// - Daftar masukan tidak pernah dimutasi; selalu mengembalikan salinan baru.
List<T> moveItem<T>(List<T> items, int from, int to) {
  if (from < 0 || from >= items.length) return List<T>.of(items);
  if (to < 0 || to >= items.length) return List<T>.of(items);
  final copy = List<T>.of(items);
  final item = copy.removeAt(from);
  copy.insert(to, item);
  return copy;
}
