/// Fuzz target of the Imports' document readers (paxel/gates `fuzz.yml`,
/// stack `dart`; obf-1252): `dart run fuzz/import_formats.dart <seconds>`.
///
/// An Import reads AsciiDoc, Org, reStructuredText and HTML files of
/// another tool (ADR 0036): text from outside the app. For the given time
/// this feeds `ImportFormats.read` random and mutated documents of every
/// format and checks that each one is read without an exception and into
/// text without a lone surrogate. The first document that breaks that is
/// written to `fuzz/artifacts/import_formats/crash-<sha256>`, its format's
/// name on the first line, and the run exits with 1.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

/// Documents the readers know, one or more per format, to mutate.
const Map<ImportFormat, List<String>> _seeds = {
  ImportFormat.asciiDoc: [
    '= Title\n\n== Part\n\n*bold* _italic_ `code` https://example.org[link]\n',
    '* one\n** two\n. first\n\n[source,rust]\n----\nfn main() {}\n----\n',
    '|===\n| a | b\n| c | d\n|===\n\nNOTE: a note\n\ninclude::other.adoc[]\n',
  ],
  ImportFormat.org: [
    '* Heading\n** Sub\n*bold* /italic/ +strike+ ~code~ [[https://example.org][link]]\n',
    '- item\n  - inner\n1. first\n#+BEGIN_SRC python\nprint(1)\n#+END_SRC\n',
    '| a | b |\n|---+---|\n| c | d |\n#+TITLE: x\n',
  ],
  ImportFormat.restructuredText: [
    'Title\n=====\n\nPart\n----\n\n**bold** *italic* ``code`` `link <https://example.org>`_\n',
    '- one\n- two\n\n#. first\n\n.. code-block:: rust\n\n   fn main() {}\n',
    '+---+---+\n| a | b |\n+===+===+\n| c | d |\n+---+---+\n\n.. note:: x\n',
  ],
  ImportFormat.html: [
    '<html><head><title>T</title></head><body><h1>Head</h1><p><b>b</b> <i>i</i>'
        ' <a href="https://example.org">l</a></p></body></html>',
    '<ul><li>one<ul><li>two</li></ul></li></ul><pre><code>x &lt; y</code></pre>'
        '<script>alert(1)</script><style>p{}</style>',
    '<table><tr><th>a</th><th>b</th></tr><tr><td>c</td><td>d</td></tr></table>'
        '<img alt="pic" src="x.png"><blockquote>q</blockquote>&amp;&#x41;&#65;',
  ],
};

/// Characters the readers treat as marks, more likely than any other.
const String _marks = '*_/+~=`|-.#:[]<>()&;!"\'\\\n\t ';

String _mutate(Random random, String text) {
  final units = text.codeUnits.toList();
  for (var i = random.nextInt(8); i >= 0; i--) {
    final at = units.isEmpty ? 0 : random.nextInt(units.length + 1);
    switch (random.nextInt(5)) {
      case 0 when units.isNotEmpty && at < units.length:
        units.removeAt(at);
      case 1:
        units.insert(at, _marks.codeUnitAt(random.nextInt(_marks.length)));
      case 2:
        units.insert(at, random.nextInt(0x10000));
      case 3 when units.isNotEmpty:
        final from = random.nextInt(units.length);
        final to = min(units.length, from + random.nextInt(32));
        units.insertAll(at, units.sublist(from, to));
      default:
        units.insert(at, random.nextInt(0x80));
    }
  }
  return String.fromCharCodes(units);
}

String _random(Random random) => String.fromCharCodes(
  List.generate(random.nextInt(256), (_) {
    final pick = random.nextInt(4);
    if (pick == 0) return random.nextInt(0x10000);
    if (pick == 1) return random.nextInt(0x80);
    return _marks.codeUnitAt(random.nextInt(_marks.length));
  }),
);

String _document(Random random, ImportFormat format) {
  final seeds = _seeds[format] ?? const <String>[];
  if (seeds.isEmpty || random.nextInt(4) == 0) return _random(random);
  var text = seeds[random.nextInt(seeds.length)];
  for (var i = random.nextInt(3); i >= 0; i--) {
    text = _mutate(random, text);
  }
  return text;
}

/// Whether [text] holds a surrogate without its pair.
bool _loneSurrogate(String text) {
  final units = text.codeUnits;
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    if (unit >= 0xD800 && unit <= 0xDBFF) {
      final next = i + 1 < units.length ? units[i + 1] : 0;
      if (next < 0xDC00 || next > 0xDFFF) return true;
      i++;
    } else if (unit >= 0xDC00 && unit <= 0xDFFF) {
      return true;
    }
  }
  return false;
}

/// The problem with reading [text] as [format], or null when there is none.
String? _check(ImportFormat format, String text) {
  final read = ImportFormats.read(format, text);
  if (_loneSurrogate(text)) return null;
  if (_loneSurrogate(read.text) || _loneSurrogate(read.title)) {
    return 'a lone surrogate in what was read';
  }
  return null;
}

void _crash(ImportFormat format, String text, Object problem) {
  final saved = '${format.name}\n$text';
  final bytes = utf8.encode(saved);
  final digest = sha256.convert(bytes);
  final file = File('fuzz/artifacts/import_formats/crash-$digest')
    ..createSync(recursive: true)
    ..writeAsBytesSync(bytes);
  stderr.writeln('${file.path}: $problem');
  exitCode = 1;
}

void main(List<String> arguments) {
  final seconds = arguments.isEmpty ? 10 : int.parse(arguments.first);
  final random = Random.secure();
  final end = DateTime.now().add(Duration(seconds: seconds));
  var runs = 0;
  while (DateTime.now().isBefore(end)) {
    final format =
        ImportFormat.values[random.nextInt(ImportFormat.values.length)];
    final text = _document(random, format);
    runs++;
    try {
      final problem = _check(format, text);
      if (problem != null) return _crash(format, text, problem);
    } on Object catch (e) {
      return _crash(format, text, e);
    }
  }
  stdout.writeln('$runs documents in $seconds s, no failure');
}
