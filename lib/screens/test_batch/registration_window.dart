import 'package:intl/intl.dart';

/// The dates a Test Batch student may book, with the same rules as the
/// admission server's POST /test-batch/tests/:testCode/register:
/// - registration is possible only from the open date to the close date
///   (both days included);
/// - the chosen test date lies between the open date and the writing close
///   date (the close date when no writing close date is set);
/// - the chosen test date is at least 3 days after today.
class RegistrationWindow {
  final DateTime? firstDate;
  final DateTime? lastDate;
  final String? error;

  const RegistrationWindow._({this.firstDate, this.lastDate, this.error});

  bool get isOpen => error == null;
}

/// Today's date in India (UTC+05:30), whatever the phone's time zone.
DateTime indiaToday([DateTime? now]) {
  final india = (now ?? DateTime.now())
      .toUtc()
      .add(const Duration(hours: 5, minutes: 30));
  return DateTime(india.year, india.month, india.day);
}

DateTime _day(DateTime value) => DateTime(value.year, value.month, value.day);

RegistrationWindow registrationWindow({
  required DateTime today,
  DateTime? openDate,
  DateTime? closeDate,
  DateTime? writingCloseDate,
}) {
  final day = _day(today);
  final open = openDate == null ? null : _day(openDate);
  final close = closeDate == null ? null : _day(closeDate);
  final writingClose = writingCloseDate == null ? null : _day(writingCloseDate);
  final format = DateFormat('dd MMM yyyy');

  if (open != null && day.isBefore(open)) {
    return RegistrationWindow._(
      error: 'Registration for this test opens on ${format.format(open)}.',
    );
  }
  if (close != null && day.isAfter(close)) {
    return RegistrationWindow._(
      error: 'Registration for this test closed on ${format.format(close)}.',
    );
  }

  final minimum = day.add(const Duration(days: 3));
  var first = open ?? minimum;
  if (first.isBefore(minimum)) first = minimum;

  final last = writingClose ?? close;
  if (last == null) {
    return RegistrationWindow._(firstDate: first, lastDate: first);
  }
  if (last.isBefore(first)) {
    return RegistrationWindow._(
      error: 'No test date is left for this test: the last test date is '
          '${format.format(last)}, and a test must be booked at least '
          '3 days ahead.',
    );
  }
  return RegistrationWindow._(firstDate: first, lastDate: last);
}
