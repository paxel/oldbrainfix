import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'secrets_platform.dart';

/// The phone's bot entry (obf-1192, ADR 0063): the provider Ask asks,
/// and what was typed for each protocol, so that switching between them
/// loses no key, as the desktop keeps `ask:anthropic:*` and
/// `ask:openai:*`. This phone's alone: kept in its secure storage, never
/// synced and in no Backup.
class AskBot {
  final AskProtocol protocol;
  final AskProvider anthropic;
  final AskProvider openai;

  AskBot({
    this.protocol = AskProtocol.anthropic,
    AskProvider? anthropic,
    AskProvider? openai,
  }) : anthropic = anthropic ?? AskProvider.entered(AskProtocol.anthropic),
       openai = openai ?? AskProvider.entered(AskProtocol.openai);

  /// The provider Ask asks.
  AskProvider get provider =>
      protocol == AskProtocol.anthropic ? anthropic : openai;

  /// The entry with [protocol] chosen.
  AskBot choose(AskProtocol protocol) =>
      AskBot(protocol: protocol, anthropic: anthropic, openai: openai);

  /// The entry with the chosen protocol's provider [provider].
  AskBot withProvider(AskProvider provider) => AskBot(
    protocol: protocol,
    anthropic: protocol == AskProtocol.anthropic ? provider : anthropic,
    openai: protocol == AskProtocol.openai ? provider : openai,
  );

  Map<String, Object?> toJson() => {
    'anthropic': anthropic.toJson(),
    'openai': openai.toJson(),
    'protocol': protocol.name,
  };

  /// The entry [json] keeps; a fresh one for none or one that cannot be
  /// read.
  static AskBot fromJson(Object? json) {
    if (json is! Map) return AskBot();
    final protocol = json['protocol'];
    return AskBot(
      protocol: AskProtocol.fromName(protocol is String ? protocol : null),
      anthropic: AskProvider.fromJson(json['anthropic']),
      openai: AskProvider.fromJson(json['openai']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AskBot &&
      other.protocol == protocol &&
      other.anthropic == anthropic &&
      other.openai == openai;

  @override
  int get hashCode => Object.hash(protocol, anthropic, openai);
}

/// Where the phone keeps its [AskBot]: one secret of [SecretsPlatform],
/// read once and then kept in memory; writes go one after another, and
/// a read waits for those before it.
class AskBotStore {
  final SecretsPlatform secrets;

  AskBotStore(this.secrets);

  static const _name = 'ask-bot';

  AskBot? _bot;
  Future<void> _writes = Future.value();

  /// The entry kept, a fresh one while none is.
  Future<AskBot> read() async {
    await _writes;
    if (_bot case final bot?) return bot;
    AskBot bot;
    try {
      final kept = await secrets.read(_name);
      bot = kept == null ? AskBot() : AskBot.fromJson(jsonDecode(kept));
    } on FormatException {
      bot = AskBot();
    }
    return _bot ??= bot;
  }

  /// Makes [bot] the entry [read] gives, while it is typed; [write]
  /// keeps it.
  void keep(AskBot bot) => _bot = bot;

  /// Keeps [bot]; whether it was kept. It is the entry [read] gives from
  /// now on either way, so that nothing typed is lost while the app
  /// runs.
  Future<bool> write(AskBot bot) {
    _bot = bot;
    final done = _writes.then(
      (_) => secrets.write(_name, jsonEncode(bot.toJson())),
    );
    _writes = done.then((_) {}, onError: (Object _) {});
    return done.catchError((Object _) => false);
  }
}

/// The app's [AskBotStore] for the screens below it.
class AskBotScope extends InheritedWidget {
  final AskBotStore bot;

  const AskBotScope({super.key, required this.bot, required super.child});

  /// The app's [AskBotStore]; one that keeps nothing where none is
  /// given.
  static AskBotStore of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AskBotScope>()?.bot ?? _none;

  static final _none = AskBotStore(const NoSecrets());

  @override
  bool updateShouldNotify(AskBotScope oldWidget) => bot != oldWidget.bot;
}
