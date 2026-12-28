import 'package:intl/intl.dart';

abstract final class Formatters {
  static String duration(int? seconds) {
    if (seconds == null || seconds <= 0) return '0:00';
    final duration = Duration(seconds: seconds);
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final secs = duration.inSeconds.remainder(60);
    if (hours > 0) {
      return '${hours}h ${minutes.toString().padLeft(2, '0')}m';
    }
    return '$minutes:${secs.toString().padLeft(2, '0')}';
  }

  static String timestamp(int? seconds) {
    if (seconds == null || seconds < 0) return '';
    final duration = Duration(seconds: seconds);
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final secs = duration.inSeconds.remainder(60);
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  static String price(int amount, {String currency = 'BDT'}) {
    if (amount <= 0) return 'Free';
    final symbol = currency.toUpperCase() == 'BDT' ? '৳' : '$currency ';
    return '$symbol${NumberFormat('#,##0').format(amount)}';
  }

  static String fileSize(int? bytes) {
    if (bytes == null || bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB'];
    var value = bytes.toDouble();
    var unitIndex = 0;
    while (value >= 1024 && unitIndex < units.length - 1) {
      value /= 1024;
      unitIndex++;
    }
    final formatted = value >= 10 || unitIndex == 0
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(1);
    return '$formatted ${units[unitIndex]}';
  }

  static String relativeTime(DateTime? dateTime) {
    if (dateTime == null) return '';
    final now = DateTime.now();
    final diff = now.difference(dateTime.toLocal());
    if (diff.inSeconds < 45) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return DateFormat('MMM d, y').format(dateTime.toLocal());
  }

  static String dateShort(DateTime? dateTime) {
    if (dateTime == null) return '—';
    return DateFormat('MMM d, y').format(dateTime.toLocal());
  }

  static String dateTime(DateTime? dateTime) {
    if (dateTime == null) return '—';
    return DateFormat('MMM d, y • h:mm a').format(dateTime.toLocal());
  }

  static String levelLabel(String level) {
    return switch (level.toLowerCase()) {
      'beginner' => 'Beginner',
      'intermediate' => 'Intermediate',
      'advanced' => 'Advanced',
      _ => level,
    };
  }
}
