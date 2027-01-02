import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// One symbol, one meaning (obf-1423): what both apps draw stands once in
/// `docs/agents/symbols.md`.
void main() {
  final rows = [
    for (final m in RegExp(
      r'^\| `(\w+)`\s*\| (.+?)\s*\|$',
      multiLine: true,
    ).allMatches(File('docs/agents/symbols.md').readAsStringSync()))
      (symbol: m[1]!, meaning: m[2]!),
  ];
  final listed = {for (final row in rows) row.symbol};

  /// Flutter's own table, from the SDK this test runs with.
  final codepoints = () {
    final config = jsonDecode(
      File('.dart_tool/package_config.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final flutter = (config['packages'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((p) => p['name'] == 'flutter');
    final icons = File.fromUri(
      Uri.parse('${flutter['rootUri']}/lib/src/material/icons.dart'),
    ).readAsStringSync();
    return {
      for (final m in RegExp(
        r'static const IconData (\w+) = IconData\(\s*0x([0-9a-f]+)',
      ).allMatches(icons))
        m[1]!: int.parse(m[2]!, radix: 16),
    };
  }();

  test('each symbol stands once, and no two mean the same', () {
    expect(rows, isNotEmpty);
    expect(listed, hasLength(rows.length));
    expect({for (final row in rows) row.meaning}, hasLength(rows.length));
    expect({
      for (final symbol in listed) codepoints[symbol],
    }, hasLength(rows.length));
  });

  final phone = {
    for (final file in Directory('lib/src').listSync(recursive: true))
      if (file is File && file.path.endsWith('.dart'))
        for (final m in RegExp(r'\bIcons\.(\w+)').allMatches(
          // An Area's own symbols, by their keys, are the person's.
          file.readAsStringSync().replaceAll(
            RegExp(r"^  '\w+' => Icons\.\w+,$", multiLine: true),
            '',
          ),
        ))
          m[1]!,
  };
  final desktop = {
    for (final m
        in RegExp(r"pub const \w+: char = '\\u\{([0-9a-fA-F]+)\}'").allMatches(
          File('desktop/crates/oldbrainfix-gui/src/icons.rs')
              .readAsStringSync(),
        ))
      int.parse(m[1]!, radix: 16),
  }..remove(0x1f438); // The frog.

  test('the phone draws only symbols with a meaning', () {
    expect(phone.difference(listed), isEmpty);
  });

  test('the desktop draws only symbols with a meaning', () {
    final known = {for (final symbol in listed) codepoints[symbol]};
    expect([
      for (final code in desktop)
        if (!known.contains(code)) code.toRadixString(16),
    ], isEmpty);
  });

  test('no meaning is listed that neither app draws', () {
    expect([
      for (final symbol in listed)
        if (!phone.contains(symbol) && !desktop.contains(codepoints[symbol]))
          symbol,
    ], isEmpty);
  });
}
