import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

/// A rich paste as Markdown (obf-1174); the fixture `html_markdown.json`
/// holds these cases for the desktop core.
void main() {
  String? md(String html, [String text = '']) =>
      FileTexts.pastedMarkdown(html, text);

  test('bold, italic, struck through, code and a link', () {
    expect(
      md(
        '<p>A <b>bold</b> and <i>italic</i> <s>gone</s> '
        '<code>x = 1</code> <a href="https://example.org">link</a>.</p>',
      ),
      'A **bold** and *italic* ~~gone~~ `x = 1` '
      '[link](https://example.org).',
    );
  });

  test('headings, lists and a nested list', () {
    expect(
      md(
        '<h1>Title</h1><h3>Small</h3>'
        '<ul><li>one</li><li>two<ul><li>deeper</li></ul></li></ul>'
        '<ol><li>first<li>second</ol>',
      ),
      '# Title\n## Small\n- one\n- two\n  - deeper\n1. first\n1. second',
    );
  });

  test('a table with a header row and a spanned cell', () {
    expect(
      md(
        '<table><tr><th>Name</th><th>Age</th></tr>'
        '<tr><td colspan="2">Both <b>x</b></td></tr>'
        '<tr><td>Ann</td><td><code>a|b</code></td></tr></table>',
      ),
      '| Name | Age |\n| --- | --- |\n| Both **x** |  |\n'
      '| Ann | `a\\|b` |',
    );
  });

  test('a code block keeps its lines and spaces', () {
    expect(
      md('<p>Run:</p><pre><code>\nif x:\n    y()\n```\n</code></pre>'),
      'Run:\n````\nif x:\n    y()\n```\n````',
    );
  });

  test('Google Docs: a normal-weight <b> around bold spans', () {
    expect(
      md(
        '<meta charset="utf-8"><b style="font-weight:normal;" '
        'id="docs-internal-guid-1"><p dir="ltr"><span style="font-weight:700;">'
        'Strong</span><span style="font-weight:400;"> words</span></p></b>',
      ),
      '**Strong** words',
    );
  });

  test("Word: list paragraphs, its marks and its head left out", () {
    const word =
        '<html><head><style>p {margin:0}</style><title>x</title></head>'
        '<body lang=DE><p class=MsoNormal><b>Plan</b><o:p></o:p></p>'
        "<p class=MsoListParagraphCxSpFirst style='mso-list:l0 level1 lfo1'>"
        "<![if !supportLists]><span>1.<span>&nbsp;&nbsp; </span></span>"
        '<![endif]>Eggs<o:p></o:p></p>'
        "<p class=MsoListParagraphCxSpLast style='mso-list:l0 level2 lfo1'>"
        "<![if !supportLists]><span style='font-family:\"Courier New\"'>o"
        '<span>&nbsp; </span></span><![endif]>Milk</p>'
        '<p class=MsoNormal>&nbsp;</p><p class=MsoNormal>Gr&uuml;&szlig;e</p>'
        '</body></html>';
    expect(md(word), '**Plan**\n1. Eggs\n  - Milk\n\nGrüße');
  });

  test('Teams: breaks in a div, marks escaped', () {
    expect(
      md(
        '<div><div>Hi *all*<br>see <em>this</em><br></div>'
        '<div><br></div><div>bye</div></div>',
      ),
      'Hi \\*all\\*\nsee *this*\n\nbye',
    );
  });

  test('no format kept: the text is pasted as it is', () {
    expect(md('<p>Just <span>words</span></p>'), isNull);
    expect(md('<p><u>under</u> <img src="x.png"></p>'), isNull);
  });

  test("this app's own copy is pasted as its Markdown", () {
    const text = '**bold** and ==marked==';
    expect(md(Markdown.html(text), text), isNull);
    expect(
      md('<html><body>${Markdown.html(text)}</body></html>', text),
      isNull,
    );
  });

  test('a script, a comment and a stray < stay out of the words', () {
    expect(
      md(
        '<script>if (a < b) document.write("<b>x</b>")</script>'
        '<!-- <b>no</b> --><p>1 < 2 and <strong>yes</strong> &amp; '
        '&unknown;</p>',
      ),
      '1 < 2 and **yes** & &unknown;',
    );
  });
}
