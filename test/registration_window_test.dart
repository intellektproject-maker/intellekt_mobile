import 'package:flutter_test/flutter_test.dart';
import 'package:intellekt_mobile/screens/test_batch/registration_window.dart';

void main() {
  final today = DateTime(2027, 2, 16);

  test('closes today but writing close is later: open, dates up to writing close', () {
    final w = registrationWindow(
      today: today,
      openDate: DateTime(2026, 10, 1),
      closeDate: DateTime(2027, 2, 16),
      writingCloseDate: DateTime(2027, 2, 19),
    );
    expect(w.isOpen, isTrue);
    expect(w.firstDate, DateTime(2027, 2, 19));
    expect(w.lastDate, DateTime(2027, 2, 19));
  });

  test('closed yesterday: refused with the close date', () {
    final w = registrationWindow(
      today: today,
      openDate: DateTime(2026, 10, 1),
      closeDate: DateTime(2027, 2, 15),
      writingCloseDate: DateTime(2027, 2, 25),
    );
    expect(w.isOpen, isFalse);
    expect(w.error, contains('closed on 15 Feb 2027'));
  });

  test('not open yet: refused with the open date', () {
    final w = registrationWindow(
      today: today,
      openDate: DateTime(2027, 2, 20),
      closeDate: DateTime(2027, 3, 25),
      writingCloseDate: DateTime(2027, 3, 29),
    );
    expect(w.isOpen, isFalse);
    expect(w.error, contains('opens on 20 Feb 2027'));
  });

  test('open day itself and close day itself are allowed', () {
    expect(
      registrationWindow(
        today: today,
        openDate: today,
        closeDate: DateTime(2027, 3, 1),
        writingCloseDate: DateTime(2027, 3, 5),
      ).isOpen,
      isTrue,
    );
  });

  test('no writing close date: falls back to the close date', () {
    final w = registrationWindow(
      today: DateTime(2026, 12, 28),
      openDate: DateTime(2026, 10, 1),
      closeDate: DateTime(2027, 2, 16),
    );
    expect(w.isOpen, isTrue);
    expect(w.firstDate, DateTime(2026, 12, 31));
    expect(w.lastDate, DateTime(2027, 2, 16));
  });

  test('less than 3 days left until writing close: refused', () {
    final w = registrationWindow(
      today: today,
      openDate: DateTime(2026, 10, 1),
      closeDate: DateTime(2027, 2, 16),
      writingCloseDate: DateTime(2027, 2, 18),
    );
    expect(w.isOpen, isFalse);
    expect(w.error, contains('at least 3 days ahead'));
  });

  test('first date is not before the open date', () {
    final w = registrationWindow(
      today: DateTime(2027, 1, 1),
      openDate: DateTime(2027, 1, 1),
      closeDate: DateTime(2027, 1, 20),
      writingCloseDate: DateTime(2027, 1, 25),
    );
    expect(w.firstDate, DateTime(2027, 1, 4));
  });

  test('India date is used: 20:00 UTC on 27 Dec is 28 Dec in India', () {
    expect(indiaToday(DateTime.utc(2026, 12, 27, 20)), DateTime(2026, 12, 28));
    expect(indiaToday(DateTime.utc(2026, 12, 27, 18, 29)), DateTime(2026, 12, 27));
  });
}
