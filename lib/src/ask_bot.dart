import 'dart:convert';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'secrets_platform.dart';

/// The phone's bot entry (obf-1192, ADR 0063): the provider Ask asks,
/// and what was typed for each protocol, so that switching between them
/// loses no key, as the desktop keeps `ask:anthropic:*` and
/// `ask:openai:*`. This phone's alone: kept in its secure storage, never
/// synced and in no Backup. Beside each protocol's provider it keeps the
/// models taken off Ask's list of that protocol (obf-1249, ADR 0081), and
/// whether Ask may change the Notes (obf-1288), off at first.
class AskBot {
  final AskProtocol protocol;
  final AskProvider anthropic;
  final AskProvider openai;

  /// The models taken off the list Ask offers, per protocol, by name.
  final List<String> removedAnthropic;
  final List<String> removedOpenai;

  /// Whether the model may change the Notes on this phone, each change a
  /// Pending Change that waits for the user's Accept (obf-1288); off at
  /// first, and for an entry kept before.
  final bool mayChange;

  AskBot({
    this.protocol = AskProtocol.anthropic,
    AskProvider? anthropic,
    AskProvider? openai,
    this.removedAnthropic = const [],
    this.removedOpenai = const [],
    this.mayChange = false,
  }) : anthropic = anthropic ?? AskProvider.entered(AskProtocol.anthropic),
       openai = openai ?? AskProvider.entered(AskProtocol.openai);

  /// The provider Ask asks.
  AskProvider get provider =>
      protocol == AskProtocol.anthropic ? anthropic : openai;

  /// The models taken off the chosen protocol's list (obf-1249).
  List<String> get removed =>
      protocol == AskProtocol.anthropic ? removedAnthropic : removedOpenai;

  /// The entry with Ask allowed to change the Notes, or not (obf-1288).
  AskBot allowChanges(bool on) => AskBot(
    protocol: protocol,
    anthropic: anthropic,
    openai: openai,
    removedAnthropic: removedAnthropic,
    removedOpenai: removedOpenai,
    mayChange: on,
  );

  /// The entry with [protocol] chosen.
  AskBot choose(AskProtocol protocol) => _with(protocol: protocol);

  /// The entry with the chosen protocol's provider [provider].
  AskBot withProvider(AskProvider provider) => _with(
    anthropic: protocol == AskProtocol.anthropic ? provider : null,
    openai: protocol == AskProtocol.openai ? provider : null,
  );

  /// The entry with [model] asked by the chosen protocol's provider
  /// (obf-1249): picked or typed, it is back on the list if it was taken
  /// off.
  AskBot pick(String model) {
    final p = provider;
    return withProvider(
      AskProvider(
        protocol: p.protocol,
        url: p.url,
        model: model,
        key: p.key,
        thinks: p.thinks,
      ),
    )._withRemoved([
      for (final other in removed)
        if (other != model) other,
    ]);
  }

  /// The entry with [model] taken off the chosen protocol's list; the
  /// model asked stays asked.
  AskBot remove(String model) =>
      removed.contains(model) ? this : _withRemoved([...removed, model]);

  AskBot _withRemoved(List<String> models) => _with(
    removedAnthropic: protocol == AskProtocol.anthropic ? models : null,
    removedOpenai: protocol == AskProtocol.openai ? models : null,
  );

  AskBot _with({
    AskProtocol? protocol,
    AskProvider? anthropic,
    AskProvider? openai,
    List<String>? removedAnthropic,
    List<String>? removedOpenai,
  }) => AskBot(
    protocol: protocol ?? this.protocol,
    anthropic: anthropic ?? this.anthropic,
    openai: openai ?? this.openai,
    removedAnthropic: removedAnthropic ?? this.removedAnthropic,
    removedOpenai: removedOpenai ?? this.removedOpenai,
    mayChange: mayChange,
  );

  Map<String, Object?> toJson() => {
    'anthropic': anthropic.toJson(),
    'mayChange': mayChange,
    'openai': openai.toJson(),
    'protocol': protocol.name,
    'removedAnthropic': removedAnthropic,
    'removedOpenai': removedOpenai,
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
      removedAnthropic: _names(json['removedAnthropic']),
      removedOpenai: _names(json['removedOpenai']),
      mayChange: json['mayChange'] == true,
    );
  }

  /// The model names [json] lists; none where it lists none, as an entry
  /// kept before obf-1249 does.
  static List<String> _names(Object? json) =>
      json is List ? json.whereType<String>().toList() : const [];

  @override
  bool operator ==(Object other) =>
      other is AskBot &&
      other.protocol == protocol &&
      other.anthropic == anthropic &&
      other.openai == openai &&
      listEquals(other.removedAnthropic, removedAnthropic) &&
      listEquals(other.removedOpenai, removedOpenai) &&
      other.mayChange == mayChange;

  @override
  int get hashCode => Object.hash(
    protocol,
    anthropic,
    openai,
    Object.hashAll(removedAnthropic),
    Object.hashAll(removedOpenai),
    mayChange,
  );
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
