import 'package:intl/intl.dart';

final _rupees = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 0,
);

final _shortDate = DateFormat('d MMM');
final _fullDate = DateFormat('d MMM yyyy');
final _monthYear = DateFormat('MMMM yyyy');
final _time = DateFormat('h:mm a');
final _shortDateTime = DateFormat('d MMM, h:mm a');

/// Formats whole-rupee integer amounts using Indian grouping (e.g. ₹18,000, -₹2,000).
String rupees(int amount) =>
    amount < 0 ? '-${_rupees.format(-amount)}' : _rupees.format(amount);

/// Formats positive earnings with a leading `+` (e.g. +₹45,000).
String plusRupees(int amount) =>
    amount < 0 ? rupees(amount) : '+${_rupees.format(amount)}';

/// Formats a UTC or local DateTime in local time as `10 Dec`.
String formatShortDate(DateTime date) => _shortDate.format(date.toLocal());

/// Formats a DateTime in local time as `12 Sep 2026`.
String formatFullDate(DateTime date) => _fullDate.format(date.toLocal());

/// Formats a DateTime in local time as `December 2026`.
String formatMonthYear(DateTime date) => _monthYear.format(date.toLocal());

/// Formats a DateTime in local time as `4:20 PM`.
String formatTime(DateTime date) => _time.format(date.toLocal());

/// Formats a DateTime in local time as `11 Dec, 4:20 PM`.
String formatShortDateTime(DateTime date) =>
    _shortDateTime.format(date.toLocal());
