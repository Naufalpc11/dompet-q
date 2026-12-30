import 'package:intl/intl.dart';

/// Local-timezone date range and formatting helpers.
/// Always uses device local boundaries to avoid UTC midnight off-by-one bugs.
class AppDateUtils {
  AppDateUtils._();

  static final DateFormat _dayMonthYear = DateFormat('d MMM yyyy', 'id_ID');
  static final DateFormat _fullDayHeader = DateFormat(
    'EEEE, d MMM yyyy',
    'id_ID',
  );
  static final DateFormat _timeOnly = DateFormat('HH:mm', 'id_ID');
  static final DateFormat _dateTimeFull = DateFormat(
    'd MMM yyyy · HH:mm',
    'id_ID',
  );
  static final DateFormat _fileStamp = DateFormat('yyyyMMdd_HHmm');

  /// Start of local day (00:00:00.000) in epoch ms.
  static int startOfDayMs(DateTime date) {
    final local = date.toLocal();
    return DateTime(local.year, local.month, local.day).millisecondsSinceEpoch;
  }

  /// Exclusive end of local day (next day 00:00:00.000) in epoch ms.
  static int endOfDayExclusiveMs(DateTime date) {
    final local = date.toLocal();
    return DateTime(
      local.year,
      local.month,
      local.day + 1,
    ).millisecondsSinceEpoch;
  }

  /// Start of local week (Monday 00:00:00.000) in epoch ms.
  static int startOfWeekMs(DateTime date) {
    final local = date.toLocal();
    final daysFromMonday = local.weekday - DateTime.monday;
    return DateTime(
      local.year,
      local.month,
      local.day - daysFromMonday,
    ).millisecondsSinceEpoch;
  }

  /// Start of local month (1st day 00:00:00.000) in epoch ms.
  static int startOfMonthMs(DateTime date) {
    final local = date.toLocal();
    return DateTime(local.year, local.month, 1).millisecondsSinceEpoch;
  }

  /// Exclusive end of local month in epoch ms.
  static int endOfMonthExclusiveMs(DateTime date) {
    final local = date.toLocal();
    return DateTime(local.year, local.month + 1, 1).millisecondsSinceEpoch;
  }

  /// Normalized local calendar date key (yyyy-MM-dd) for grouping.
  static DateTime dateOnly(DateTime date) {
    final local = date.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  static bool isSameDay(DateTime a, DateTime b) {
    final la = a.toLocal();
    final lb = b.toLocal();
    return la.year == lb.year && la.month == lb.month && la.day == lb.day;
  }

  static String formatDayHeader(DateTime date, {DateTime? now}) {
    final reference = (now ?? DateTime.now()).toLocal();
    final target = date.toLocal();
    if (isSameDay(target, reference)) {
      return 'Hari Ini · ${_dayMonthYear.format(target)}';
    }
    final yesterday = DateTime(
      reference.year,
      reference.month,
      reference.day - 1,
    );
    if (isSameDay(target, yesterday)) {
      return 'Kemarin · ${_dayMonthYear.format(target)}';
    }
    return _fullDayHeader.format(target);
  }

  static String formatTime(DateTime date) => _timeOnly.format(date.toLocal());

  static String formatDateShort(DateTime date) =>
      _dayMonthYear.format(date.toLocal());

  static String formatDateTime(DateTime date) =>
      _dateTimeFull.format(date.toLocal());

  static String formatFileTimestamp(DateTime date) =>
      _fileStamp.format(date.toLocal());
}
