import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'announcements.dart';
import 'ask_bot.dart';
import 'l10n.dart';
import 'look.dart';
import 'page_bar.dart';
import 'system_bars.dart';

/// The provider this phone's Ask asks (obf-1192, ADR 0063), from Settings
/// ▸ Ask ▸ Provider and from the Ask page while it cannot ask, as the
/// desktop's provider card in its AI settings: the protocol, the base
/// URL of an OpenAI-compatible provider with its error under it, the
/// model, the API key hidden as it is typed with a button that shows it,
/// and that the key stays on this phone; for an OpenAI-compatible
/// provider "Let the model think" (#318), and for every provider "Let Ask
/// change your Notes", off at first (obf-1288). What is typed is kept at once
/// for Ask and, a moment later and on leaving, in the phone's secure
/// storage; one the storage did not keep is announced at the top.
class AskBotScreen extends StatefulWidget {
  final AskBotStore bot;

  const AskBotScreen({super.key, required this.bot});

  @override
  State<AskBotScreen> createState() => _AskBotScreenState();
}

class _AskBotScreenState extends State<AskBotScreen> {
  final _url = TextEditingController();
  final _model = TextEditingController();
  final _key = TextEditingController();

  /// The entry as typed; null until it was read.
  AskBot? _bot;
  var _showKey = false;
  Timer? _saving;

  /// Where a storage that did not keep the entry is announced; read
  /// while the page stands, as it saves once more when it goes.
  Announcements? _announcements;
  String _notSaved = '';

