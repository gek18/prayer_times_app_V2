import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

// Characterizes the 2010 MWL/ICOP tables. It does not select a prayer policy.
// Sources: https://astronomycenter.net/{UK,Germany,Sweden}.pdf

typedef _Period = ({
  String city,
  String event,
  String first,
  String last,
  bool spring,
});

const _periods = <_Period>[
  (
    city: 'london',
    event: 'fajr',
    first: '2010-05-22',
    last: '2010-06-11',
    spring: true
  ),
  (
    city: 'london',
    event: 'isha',
    first: '2010-05-22',
    last: '2010-06-10',
    spring: true
  ),
  (
    city: 'london',
    event: 'fajr',
    first: '2010-07-03',
    last: '2010-07-22',
    spring: false
  ),
  (
    city: 'london',
    event: 'isha',
    first: '2010-07-01',
    last: '2010-07-22',
    spring: false
  ),
  (
    city: 'berlin',
    event: 'fajr',
    first: '2010-05-17',
    last: '2010-06-05',
    spring: true
  ),
  (
    city: 'berlin',
    event: 'isha',
    first: '2010-05-17',
    last: '2010-06-04',
    spring: true
  ),
  (
    city: 'berlin',
    event: 'fajr',
    first: '2010-07-08',
    last: '2010-07-27',
    spring: false
  ),
  (
    city: 'berlin',
    event: 'isha',
    first: '2010-07-07',
    last: '2010-07-27',
    spring: false
  ),
  (
    city: 'stockholm',
    event: 'fajr',
    first: '2010-04-22',
    last: '2010-05-07',
    spring: true
  ),
  (
    city: 'stockholm',
    event: 'isha',
    first: '2010-04-21',
    last: '2010-05-06',
    spring: true
  ),
  (
    city: 'stockholm',
    event: 'fajr',
    first: '2010-08-05',
    last: '2010-08-21',
    spring: false
  ),
  (
    city: 'stockholm',
    event: 'isha',
    first: '2010-08-07',
    last: '2010-08-21',
    spring: false
  ),
];

Map<String, String> _fields(String line, List<String> headers) {
  final cells = line.split(',');
  return {for (var i = 0; i < headers.length; i++) headers[i]: cells[i]};
}

int _minute(String value) =>
    int.parse(value.substring(0, 2)) * 60 + int.parse(value.substring(3, 5));

String _date(DateTime day) => day.toIso8601String().substring(0, 10);

