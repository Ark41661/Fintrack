class AccountTypes {
  static const bank = 'bank';
  static const cash = 'cash';
  static const ewallet = 'ewallet';
  static const investment = 'investment';
  static const other = 'other';

  static const all = [bank, cash, ewallet, investment, other];

  static String label(String type) => switch (type) {
        bank => 'Bank',
        cash => 'Tunai',
        ewallet => 'E-Wallet',
        investment => 'Investasi',
        _ => 'Lainnya',
      };
}

class TransactionTypes {
  static const income = 'income';
  static const expense = 'expense';
  static const transfer = 'transfer';
  static const adjustment = 'adjustment';

  static String label(String type) => switch (type) {
        income => 'Pemasukan',
        expense => 'Pengeluaran',
        transfer => 'Transfer',
        adjustment => 'Koreksi Saldo',
        _ => type,
      };
}

class CategoryTypes {
  static const income = 'income';
  static const expense = 'expense';
}

class PlanStatus {
  static const active = 'active';
  static const funded = 'funded';
  static const completed = 'completed';
  static const overdue = 'overdue';
  static const cancelled = 'cancelled';

  static String label(String status) => switch (status) {
        active => 'Berjalan',
        funded => 'Tercapai',
        completed => 'Selesai',
        overdue => 'Terlambat',
        cancelled => 'Dibatalkan',
        _ => status,
      };
}
