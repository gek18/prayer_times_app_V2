import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Content checks for the Adhkar asset against the owner-approved source
/// (Hisn al-Muslim, Presidency of the Two Holy Mosques). They guard the shape,
/// source mapping, repetition semantics and required entries; they do not
/// replace the page-by-page comparison with the official PDF.
String _skel(String s) => s
    .replaceAll(RegExp('[\u064B-\u0652\u0670\u0640]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه');

typedef _Entry = Map<String, dynamic>;

void main() {
  final sections = (jsonDecode(File('assets/hisn_al_muslim.json')
          .readAsStringSync()) as List<dynamic>)
      .cast<Map<String, dynamic>>();
  List<_Entry> entries(int section) =>
      (sections[section]['azkar'] as List<dynamic>).cast<_Entry>();
  int chapter(_Entry e) =>
      int.parse(RegExp(r'الباب (\d+)').firstMatch(e['source'] as String)![1]!);
  final all = [for (var i = 0; i < sections.length; i++) ...entries(i)];

  const morning = 0, evening = 1, sleep = 2, prayer = 6, after = 7, travel = 8;
  const home = 10;

  test('keeps the approved 11 sections and the reviewed entry counts', () {
    expect(sections.map((s) => (s['azkar'] as List).length).toList(),
        [26, 24, 21, 4, 4, 6, 40, 15, 13, 2, 1]);
    expect(all.length, 156);
  });

  test('every entry has text, a source chapter and only known fields', () {
    const known = {'text', 'note', 'instruction', 'repeat', 'source', 'ref'};
    for (final e in all) {
      expect(e.keys.toSet().difference(known), isEmpty, reason: '$e');
      expect((e['text'] as String).trim(), isNotEmpty);
      expect(e['source'], contains('الباب'));
      expect(e['source'], isNot(contains('Tanzil ')));
    }
  });

  test('entries map only to the source chapters of their section', () {
    const chapters = <int, Set<int>>{
      0: {27},
      1: {27},
      2: {28, 29, 30},
      3: {1},
      4: {8, 9},
      5: {15},
      6: {16, 17, 18, 19, 20, 21, 22, 23, 24},
      7: {25},
      8: {95, 96, 97, 100, 101, 102, 103, 104, 105},
      9: {10},
      10: {11},
    };
    for (var i = 0; i < sections.length; i++) {
      for (final e in entries(i)) {
        expect(chapters[i], contains(chapter(e)), reason: '${e['text']}');
      }
    }
  });

  test('repetition metadata: no default 1, only established counts', () {
    for (final e in all) {
      if (e.containsKey('repeat')) {
        expect(e['repeat'], isA<int>());
        expect({3, 4, 7, 10, 33, 34, 100}, contains(e['repeat']));
      }
      if (e['instruction'] == true) expect(e.containsKey('repeat'), isFalse);
      // counts live in metadata, never as a parenthesised count in the text
      expect(e['text'], isNot(matches(RegExp(r'\((?:ثلاث|أربع|اربع)'))));
    }
  });

  test('33/33/34 split before sleep and 33/33/33 after prayer', () {
    List<_Entry> run(int s, String first) {
      final l = entries(s);
      final i = l.indexWhere((e) => _skel(e['text']) == first);
      return l.sublist(i, i + 3);
    }

    final bed = run(sleep, 'سبحان الله');
    expect(bed.map((e) => _skel(e['text'])),
        ['سبحان الله', 'والحمد لله', 'والله اكبر']);
    expect(bed.map((e) => e['repeat']), [33, 33, 34]);
    final salah = run(after, 'سبحان الله');
    expect(salah.map((e) => _skel(e['text'])),
        ['سبحان الله', 'والحمد لله', 'والله اكبر']);
    expect(salah.map((e) => e['repeat']), [33, 33, 33]);
  });

  test('three-surah sequences: counted in the day, instructed at bedtime', () {
    for (final s in [morning, evening]) {
      final quls = entries(s)
          .where((e) => (e['source'] as String).contains('Tanzil'))
          .where((e) => _skel(e['text']).startsWith('{قل'))
          .toList();
      expect(quls.length, 3);
      expect(quls.map((e) => e['repeat']), [3, 3, 3]);
    }
    final l = entries(sleep);
    expect(l[0]['instruction'], isTrue);
    expect(_skel(l[0]['text']), contains('ينفث فيهما'));
    expect([l[1], l[2], l[3]].map((e) => e.containsKey('repeat')),
        [false, false, false]);
    expect(l[4]['instruction'], isTrue);
    expect(_skel(l[4]['text']), contains('ثلاث مرات'));
    for (final e in [l[1], l[2], l[3]]) {
      expect(_skel(e['text']), isNot(startsWith('{بسم')));
    }
  });

  test('required practice instructions are present', () {
    final bed = entries(sleep);
    expect(
        bed.any((e) =>
            e['instruction'] == true &&
            _skel(e['text']).contains('تنزيل السجده') &&
            _skel(e['text']).contains('تبارك الذي بيده الملك')),
        isTrue);
    final trip = entries(travel);
    final takbir = trip.firstWhere((e) =>
        chapter(e) == 102 && _skel(e['text']) == 'الله اكبر');
    expect(_skel(takbir['note']), contains('صعدنا كبرنا'));
    final tasbih = trip.firstWhere((e) =>
        chapter(e) == 102 && _skel(e['text']) == 'سبحان الله');
    expect(_skel(tasbih['note']), contains('نزلنا سبحنا'));
    expect(_skel(entries(home).single['note']), 'ثم ليسلم علي اهله');
    expect(entries(5).where((e) => e['instruction'] == true).length, 3);
  });

  test('time-specific remembrances stay in the right section', () {
    for (final e in entries(morning)) {
      expect(_skel(e['note'] ?? ''), isNot(contains('امسي')));
    }
    for (final e in entries(evening)) {
      expect(_skel(e['note'] ?? ''), isNot(contains('اصبح')));
    }
    final dayOnly = entries(morning)
        .where((e) => _skel(e['note'] ?? '').contains('اذا اصبح'));
    expect(dayOnly.length, 3);
    expect(
        entries(evening)
            .where((e) => _skel(e['note'] ?? '').contains('اذا امسي'))
            .length,
        1);
    final fajrMaghrib = entries(after).firstWhere((e) =>
        _skel(e['note'] ?? '').contains('المغرب') &&
        _skel(e['note']).contains('الصبح'));
    expect(fajrMaghrib['repeat'], 10);
    final fajr = entries(after)
        .firstWhere((e) => _skel(e['note'] ?? '').contains('صلاه الفجر'));
    expect(_skel(fajr['text']), contains('علما نافعا'));
  });

  test('alternative or ambiguous counts carry no numeric count', () {
    final alt = entries(morning).firstWhere(
        (e) => _skel(e['note'] ?? '').contains('مره واحده عند الكسل'));
    expect(alt.containsKey('repeat'), isFalse);
    final opening = entries(prayer).firstWhere(
        (e) => _skel(e['text']).startsWith('الله اكبر كبيرا'));
    expect(opening.containsKey('repeat'), isFalse);
    expect(_skel(opening['note']), contains('ثلاثا'));
  });

  test('prayer entries keep their specific context', () {
    const titles = <int, String>{
      16: 'الاستفتاح',
      17: 'الركوع',
      18: 'الرفع من الركوع',
      19: 'السجود',
      20: 'الجلسه بين السجدتين',
      21: 'سجود التلاوه',
      22: 'التشهد',
      23: 'الصلاه علي النبي',
      24: 'الدعاء بعد التشهد الاخير قبل السلام',
    };
    for (final e in entries(prayer)) {
      final first = _skel((e['note'] as String).split('\n').first);
      expect(first, contains(titles[chapter(e)]!), reason: '${e['text']}');
    }
  });

  test('references stay internal; hadith references never reach the text', () {
    final withRef = all.where((e) => e.containsKey('ref')).length;
    expect(withRef, greaterThan(100));
    final forbidden = RegExp(r'أخرجه|رواه|برقم|صحيح (?:البخاري|مسلم)');
    for (final e in all) {
      for (final field in ['text', 'note']) {
        final v = e[field] as String? ?? '';
        expect(v, isNot(matches(forbidden)), reason: v);
        expect(v, isNot(matches(RegExp(r'[0-9٠-٩]'))), reason: v);
        expect(v, isNot(contains('  ')));
        expect(v, isNot(contains('@@')));
      }
    }
    final tahlil = entries(after).first;
    expect(tahlil['ref'], contains('حاشية'));
  });

  test('Quranic entries are Tanzil text without a leading basmala', () {
    final quls = all.where((e) =>
        RegExp(r'القرآن الكريم 11[234]:').hasMatch(e['source'] as String));
    expect(quls, isNotEmpty);
    for (final e in quls) {
      final t = e['text'] as String;
      expect(t, startsWith('{'));
      expect(t, endsWith('}'));
      expect(_skel(t), startsWith('{قل'));
    }
  });
}