void main() {
  tzdata.initializeTimeZones();
  final referenceLines =
      File('docs/3b3c2b_transition_reference.csv').readAsLinesSync();
  final referenceHeaders = referenceLines.first.split(',');
  final reference = <String, Map<String, String>>{
    for (final line in referenceLines.skip(1))
      if (line.isNotEmpty)
        '${line.split(',')[0]}|${line.split(',')[1]}':
            _fields(line, referenceHeaders),
  };

  test('all 227 published transition instants follow their natural anchor', () {
    var checked = 0;
    for (final period in _periods) {
      final first = DateTime.parse(period.first);
      final last = DateTime.parse(period.last);
      final anchorDate = period.spring
          ? first.subtract(const Duration(days: 1))
          : last.add(const Duration(days: 1));
      final anchor = reference['${period.city}|${_date(anchorDate)}']!;
      final anchorSymbol = anchor['${period.event}_symbol'];
      expect(anchorSymbol, 'natural', reason: '${period.city} ${period.event}');
      final anchorMinute = _minute(anchor[period.event]!);
      final sign = period.event == 'fajr' ? 1 : -1;
      for (var date = first;
          !date.isAfter(last);
          date = date.add(const Duration(days: 1))) {
        final row = reference['${period.city}|${_date(date)}']!;
        expect(row['${period.event}_symbol'], '*#',
            reason: '${period.city} ${period.event} ${_date(date)}');
        final steps = period.spring
            ? date.difference(first).inDays + 1
            : last.difference(date).inDays + 1;
        final expected = (anchorMinute + sign * 5 * steps + 14400) % 1440;
        expect(_minute(row[period.event]!), expected,
            reason: '${period.city} ${period.event} ${_date(date)}');
        checked++;
      }
    }
    expect(checked, 227);
  });

  test('reference solstice night uses the following sunrise', () {
    for (final (city, expected) in [
      ('london', 437),
      ('berlin', 426),
      ('stockholm', 317),
    ]) {
      final today = reference['$city|2010-06-21']!;
      final tomorrow = reference['$city|2010-06-22']!;
      final length =
          1440 - _minute(today['maghrib']!) + _minute(tomorrow['sunrise']!);
      expect(length, expected, reason: city);
    }
  });

  test('date star follows the 2010 European summer-time interval', () {
    for (final row in reference.values) {
      expect(row['dst'], 'true', reason: '${row['city']} ${row['date']}');
    }
    for (final zoneName in [
      'Europe/London',
      'Europe/Berlin',
      'Europe/Stockholm',
    ]) {
      final zone = tz.getLocation(zoneName);
      final before = tz.TZDateTime.from(DateTime.utc(2010, 3, 28), zone);
      final after = tz.TZDateTime.from(DateTime.utc(2010, 3, 28, 1), zone);
      expect(after.timeZoneOffset - before.timeZoneOffset,
          const Duration(hours: 1));
      final autumnBefore = tz.TZDateTime.from(DateTime.utc(2010, 10, 31), zone);
      final autumnAfter =
          tz.TZDateTime.from(DateTime.utc(2010, 10, 31, 1), zone);
      expect(autumnAfter.timeZoneOffset - autumnBefore.timeZoneOffset,
          const Duration(hours: -1));
    }
  });

  test('each transition day has an explicit experimental comparison', () {
    final comparisonLines =
        File('docs/3b3c2b_transition_comparison.csv').readAsLinesSync();
    final comparisonHeaders = comparisonLines.first.split(',');
    final comparison = <String, Map<String, String>>{
      for (final line in comparisonLines.skip(1))
        if (line.isNotEmpty)
          (() {
            final cells = line.split(',');
            return '${cells[0]}|${cells[1]}|${cells[2]}|${cells[8]}';
          })(): _fields(line, comparisonHeaders),
    };
    var observations = 0;
    for (final row in reference.values) {
      for (final event in ['fajr', 'isha']) {
        for (final angle in ['17.0', '18.0']) {
          final result =
              comparison['${row['city']}|${row['date']}|$event|$angle'];
          expect(result, isNotNull);
          expect(result!['published'], row[event]);
          expect(result['published_symbol'], row['${event}_symbol']);
          final delta = ((_minute(result['candidate']!) -
                      _minute(result['published']!) +
                      2160) %
                  1440) -
              720;
          expect(int.parse(result['delta_minutes']!), delta);
          if (row['${event}_symbol'] == '*#') observations++;
        }
      }
    }
    expect(observations, 454);
  });

  test('published latitude-band ratios reproduce all sampled direct days', () {
    final lines = File('docs/3b3c2b_published_ratio_comparison.csv')
        .readAsLinesSync();
    final headers = lines.first.split(',');
    final expectedRatios = {
      'london': '0.181891441',
      'berlin': '0.181178348',
      'stockholm': '0.18824565',
    };
    var checked = 0;
    for (final line in lines.skip(1)) {
      if (line.isEmpty) continue;
      final row = _fields(line, headers);
      expect(row['published_symbol'], '#');
      expect(row['ratio'], expectedRatios[row['city']]);
      expect(int.parse(row['delta_minutes']!).abs(), lessThanOrEqualTo(1),
          reason: '${row['city']} ${row['date']} ${row['event']}');
      checked++;
    }
    expect(checked, 286);
  });
}
