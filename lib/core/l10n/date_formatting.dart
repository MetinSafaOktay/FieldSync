import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

/// Locale-aware date and time formatting.
extension DateFormatting on BuildContext {
  String get _locale => Localizations.localeOf(this).toLanguageTag();

  String formatTime(DateTime t) => DateFormat.Hm(_locale).format(t.toLocal());

  String formatDay(DateTime t) => DateFormat.MMMEd(_locale).format(t.toLocal());

  String formatSchedule(DateTime start, DateTime? end) {
    final from = '${formatDay(start)} · ${formatTime(start)}';
    return end == null ? from : '$from – ${formatTime(end)}';
  }
}