  static const _saveAfter = Duration(milliseconds: 600);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _announcements = AnnouncementsScope.of(context);
    _notSaved = context.t.phoneAskBotNotSaved;
  }

  @override
  void dispose() {
    if (_saving != null) _save();
    _url.dispose();
    _model.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final bot = await widget.bot.read();
    if (!mounted) return;
    setState(() {
      _bot = bot;
      _fill(bot.provider);
    });
  }

  /// The fields of [provider], its base URL and model empty where they
  /// are the defaults, which the fields show as their hints, as the
  /// desktop's card does.
  void _fill(AskProvider provider) {
    final anthropic = provider.protocol == AskProtocol.anthropic;
    _url.text = anthropic || provider.url == openAiUrl ? '' : provider.url;
    _model.text = anthropic && provider.model == anthropicModel
        ? ''
        : provider.model;
    _key.text = provider.key;
  }

  /// The chosen protocol's provider as the fields have it.
  AskProvider _entered(AskBot bot) => AskProvider.entered(
    bot.protocol,
    url: _url.text,
    model: _model.text,
    key: _key.text,
    thinks: bot.openai.thinks,
  );

  void _changed(AskBot bot) {
    setState(() => _bot = bot);
    widget.bot.keep(bot);
    _saving?.cancel();
    _saving = Timer(_saveAfter, _save);
  }

  void _typed() {
    final bot = _bot;
    if (bot != null) _changed(bot.withProvider(_entered(bot)));
  }

  /// Another protocol: what was typed for the one before stays with it.
  void _choose(AskProtocol protocol) {
    final bot = _bot;
    if (bot == null) return;
    final chosen = bot.withProvider(_entered(bot)).choose(protocol);
    _fill(chosen.provider);
    _changed(chosen);
  }

  void _think(bool on) {
    final bot = _bot;
    if (bot == null) return;
    final entered = _entered(bot);
    _changed(
      bot.withProvider(
        AskProvider(
          protocol: entered.protocol,
          url: entered.url,
          model: entered.model,
          key: entered.key,
          thinks: on,
        ),
      ),
    );
  }

  void _allowChanges(bool on) {
    final bot = _bot;
    if (bot != null) _changed(bot.withProvider(_entered(bot)).allowChanges(on));
  }

  /// Keeps the entry in the secure storage; one it did not keep is
  /// announced.
  void _save() {
    _saving?.cancel();
    _saving = null;
    final bot = _bot;
    if (bot == null) return;
    final announcements = _announcements;
    final notSaved = _notSaved;
    unawaited(
      widget.bot.write(bot).then((kept) {
        if (!kept) announcements?.announce(notSaved);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final bot = _bot;
    final theme = Theme.of(context);
    final weak = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Scaffold(
      appBar: pageBar(context, title: t.phoneAskProvider),
      body: bot == null
          ? const SizedBox.shrink()
          : ListView(
              key: const ValueKey('ask-bot'),
              padding: clearOfSystemBars(context, const EdgeInsets.all(16)),
              children: [
                Text(t.phoneAskBotIntro),
                const SizedBox(height: 8),
                RadioColumn<AskProtocol>(
                  value: bot.protocol,
                  onChanged: _choose,
                  options: [
                    RadioOption(
                      key: const ValueKey('ask-bot-anthropic'),
                      value: AskProtocol.anthropic,
                      title: Text(t.phoneAskBotAnthropic),
                    ),
                    RadioOption(
                      key: const ValueKey('ask-bot-openai'),
                      value: AskProtocol.openai,
                      title: Text(t.phoneAskBotOpenai),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (bot.protocol == AskProtocol.openai) ...[
                  TextField(
                    key: const ValueKey('ask-bot-url'),
                    controller: _url,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (_) => _typed(),
                    decoration: InputDecoration(
                      labelText: t.phoneAskBotUrl,
                      hintText: openAiUrl,
                      helperText: t.phoneAskBotUrlDetail,
                      helperMaxLines: 4,
                      // Said whatever else is missing yet.
                      errorText: askUrlAllowed(bot.provider.url)
                          ? null
                          : t.phoneAskBotUrlBad,
                      errorMaxLines: 4,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                TextField(
                  key: const ValueKey('ask-bot-model'),
                  controller: _model,
                  autocorrect: false,
                  enableSuggestions: false,
                  onChanged: (_) => _typed(),
                  decoration: InputDecoration(
                    labelText: t.phoneAskBotModel,
                    hintText: bot.protocol == AskProtocol.anthropic
                        ? anthropicModel
                        : t.phoneAskBotModelHint,
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('ask-bot-key'),
                  controller: _key,
                  obscureText: !_showKey,
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: TextInputType.visiblePassword,
                  onChanged: (_) => _typed(),
                  decoration: InputDecoration(
                    labelText: t.phoneAskBotKey,
                    hintText: bot.protocol == AskProtocol.openai
                        ? t.phoneAskBotKeyNone
                        : null,
                    helperText: t.phoneAskBotKeyStays,
                    helperMaxLines: 4,
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      key: const ValueKey('ask-bot-key-show'),
                      tooltip: _showKey
                          ? t.phoneAskBotKeyHide
                          : t.phoneAskBotKeyShow,
                      icon: Icon(
                        _showKey
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                      onPressed: () => setState(() => _showKey = !_showKey),
                    ),
                  ),
                ),
                if (bot.protocol == AskProtocol.openai) ...[
                  const SizedBox(height: 8),
                  SwitchBelow(
                    switchKey: const ValueKey('ask-bot-thinks'),
                    padding: EdgeInsets.zero,
                    title: Text(t.phoneAskBotThinks),
                    subtitle: Text(t.phoneAskBotThinksDetail, style: weak),
                    value: bot.openai.thinks,
                    onChanged: _think,
                  ),
                ],
                const SizedBox(height: 8),
                SwitchBelow(
                  switchKey: const ValueKey('ask-bot-changes'),
                  padding: EdgeInsets.zero,
                  title: Text(t.phoneAskBotChanges),
                  subtitle: Text(t.phoneAskBotChangesDetail, style: weak),
                  value: bot.mayChange,
                  onChanged: _allowChanges,
                ),
                if (bot.mayChange && bot.protocol == AskProtocol.openai) ...[
                  const SizedBox(height: 4),
                  Text(
                    t.phoneAskBotChangesContext,
                    key: const ValueKey('ask-bot-changes-context'),
                    style: weak,
                  ),
                ],
              ],
            ),
    );
  }
}
