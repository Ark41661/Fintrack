import 'package:fintrack/core/domain/models/enums.dart';

class DefaultCategories {
  static final expense = [
    ('Makanan & Minuman', 'restaurant', 0xFFE57373),
    ('Transportasi', 'directions_car', 0xFF64B5F6),
    ('Belanja', 'shopping_bag', 0xFFBA68C8),
    ('Tagihan & Utilitas', 'receipt_long', 0xFFFFB74D),
    ('Pendidikan', 'school', 0xFF4DB6AC),
    ('Kesehatan', 'local_hospital', 0xFF81C784),
    ('Hiburan', 'movie', 0xFFFF8A65),
    ('Kebutuhan Rumah', 'home', 0xFFA1887F),
    ('Cicilan', 'credit_card', 0xFF90A4AE),
    ('Pajak/Admin', 'account_balance', 0xFF78909C),
    ('Donasi/Zakat', 'favorite', 0xFFF06292),
    ('Biaya Transaksi/Admin', 'payments', 0xFF607D8B),
    ('Selisih Kas', 'tune', 0xFF9E9E9E),
    ('Lainnya', 'more_horiz', 0xFFBDBDBD),
  ];

  static final income = [
    ('Gaji Pokok', 'work', 0xFF66BB6A),
    ('Bonus/Tunjangan', 'card_giftcard', 0xFF43A047),
    ('Freelance/Side Hustle', 'laptop', 0xFF26A69A),
    ('Hasil Investasi', 'trending_up', 0xFF29B6F6),
    ('Hadiah', 'redeem', 0xFFEC407A),
    ('Penjualan Barang', 'sell', 0xFFFFA726),
    ('Lainnya', 'more_horiz', 0xFFBDBDBD),
  ];

  static List<Map<String, dynamic>> all() {
    final result = <Map<String, dynamic>>[];
    for (final (name, icon, color) in expense) {
      result.add({
        'name': name,
        'type': CategoryTypes.expense,
        'icon': icon,
        'color': color,
        'isDefault': true,
      });
    }
    for (final (name, icon, color) in income) {
      result.add({
        'name': name,
        'type': CategoryTypes.income,
        'icon': icon,
        'color': color,
        'isDefault': true,
      });
    }
    return result;
  }
}
