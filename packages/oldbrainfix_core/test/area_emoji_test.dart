import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:test/test.dart';

/// One emoji as the symbol of an Area or a Topic (obf-1426).
void main() {
  test('one emoji of every kind is taken', () {
    for (final emoji in [
      '🚀',
      '🇩🇪',
      '👨‍👩‍👧',
      '👍🏽',
      '❤\u{FE0F}',
      '1\u{FE0F}\u{20E3}',
      '🏴\u{E0067}\u{E0062}\u{E0073}\u{E0063}\u{E0074}\u{E007F}',
    ]) {
      expect(areaEmoji(emoji), emoji);
      expect(areaEmoji(' $emoji\n'), emoji);
    }
    // Shown as text unless the selector asks for the emoji.
    expect(areaEmoji('❤'), '❤\u{FE0F}');
    expect(areaEmoji('1\u{20E3}'), '1\u{FE0F}\u{20E3}');
  });

  test('anything else is none', () {
    for (final text in [
      '',
      ' ',
      'a',
      '1',
      '🚀🐸',
      '🚀a',
      '🇩',
      '🇩🇪🇫🇷',
      '🚀\u{200D}',
    ]) {
      expect(areaEmoji(text), isNull, reason: text);
    }
  });

  test('a place keeps an emoji and refuses other text', () {
    final store = Store.inMemory();
    addTearDown(store.close);
    final places = Places(store);
    final area = places.addArea('Home');
    final topic = places.addTopic(area.id, 'Post');
    places.setIcon(area.id, '❤');
    places.setTopicIcon(topic.id, '🇩🇪');
    expect(places.areaById(area.id)?.icon, '❤\u{FE0F}');
    expect(places.topicById(topic.id)?.icon, '🇩🇪');
    expect(() => places.setIcon(area.id, '🚀🐸'), throwsArgumentError);
    expect(() => places.setTopicIcon(topic.id, 'ab'), throwsArgumentError);
    expect(places.areaById(area.id)?.icon, '❤\u{FE0F}');
  });
}
