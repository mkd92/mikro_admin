import 'package:intl/intl.dart';

final _ddMmYyyy = DateFormat('dd-MM-yyyy');

String formatDdMmYyyy(DateTime date) => _ddMmYyyy.format(date);

bool isWorkingDay(DateTime date) => date.weekday != DateTime.sunday;

/// Number of working days strictly after [from] up to and including [to].
/// Assumes [to] is on or after [from]. Sundays are skipped; Saturdays count.
int workingDaysBetween(DateTime from, DateTime to) {
  var cursor = DateTime(from.year, from.month, from.day);
  final end = DateTime(to.year, to.month, to.day);
  var count = 0;
  while (cursor.isBefore(end)) {
    cursor = cursor.add(const Duration(days: 1));
    if (isWorkingDay(cursor)) count++;
  }
  return count;
}
