import 'package:intl/intl.dart';

final _dateFormat = DateFormat('dd MMM yyyy', 'id_ID');
final _dateTimeFormat = DateFormat('dd MMM yyyy, HH:mm', 'id_ID');
final _monthFormat = DateFormat('MMMM yyyy', 'id_ID');

String formatDate(DateTime date, {bool showDay = false, bool showTime = false}) {
  const dayNames = ['Minggu','Senin','Selasa','Rabu','Kamis','Jumat','Sabtu'];
  const monthNames = ['Jan','Feb','Mar','Apr','Mei','Jun','Jul','Agu','Sep','Okt','Nov','Des'];
  final day = date.day;
  final month = monthNames[date.month - 1];
  final year = date.year;
  var result = '$day $month $year';
  if (showDay) result = '${dayNames[date.weekday % 7]}, $result';
  if (showTime) {
    final h = date.hour.toString().padLeft(2,'0');
    final m = date.minute.toString().padLeft(2,'0');
    result += ' • $h:$m';
  }
  return result;
}

String formatDateString(String dateString, {bool showDay = false, bool showTime = false}) {
  try {
    final d = DateTime.parse(dateString);
    return formatDate(d, showDay: showDay, showTime: showTime);
  } catch (_) { return dateString; }
}

String formatDateTime(DateTime date) => _dateTimeFormat.format(date);
String formatMonth(DateTime date) => _monthFormat.format(date);

int daysUntil(DateTime deadline) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(deadline.year, deadline.month, deadline.day);
  return target.difference(today).inDays;
}

class DaysRemaining {
  const DaysRemaining({required this.days, required this.isOverdue, required this.label});
  final int days; final bool isOverdue; final String label;
}

DaysRemaining getDaysRemaining(DateTime deadline) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(deadline.year, deadline.month, deadline.day);
  final diff = target.difference(today).inDays;
  if (diff < 0) return DaysRemaining(days: diff.abs(), isOverdue: true, label: 'Lewat ${diff.abs()} hari');
  if (diff == 0) return const DaysRemaining(days: 0, isOverdue: false, label: 'Hari ini!');
  return DaysRemaining(days: diff, isOverdue: false, label: '$diff hari lagi');
}


