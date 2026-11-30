import 'package:intl/intl.dart';

class DateFormatter {
  static final DateFormat _displayFormat = DateFormat('dd MMM yyyy');
  static final DateFormat _shortFormat = DateFormat('MMM dd');
  static final DateFormat _timeFormat = DateFormat('hh:mm a');

  static String format(String? isoString) {
    if (isoString == null || isoString.isEmpty) return 'N/A';
    try {
      final dt = DateTime.parse(isoString);
      return _displayFormat.format(dt);
    } catch (_) {
      return isoString;
    }
  }

  static String formatShort(String? isoString) {
    if (isoString == null || isoString.isEmpty) return 'N/A';
    try {
      final dt = DateTime.parse(isoString);
      return _shortFormat.format(dt);
    } catch (_) {
      return isoString;
    }
  }

  static String formatTime(String? isoString) {
    if (isoString == null || isoString.isEmpty) return '';
    try {
      final dt = DateTime.parse(isoString);
      return _timeFormat.format(dt);
    } catch (_) {
      return '';
    }
  }

  static String relativeDueString(String? isoString) {
    return formatSmartDue(isoString);
  }

  static String formatSmartDue(String? isoString) {
    if (isoString == null || isoString.isEmpty) return 'No due date';
    try {
      final dt = DateTime.parse(isoString);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final dueDate = DateTime(dt.year, dt.month, dt.day);
      final diff = dueDate.difference(today).inDays;
      final hasTime = dt.hour != 0 || dt.minute != 0;
      final timeStr = hasTime ? ' ${_timeFormat.format(dt)}' : '';

      if (diff < 0) {
        if (diff == -1) {
          return 'Overdue (Yesterday$timeStr)';
        }
        return 'Overdue (${diff.abs()}d ago)';
      } else if (diff == 0) {
        final hoursDiff = dt.difference(now).inHours;
        final minutesDiff = dt.difference(now).inMinutes;
        if (hasTime && minutesDiff > 0 && minutesDiff <= 180) {
          if (minutesDiff < 60) return 'In ${minutesDiff}m';
          return 'In ${hoursDiff}h$timeStr';
        }
        return 'Today$timeStr';
      } else if (diff == 1) {
        return 'Tomorrow$timeStr';
      } else if (diff <= 7) {
        return 'In $diff days$timeStr';
      } else {
        return '${_displayFormat.format(dt)}$timeStr';
      }
    } catch (_) {
      return isoString;
    }
  }
}
