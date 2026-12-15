# FinTrack

Personal Finance & Money Allocation Planner — aplikasi Flutter offline-first untuk Android.

## Fitur

- **Dashboard 3-tier**: Saldo Riil, Dana Terencana, Uang Bebas
- **Rekening & Dompet**: CRUD rekening + koreksi saldo (opname kas)
- **Transaksi**: Pemasukan, pengeluaran, transfer (+ biaya admin), belanja dari rencana dana
- **Rencana Dana**: Alokasi virtual, eksekusi belanja, tarik alokasi (safety valve)
- **Budget Kategori**: Limit bulanan dengan indikator visual
- **Laporan**: Donut chart, bar chart cashflow, metrik tabungan
- **Insights**: Rule-based financial insights lokal
- **Quick Templates**: Pencatatan 1-tap
- **Keamanan**: PIN 4 digit + biometrik
- **Backup**: Export/Import JSON + Export CSV

## Tech Stack

- Flutter 3.x
- Drift (SQLite)
- Riverpod
- go_router
- fl_chart

## Menjalankan

```bash
cd fintrack
flutter pub get
dart run build_runner build
flutter run
```

## Testing

```bash
flutter test
```

## Formula Inti

```
Saldo Riil = Σ saldo semua rekening aktif
Dana Terencana = Σ current_amount rencana aktif
Uang Bebas = Saldo Riil - Dana Terencana
```
