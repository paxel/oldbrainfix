import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import 'announcements.dart';
import 'app_links.dart';
import 'app_lock.dart';
import 'ask_bot.dart';
import 'ask_bot_screen.dart';
import 'ask_changes_view.dart';
import 'bundle_platform.dart';
import 'covered_text.dart';
import 'crash_guard.dart' show mailBodyLimit, mailUri;
import 'failure_dialog.dart';
import 'l10n.dart';
import 'look.dart';
import 'merge_into_screen.dart';
import 'page_bar.dart';
import 'pictograms.dart';
import 'routine_editor_screen.dart' show deviceWallClock;
import 'setting_badges.dart';
import 'spotlight.dart';
import 'system_bars.dart';
import 'tap_mark.dart';
import 'text_marks_view.dart';

/// Opens the Ask page, asking the provider entered on this phone
/// (obf-1192, ADR 0063) through [transport], the network unless a test
/// hands in another; Report answer opens its mail through [mail] and
/// names the [version] (obf-1193).
Future<void> openAsk(
  BuildContext context,
  Store store, {
  AskTransport transport = const WebTransport(),
  Future<bool> Function(Uri url) mail = openMail,
  Future<String> Function() version = readAppVersion,
}) {
  final bot = AskBotScope.of(context);
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => AskScreen(
        store: store,
        bot: bot,
        transport: transport,
        mail: mail,
        version: version,
      ),
    ),
  );
}

/// Opens [url], a `mailto:` link, in the mail app; false when none took
/// it.
Future<bool> openMail(Uri url) async {
  try {
    return await launchUrl(url);
  } catch (_) {
    return false;
  }
}

/// This app's version and build, "unknown" where it cannot be read.
Future<String> readAppVersion() async {
  try {
    final info = await PackageInfo.fromPlatform();
    return '${info.version}+${info.buildNumber}';
  } catch (_) {
    return 'unknown';
  }
}

/// The subject of Report answer's mail (obf-1193).
const askReportSubject = 'Old Brain Fix: an answer of Ask';

/// The model badge's icon over the question field (obf-1346).
const askModelIcon = Icons.psychology;

/// Report answer's mail to the developer (obf-1193): the question, the
/// answer, the provider, the model and the app's [version], nothing
/// else. The whole link stays within [limit] characters, as mail apps
/// cap it: a longer answer is cut with "…" and the mail says so; a
/// question longer than a third of the link is cut with "…" first.
Uri askReportMail({
  required String question,
  required String answer,
  required String provider,
  required String model,
  required String version,
  int limit = mailBodyLimit,
}) {
  final asked = _encodedCut(question.trim(), limit ~/ 3);
  String body(String answer, {required bool cut}) => [
    'Question:\n$asked',
    'Answer:\n$answer',
    if (cut) 'The answer is cut to fit into this mail.',
    'Provider: $provider\nModel: $model\nVersion: $version',
  ].join('\n\n');
  final whole = answer.trim();
  final full = mailUri(askReportSubject, body(whole, cut: false));
  if (full.toString().length <= limit) return full;
  // The longest start of the answer that fits, whole characters only.
  final runes = whole.runes.toList();
  Uri cutAt(int n) => mailUri(
    askReportSubject,
    body('${String.fromCharCodes(runes.take(n))}…', cut: true),
  );
  var low = 0;
  var high = runes.length;
  while (low < high) {
    final middle = (low + high + 1) ~/ 2;
    if (cutAt(middle).toString().length <= limit) {
      low = middle;
    } else {
      high = middle - 1;
    }
  }
  return cutAt(low);
}

/// [text] cut with "…" to the longest start whose link-encoded form
/// fits into [room] characters, whole characters only.
String _encodedCut(String text, int room) {
  bool fits(String s) => Uri.encodeComponent(s).length <= room;
  if (fits(text)) return text;
  final runes = text.runes.toList();
  String cutAt(int n) => '${String.fromCharCodes(runes.take(n))}…';
  var low = 0;
  var high = runes.length;
  while (low < high) {
    final middle = (low + high + 1) ~/ 2;
    if (fits(cutAt(middle))) {
      low = middle;
    } else {
      high = middle - 1;
    }
  }
  return cutAt(low);
}

/// A question not answered (#317): why, how to fix it, and what the
/// provider said, which Details shows with Report.
class _Failed {
  final String question;
  final String cause;
  final String fix;
  final String details;

  const _Failed(this.question, this.cause, this.fix, this.details);
}

/// A question asked and its answer.
class _Asked {
  final String question;
  final AskAnswer answer;

  /// The Notes its answer links that this phone shows, by id with their
  /// first lines.
  final List<(String, String)> sources;

  /// The other Notes the model read for it that this phone shows, in the
  /// order read: "Also read" (#314).
  final List<(String, String)> alsoRead;

  /// The provider that answered it and its model, which Report answer
  /// names.
  final String provider;
  final String model;

  /// The Note it was kept as.
  String? kept;

  /// The Note it was added to last with Add to Note… (#316), by id with
  /// its first line.
  (String, String)? added;

  /// The tool calls that changed something for it (obf-1418).
  final List<String> changes;

  _Asked(
    this.question,
    this.answer,
    this.sources,
    this.alsoRead,
    this.provider,
    this.model, {
    this.changes = const [],
  });

  /// It as this phone keeps it (obf-1228).
  AskThreadEntry get entry => AskThreadEntry(
    question: question,
    answer: answer,
    provider: provider,
    model: model,
    kept: kept,
    added: added?.$1,
    changes: changes,
  );
}

/// What the page shows above its answers: nothing while the phone's
/// provider is read, the permission, or in [ready] the question field,
/// which says what the provider lacks while it cannot be asked.
enum _Phase { reading, consent, ready }

/// Ask, from the Agenda's bar (#267, obf-1192, ADR 0063): the phone asks
/// the provider entered under Provider, the gear in its bar, directly,
/// and answers the model's read tools from its own Notes, nothing Hidden
/// from AI among them; the answer links the Notes it came from, which
/// open here. Before the first question to a provider the page names it
/// and what is sent, and asks the user's permission (App Store guideline
/// 5.1.2(i)); a provider, address or model the user did not allow is
/// asked about again, and nothing is sent before.
/// The questions stand as a thread, the oldest first, the question field
/// under it (#315); each has Edit, which puts it into the field to ask
/// again. A follow-up is asked after the earlier answers. The thread is
/// kept on this phone through leaving the page and a restart until Start
/// over drops it (obf-1228). Keep as Note saves a question and its answer
/// as a Markdown Note in Unsorted, with no Nudge; Add to Note… adds the same
/// to a Note picked as a Section, and Copy text and Share to an app hand
/// the answer on as Markdown (#316); Report answer opens the mail app with
/// a mail to the developer that holds the question, the answer, the
/// provider and its model, which the user still sends or discards
/// (obf-1193). While the provider cannot be asked,
/// the field says why and what to do, and Set up provider opens its page.
/// Above the field a row of setting badges (obf-1346): the model asked,
/// whose tap opens those the provider lists, each with an x that takes it
/// off this list on this phone, and "Other model…" to type one; the model
/// picked or typed is the provider's model from then on (obf-1249, ADR
/// 0081). The list is asked for only with Ask on, once the user allowed
/// the provider. Beside it whether Ask may change the Notes (obf-1288),
/// switched with one tap.
/// While a question runs, a status line under it says whom it asks and
/// how many Notes were read, with Stop (#317). A question not answered
/// goes back into the field, and its cause and fix stay under it until
/// the next is asked.
class AskScreen extends StatefulWidget {
  final Store store;
  final AskBotStore bot;

  /// How the questions reach the provider: the network, or a test's fake.
  final AskTransport transport;

  /// This phone's clock as the tools and the question tell the time.
  final WallClock wall;

  /// Opens Report answer's mail; false when no app took it.
  final Future<bool> Function(Uri url) mail;

  /// The app's version, which Report answer's mail names.
  final Future<String> Function() version;

  const AskScreen({
    super.key,
    required this.store,
    required this.bot,
    this.transport = const WebTransport(),
    this.wall = deviceWallClock,
    this.mail = openMail,
    this.version = readAppVersion,
  });

  @override
  State<AskScreen> createState() => _AskScreenState();
}

class _AskScreenState extends State<AskScreen> {
  final _question = TextEditingController();
  late final _focus = FocusNode(onKeyEvent: _arrow);
  final _scroll = ScrollController();

  /// The questions asked on this phone, the oldest first (obf-1231).
  var _history = const <String>[];

  /// Where Up and Down stand in [_history] (obf-1231): 0 the empty field
  /// under what was typed, 1 what was typed ([_draft]), and 1 + n the
  /// n-th newest question asked.
  var _step = 1;
  var _draft = '';

  /// The newest entry of the thread, which a question asked or come back
  /// scrolls to (#315).
  final _newest = GlobalKey();
  var _phase = _Phase.reading;
  AskProvider? _provider;

  /// The question waiting for its answer, and what tells it from one
  /// asked after it.
  String? _asking;
  Object? _askingId;

  /// How many Notes the model read for it so far (#317).
  var _read = 0;

  /// The last question not answered, until the next is asked (#317).
  _Failed? _failed;

  /// The first changes that wait elsewhere than under the newest answer.
  final _elsewhere = GlobalKey();

  /// The questions answered, the oldest first (#315).
  final _asked = <_Asked>[];

  /// Whether the thread kept on this phone was read (obf-1228).
  var _restored = false;

  /// The earlier chats kept on this phone, the one left last first
  /// (obf-1232).
  var _chats = const <List<AskThreadEntry>>[];

  /// Whether Ask may change the Notes (obf-1288), as its badge shows it
  /// (obf-1346).
  var _mayChange = false;

  /// The models the provider listed, the provider they were listed for
  /// by protocol, address and key, and what tells the newest listing
  /// from one asked before it.
  var _listed = const <String>[];
  (AskProtocol, String, String)? _listedFor;
  Object? _listingId;

  /// The models taken off the list on this phone, of the provider's
  /// protocol.
  var _removed = const <String>[];

  /// The models the model badge's list offers, which an open list
  /// follows as the provider's list comes in and models are taken off.
  final _offered = ValueNotifier(const <String>[]);

  @override
  void initState() {
    super.initState();
    unawaited(_look());
  }

  @override
  void dispose() {
    // A question still running stops at its next round.
    _askingId = null;
    _question.dispose();
    _focus.dispose();
    _scroll.dispose();
    _offered.dispose();
    super.dispose();
  }

  /// Reads the provider entered on this phone, and the first time the
  /// thread kept on it.
  Future<void> _look() async {
    final bot = await widget.bot.read();
    if (!mounted) return;
    setState(() {
      _show(bot.provider);
      _removed = bot.removed;
      _mayChange = bot.mayChange;
      if (!_restored) _restore();
    });
    _offer();
    _toNewest();
    unawaited(_listModels());
  }

  /// The thread as this phone kept it (obf-1228), the Notes now Hidden
  /// from AI or gone left out by the core.
  void _restore() {
    _restored = true;
    _history = widget.store.askHistory();
    _chats = widget.store.askChats();
    _showThread(widget.store.askThread());
  }

  /// Shows [thread] as the thread, in place of the one shown.
  void _showThread(List<AskThreadEntry> thread) {
    _asked.clear();
    final notes = Notes(widget.store);
    for (final entry in thread) {
      final answer = entry.answer;
      final asked = _Asked(
        entry.question,
        answer,
        _sources(answer.notes),
        _sources(answer.alsoRead),
        entry.provider,
        entry.model,
        changes: entry.changes,
      )..kept = entry.kept;
      if (entry.added case final id?) {
        final into = notes.byId(id);
        asked.added = (id, into == null ? id : _title(into));
      }
      _asked.add(asked);
    }
  }

  /// Keeps the thread on this phone as it stands (obf-1228).
  void _keepThread() =>
      widget.store.keepAskThread([for (final asked in _asked) asked.entry]);

  /// Shows [provider]: asked about first, unless the user allowed it or
  /// it cannot be asked yet, which the field says.
  void _show(AskProvider provider) {
    _provider = provider;
    // Another provider's list is not this one's.
    if (_listedFor != _identity(provider)) _listed = const [];
    _offer();
    _phase = provider.unready != null || widget.store.askAllowed(provider)
        ? _Phase.ready
        : _Phase.consent;
  }

  void _allow() {
    final provider = _provider;
    if (provider == null) return;
    widget.store.allowAsking(provider);
    setState(() => _phase = _Phase.ready);
    _focus.requestFocus();
    unawaited(_listModels());
  }

  /// The provider a list of models belongs to: its model plays no part.
  static (AskProtocol, String, String) _identity(AskProvider provider) =>
      (provider.protocol, provider.url, provider.key);

  /// Asks the provider for its models in the background (obf-1249): only
  /// with Ask on, an address and key it may be asked with, and once the
  /// user allowed it, as nothing goes to a provider before. A failure
  /// leaves the list empty, the name to be typed.
  Future<void> _listModels() async {
    final provider = _provider;
    final store = widget.store;
    if (provider == null ||
        !store.askOn ||
        provider.unlisted != null ||
        !store.askAllowed(provider)) {
      return;
    }
    final id = Object();
    _listingId = id;
    List<String> models;
    try {
      models = await listAskModels(provider, widget.transport);
    } on Exception {
      models = const [];
    }
    if (!mounted || !identical(_listingId, id)) return;
    setState(() {
      _listed = models;
      _listedFor = _identity(provider);
    });
    _offer();
  }

  /// Makes [picked], picked on the model badge's list or typed into its
  /// "Other model…" (obf-1249, obf-1346), the model asked from now on: the
  /// provider's model, kept on this phone and back on the list if it was
  /// taken off. A name typed empty picks nothing.
  Future<void> _pickModel(String picked) async {
    final model = picked.trim();
    if (model.isEmpty) return;
    final bot = await widget.bot.read();
    if (!mounted) return;
    // The model asked and on the list: nothing to pick.
    if (model == bot.provider.model && !bot.removed.contains(model)) return;
    final next = bot.pick(model);
    setState(() {
      _provider = next.provider;
      _removed = next.removed;
    });
    _offer();
    _keepBot(next);
  }

  /// Takes [model] off the list on this phone (obf-1249); asked, it stays
  /// asked.
  Future<void> _removeModel(String model) async {
    final bots = widget.bot;
    final bot = await bots.read();
    if (!mounted) return;
    final next = bot.remove(model);
    setState(() => _removed = next.removed);
    _offer();
    _keepBot(next);
  }

  /// What the model badge's list offers now: the models the provider
  /// listed that were not taken off (obf-1249).
  void _offer() => _offered.value = offeredAskModels(_listed, _removed);

  /// The model badge's list (obf-1346), in the badge's dialog as the Note
  /// editor's kind opens: the models the provider lists that were not
  /// taken off, the one asked marked, each with its x, then "Other
  /// model…" to type a name; a tap or a name typed picks it and closes.
  Future<void> _openModels() async {
    final provider = _provider;
    if (provider == null) return;
    final t = context.t;
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => BadgeDialog(
        setting: t.phoneAskBotModel,
        icon: askModelIcon,
        content: _AskModels(
          offered: _offered,
          asked: provider.model,
          onRemove: (model) => unawaited(_removeModel(model)),
        ),
      ),
    );
    if (!mounted || picked == null) return;
    await _pickModel(picked);
  }

  /// Switches whether Ask may change the Notes with one tap of its badge
  /// (obf-1346), kept on this phone as the provider is.
  Future<void> _setChanges(bool on) async {
    final bot = await widget.bot.read();
    if (!mounted) return;
    final next = bot.allowChanges(on);
    setState(() => _mayChange = next.mayChange);
    _keepBot(next);
  }

  /// Keeps [bot] on this phone; one not kept is announced, and used
  /// until the app closes.
  void _keepBot(AskBot bot) {
    final announcements = AnnouncementsScope.of(context);
    final notSaved = context.t.phoneAskBotNotSaved;
    unawaited(
      widget.bot.write(bot).then((kept) {
        if (!kept) announcements?.announce(notSaved);
      }),
    );
  }

  /// Opens the provider's page, and reads it again on the way back.
  Future<void> _setUp() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => AskBotScreen(bot: widget.bot)),
    );
    if (!mounted) return;
    await _look();
  }

  /// The answers so far, which a follow-up is asked after, the oldest
  /// first; an answer without words is left out, as the desktop does.
  List<AskExchange> get _earlier => [
    for (final asked in _asked)
      if (asked.answer.text.trim().isNotEmpty)
        AskExchange(asked.question, asked.answer.text),
  ];

  /// Whether the question typed may be asked now.
  bool get _mayAsk =>
      _asking == null && _provider != null && _provider?.unready == null;

  /// Asks the question typed, once the provider entered now is one the
  /// user allowed; else the question stays in the field. Its failure
  /// stays under it until the next is asked (#317).
  Future<void> _ask({TapWork? tap}) async {
    final question = _question.text.trim();
    if (question.isEmpty || !_mayAsk) return;
    final t = context.t;
    // The guide is read in the app's language (obf-1223).
    final language = Localizations.localeOf(context).languageCode;
    final store = widget.store;
    // Read again before each question: the provider may have been
    // changed in the Settings since.
    final bot = await widget.bot.read();
    final provider = bot.provider;
    if (!mounted || _asking != null) return;
    if (provider.unready != null || !store.askAllowed(provider)) {
      setState(() => _show(provider));
      return;
    }
    final id = Object();
    final earlier = _earlier;
    // Kept as it is asked, whatever comes of it (obf-1231).
    store.noteAskQuestion(question);
    // What it adds to these is its answer's (obf-1418).
    final waited = store.askCallIds().toSet();
    setState(() {
      _provider = provider;
      _asking = question;
      _askingId = id;
      _read = 0;
      _failed = null;
      _history = store.askHistory();
    });
    _question.clear();
    _typed();
    _toNewest();
    bool current() => mounted && identical(_askingId, id);
    try {
      final answer = await store.ask(
        AskConversation(
          provider,
          earlier,
          question,
          askNow(store.clock(), widget.wall),
          language: language,
          // Changes only while the user lets it (obf-1288).
          mayChange: bot.mayChange,
        ),
        widget.transport,
        widget.wall,
        progress: (read) {
          // Stopped, or the page left: no more rounds.
          if (!current()) return false;
          if (read != _read) setState(() => _read = read);
          return true;
        },
      );
      // Stopped meanwhile: dropped.
      if (!current()) return;
      tap?.done();
      setState(() {
        _asking = null;
        _askingId = null;
        _asked.add(
          _Asked(
            question,
            answer,
            _sources(answer.notes),
            _sources(answer.alsoRead),
            provider.name,
            provider.model,
            changes: [
              for (final id in store.askCallIds())
                if (!waited.contains(id)) id,
            ],
          ),
        );
      });
      _keepThread();
      _toNewest();
    } on Object catch (e) {
      if (!current()) return;
      tap?.done(failed: true);
      final (cause, fix) = _failureWhy(t, e, provider);
      setState(() {
        _asking = null;
        _askingId = null;
        if (_question.text.isEmpty) _question.text = question;
        _failed = _Failed(question, cause, fix, '$e');
      });
      _typed();
      _toNewest();
    }
  }

  /// Scrolls the thread to its newest entry once it is drawn, its top at
  /// the top where it is longer than the room (#315).
  void _toNewest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final newest = _newest.currentContext;
      if (!mounted || newest == null) return;
      unawaited(
        Scrollable.ensureVisible(
          newest,
          duration: const Duration(milliseconds: 200),
        ),
      );
    });
  }

  /// Puts the question of [asked] into the field to ask it again, the
  /// cursor at its end; it keeps its place in the thread (#315).
  void _edit(_Asked asked) {
    if (_asking != null) return;
    _question.value = TextEditingValue(
      text: asked.question,
      selection: TextSelection.collapsed(offset: asked.question.length),
    );
    _typed();
    _focus.requestFocus();
  }

  /// What the field holds now is what was typed, the newest step of Up
  /// and Down (obf-1231).
  void _typed() {
    _step = 1;
    _draft = _question.text;
  }

  /// Up and Down of a hardware keyboard in the field (obf-1231): Up an
  /// older question asked, Down a newer one, then what was typed, then
  /// the empty field; within a question of several lines they move the
  /// cursor until it is on the first or last line.
  KeyEventResult _arrow(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || _asking != null) return KeyEventResult.ignored;
    final up = event.logicalKey == LogicalKeyboardKey.arrowUp;
    if (!up && event.logicalKey != LogicalKeyboardKey.arrowDown) {
      return KeyEventResult.ignored;
    }
    final value = _question.value;
    final at = value.selection;
    if (!at.isValid || !at.isCollapsed || value.composing.isValid) {
      return KeyEventResult.ignored;
    }
    final text = value.text;
    final lines = up
        ? text.substring(0, at.baseOffset)
        : text.substring(at.baseOffset);
    if (lines.contains('\n')) return KeyEventResult.ignored;
    _stepTo(_step + (up ? 1 : -1));
    return KeyEventResult.handled;
  }

  /// Puts the step [step] of Up and Down into the field, the cursor at
  /// its end; past the oldest question or the empty field nothing moves.
  void _stepTo(int step) {
    final to = step.clamp(0, _history.length + 1);
    if (to == _step) return;
    _step = to;
    final text = switch (to) {
      0 => '',
      1 => _draft,
      _ => _history[_history.length - (to - 1)],
    };
    _question.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// Earlier questions (obf-1231): the questions asked on this phone on a
  /// page of their own, the newest first; the one picked goes into the
  /// field, the cursor at its end.
  Future<void> _earlierQuestions() async {
    final picked = await Navigator.of(context).push(
      MaterialPageRoute<String>(
        builder: (_) => _EarlierQuestions(history: _history),
      ),
    );
    if (picked == null || !mounted || _asking != null) return;
    _question.value = TextEditingValue(
      text: picked,
      selection: TextSelection.collapsed(offset: picked.length),
    );
    _typed();
    _focus.requestFocus();
  }

  /// Stops waiting for the answer: the question goes back into the field,
  /// what comes for it later is dropped, and the question stops at its
  /// next round, before more of the Notes is sent (#317).
  void _stop() {
    final question = _asking;
    if (question == null) return;
    setState(() {
      _asking = null;
      _askingId = null;
      if (_question.text.isEmpty) _question.text = question;
    });
    _typed();
    _focus.requestFocus();
  }

  void _details(_Failed failed) => unawaited(
    showFailure(
      context,
      title: context.t.phoneAskFailedTitle,
      cause: failed.cause,
      fix: failed.fix,
      details: failed.details,
    ),
  );

  /// Why [provider] gave no answer, [error] saying, and how to fix it.
  static (String, String) _failureWhy(
    AppLocalizations t,
    Object error,
    AskProvider provider,
  ) {
    final name = provider.name;
    if (error is! AskError) return (t.phoneAskUnknown, t.phoneAskAgainFix);
    return switch (error.failure) {
      AskFailure.unready =>
        unreadyWhy(t, provider) ??
            (t.phoneAskUnreadyCause(name), t.phoneAskUnreadyFix),
      AskFailure.key => (t.phoneAskKeyRefused(name), t.phoneAskKeyFix),
      AskFailure.provider => (
        t.phoneAskProviderFailed(name),
        t.phoneAskProviderFix,
      ),
      AskFailure.network => (t.phoneAskNoReply(name), t.phoneAskNoReplyFix),
      AskFailure.unreadable => (
        t.phoneAskUnreadable(name),
        t.phoneAskUnreadableFix,
      ),
      AskFailure.rounds => (t.phoneAskTooManyRounds, t.phoneAskNarrowerFix),
      AskFailure.refused => (t.phoneAskRefused, t.phoneAskOtherWordsFix),
      AskFailure.stopped => (t.phoneAskStopped, t.phoneAskAgainFix),
      // Only a paired desktop said these.
      AskFailure.busy ||
      AskFailure.unknown => (t.phoneAskUnknown, t.phoneAskAgainFix),
    };
  }

  /// The Notes [ids] of an answer that this phone shows, by their first
  /// lines: not one it does not hold, nor one in the Trash, merged, or in
  /// a locked Area while it is closed, whose link in the text still asks
  /// for the PIN.
  List<(String, String)> _sources(List<String> ids) {
    final notes = Notes(widget.store);
    final places = Places(widget.store);
    final lock = LockScope.of(context);
    return [
      for (final id in ids)
        if (notes.byId(id) case final note?
            when !note.isTrashed && !note.isMerged)
          if (!_closed(lock, places, note.place)) (id, _title(note)),
    ];
  }

  static bool _closed(AppLock? lock, Places places, String? place) {
    if (lock == null || place == null) return false;
    return lock.isAreaClosed(places.topicById(place)?.areaId ?? place);
  }

  static String _title(Note note) {
    final line = coveredName(note).split('\n').first.trim();
    return line.isEmpty ? note.id : line;
  }

  /// Keeps the question and its answer as a Markdown Note in Unsorted,
  /// the question its first line, with no Nudge, as the desktop does.
  void _keep(_Asked asked) {
    if (asked.kept != null) return;
    final note = Notes(widget.store)
        .capture(_keptText(asked), format: TextFormats.markdown);
    setState(() => asked.kept = note.id);
    _keepThread();
  }

  /// What Keep as Note keeps and Add to Note… adds: the question its
  /// first line, the answer with its links after it.
  static String _keptText(_Asked asked) =>
      '${asked.question.trim()}\n\n${asked.answer.text.trim()}';

  /// The answer as it goes to another app, as a Note's formatted text goes
  /// (#129): its Markdown as written, each item that starts with a box as
  /// a task list item; its app links stay, in the HTML only their labels
  /// (ADR 0046).
  static String _shareText(_Asked asked) =>
      Markdown.taskLists(asked.answer.text.trim());

  /// Puts the answer on the clipboard as Copy text does, saying nothing
  /// (#183, #316).
  void _copy(_Asked asked) =>
      unawaited(Clipboard.setData(ClipboardData(text: _shareText(asked))));

  /// Hands the answer to the app picked on the share sheet, with its HTML
  /// beside it (#316); no app taking it is announced, a sheet left
  /// without one says nothing.
  Future<void> _share(_Asked asked) async {
    final t = context.t;
    final announcements = AnnouncementsScope.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    final outcome = await BundleScope.of(context).shareText(
      _shareText(asked),
      html: Markdown.html(asked.answer.text.trim()),
    );
    if (outcome != ShareOutcome.noApp) return;
    announceFailureWith(
      announcements,
      navigator,
      t.phoneAskNotShared,
      title: t.phoneAskNotSharedTitle,
      cause: t.phoneAskShareNoApp,
      fix: t.shareNoAppFix,
      details: 'share: no app took the answer',
    );
  }

  /// Report answer (obf-1193): opens the mail app with a mail to the
  /// developer holding the question, the answer, the provider that gave
  /// it and its model; nothing goes before the user sends it. No mail
  /// app taking it is announced.
  Future<void> _report(_Asked asked) async {
    final t = context.t;
    final announcements = AnnouncementsScope.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    final version = await widget.version();
    final opened = await widget.mail(
      askReportMail(
        question: asked.question,
        answer: asked.answer.text,
        provider: asked.provider,
        model: asked.model,
        version: version,
      ),
    );
    if (opened || !mounted) return;
    announceFailureWith(
      announcements,
      navigator,
      t.phoneAskNotReported,
      title: t.phoneAskNotReportedTitle,
      cause: t.phoneAskReportNoApp,
      fix: t.phoneAskReportNoAppFix,
      details: 'report: no mail app took the answer',
    );
  }

  /// Add to Note… (#308, #316): the Note picked gets the question and its
  /// answer, as Keep as Note keeps them, as a Section at once, written
  /// where that Note lies, so for the same people, with no Nudge; the page
  /// stays and names the Note. Nothing picked, nothing changes.
  Future<void> _addTo(_Asked asked) async {
    final store = widget.store;
    final notes = Notes(store);
    final intoId = await Navigator.of(context).push(
      MaterialPageRoute<String>(
        builder: (_) =>
            MergeIntoScreen(notes: notes, places: Places(store), adding: true),
      ),
    );
    if (intoId == null || !mounted) return;
    final place = notes.byId(intoId)?.place;
    store.batch(() {
      final note = notes.capture(
        _keptText(asked),
        format: TextFormats.markdown,
        place: place,
      );
      notes.merge(note.id, intoId);
    });
    final into = notes.byId(intoId);
    setState(
      () => asked.added = (intoId, into == null ? intoId : _title(into)),
    );
    _keepThread();
  }

  void _open(String id) =>
      unawaited(followAppLink(context, AppLink(AppLinkKind.note, id)));

  void _startOver() {
    setState(() {
      _asked.clear();
      _failed = null;
    });
    widget.store.dropAskThread();
    _focus.requestFocus();
  }

  /// New chat (obf-1232): the thread goes first among the earlier chats
  /// and an empty one is open; what is typed stays in the field.
  void _newChat() {
    final store = widget.store;
    _keepThread();
    store.newAskChat();
    setState(() {
      _asked.clear();
      _failed = null;
      _chats = store.askChats();
    });
    _focus.requestFocus();
  }

  /// Chats (obf-1232): the earlier chats on a page of their own; the one
  /// picked is the thread, the one shown before going first among them.
  Future<void> _openChats() async {
    final store = widget.store;
    _keepThread();
    final chats = store.askChats();
    setState(() => _chats = chats);
    // None left meanwhile: no empty page.
    if (chats.isEmpty) return;
    final picked = await Navigator.of(context)
        .push(MaterialPageRoute<int>(builder: (_) => _Chats(chats: chats)));
    if (picked == null || !mounted || _asking != null) return;
    final thread = store.openAskChat(picked);
    setState(() {
      _showThread(thread);
      _failed = null;
      _chats = store.askChats();
    });
    _toNewest();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Scaffold(
      appBar: pageBar(
        context,
        title: t.phoneAskTitle,
        actions: [
          if (_asked.isNotEmpty && _asking == null)
            BarAction(
              key: const ValueKey('ask-new-chat'),
              icon: Icons.add_comment_outlined,
              label: t.phoneAskNewChat,
              spotlight: 'ask-new-chat',
              onPressed: _newChat,
            ),
          if (_chats.isNotEmpty && _asking == null)
            BarAction(
              key: const ValueKey('ask-chats'),
              icon: Icons.forum_outlined,
              label: t.phoneAskChats,
              onPressed: () => unawaited(_openChats()),
            ),
          if (_asked.isNotEmpty && _asking == null)
            BarAction(
              key: const ValueKey('ask-start-over'),
              icon: Icons.restart_alt,
              label: t.phoneAskStartOver,
              onPressed: _startOver,
            ),
          // The provider, its model and key (obf-1285), out of the
          // Settings.
          if (_asking == null)
            BarAction(
              key: const ValueKey('ask-settings'),
              icon: Icons.settings_outlined,
              label: t.phoneAskProvider,
              onPressed: () => unawaited(_setUp()),
            ),
        ],
      ),
      body: switch (_phase) {
        _Phase.reading => const SizedBox.shrink(),
        _Phase.ready => _ready(t),
        _Phase.consent => ListView(
          padding: clearOfSystemBars(context, const EdgeInsets.all(16)),
          children: _consent(t),
        ),
      },
    );
  }

  /// Ask's changes that wait, by the answer of the thread they stand
  /// under, and under -1 those of none: of another chat, of a question
  /// that failed, or from before the update (ADR 0095).
  Map<int, List<AskChange>> _changes() {
    final out = <int, List<AskChange>>{};
    for (final change in widget.store.askChanges()) {
      final call = change.calls.lastOrNull;
      final at = _asked.lastIndexWhere((a) => a.changes.contains(call));
      (out[at] ??= []).add(change);
    }
    return out;
  }

  /// The changes [waiting] under one answer, or at the end of the thread.
  Widget _changesView(List<AskChange> waiting, String name) => Spotlight(
    id: 'ask-review',
    child: AskChangesView(
      key: ValueKey('ask-changes-$name'),
      store: widget.store,
      changes: waiting,
      name: name,
      enabled: _asking == null,
      onDecided: () => setState(() {}),
    ),
  );

  /// The line over the question field that changes wait elsewhere than
  /// under the newest answer (obf-1418), with Show, which goes to them.
  Widget _waitingElsewhere(AppLocalizations t) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            t.phoneAskChangesWaiting,
            key: const ValueKey('ask-changes-waiting'),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton(
          key: const ValueKey('ask-changes-show'),
          onPressed: () {
            final to = _elsewhere.currentContext;
            if (to == null) return;
            unawaited(
              Scrollable.ensureVisible(
                to,
                duration: const Duration(milliseconds: 200),
              ),
            );
          },
          child: ActionWords(
            Icons.visibility_outlined,
            Text(t.phoneAskChangesShow),
          ),
        ),
      ],
    ),
  );

  /// What the provider lacks to be asked, and where to set it, for the
  /// question field while it cannot be asked (#317).
  String? _unreadyText(AppLocalizations t) {
    final provider = _provider;
    if (provider == null) return null;
    if (unreadyWhy(t, provider) case (final cause, final fix)) {
      return '$cause $fix';
    }
    return null;
  }

  /// What is sent where, and the permission, before the first question
  /// to this provider (App Store guideline 5.1.2(i)).
  List<Widget> _consent(AppLocalizations t) {
    final theme = Theme.of(context);
    final provider = _provider;
    if (provider == null) return const [];
    final name = provider.name;
    Widget item(String text) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('•  '),
          Expanded(child: Text(text)),
        ],
      ),
    );
    return [
      Text(
        t.phoneAskConsentTitle,
        key: const ValueKey('ask-consent'),
        style: theme.textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      Text(t.phoneAskConsentIntro(name, provider.model, provider.url)),
      const SizedBox(height: 16),
      Text(t.phoneAskConsentWhat(name), style: sectionHeading(context)),
      item(t.phoneAskConsentQuestion),
      item(t.phoneAskConsentNames),
      item(t.phoneAskConsentRoutines),
      item(t.phoneAskConsentFound),
      item(t.phoneAskConsentRead),
      const SizedBox(height: 16),
      Text(t.phoneAskConsentNever(name)),
      const SizedBox(height: 8),
      Text(t.phoneAskConsentAgain),
      const SizedBox(height: 16),
      FilledButton(
        key: const ValueKey('ask-allow'),
        onPressed: _allow,
        child: ActionWords(Icons.check, Text(t.phoneAskAllow)),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        key: const ValueKey('ask-not-now'),
        onPressed: () => Navigator.of(context).maybePop(),
        child: ActionWords(Icons.snooze, Text(t.notNow)),
      ),
    ];
  }

  /// The thread, the oldest first, and under it the question field with
  /// Ask (#315).
  Widget _ready(AppLocalizations t) {
    final theme = Theme.of(context);
    final provider = _provider;
    final name = provider?.name ?? '';
    final asking = _asking;
    final unready = _unreadyText(t);
    final failed = _failed;
    final bars = MediaQuery.paddingOf(context);
    // The newest entry: the one asked or not answered, else the last
    // answer.
    final last = asking == null && failed == null ? _asked.length - 1 : -1;
    final waiting = _changes();
    // The first that wait elsewhere: under an earlier answer, else at the
    // end (obf-1418).
    int? elsewhere;
    for (var i = 0; i < _asked.length && elsewhere == null; i++) {
      if (i != last && waiting.containsKey(i)) elsewhere = i;
    }
    if (elsewhere == null && waiting.containsKey(-1)) elsewhere = -1;
    final low = _low(context);
    final page = MediaQuery.sizeOf(context);
    // Held sideways, such a page has the width and not the height.
    final beside = low && page.width > page.height;
    final askButton = FilledButton(
      key: const ValueKey('ask-button'),
      onPressed: _mayAsk
          // Its answer marks the tap once more (obf-1204).
          ? () => unawaited(_ask(tap: TapMarks.work(context)))
          : null,
      child: ActionWords(
        Icons.question_answer_outlined,
        Text(t.phoneAskButton),
      ),
    );
    return LayoutBuilder(
      builder: (context, room) => Column(
        children: [
          Expanded(
            // Every entry built, so that the newest can be scrolled to:
            // a thread holds questions asked by hand.
            child: SingleChildScrollView(
              key: const ValueKey('ask-thread'),
              controller: _scroll,
              padding: EdgeInsets.fromLTRB(
                16 + bars.left,
                16,
                16 + bars.right,
                8,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (unready == null)
                    Text(
                      t.phoneAskSends(name, provider?.model ?? ''),
                      key: const ValueKey('ask-sends'),
                      style: theme.textTheme.bodySmall,
                    ),
                  for (final (i, asked) in _asked.indexed) ...[
                    _answer(t, asked, i, newest: i == last),
                    if (waiting[i] case final held?)
                      KeyedSubtree(
                        key: i == elsewhere ? _elsewhere : null,
                        child: _changesView(held, '$i'),
                      ),
                  ],
                  if (asking != null)
                    _waiting(t, asking, name)
                  else if (failed != null)
                    _failure(t, failed),
                  if (waiting[-1] case final held?)
                    KeyedSubtree(
                      key: elsewhere == -1 ? _elsewhere : null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 16),
                          Text(
                            t.phoneAskOtherChanges,
                            style: sectionHeading(context),
                          ),
                          _changesView(held, 'other'),
                        ],
                      ),
                    ),
                  if (low) ...[
                    const SizedBox(height: 16),
                    _settings(t, asking: asking != null),
                  ],
                ],
              ),
            ),
          ),
          // Never higher than the page: on a low one with the keyboard open
          // it scrolls by itself.
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: room.maxHeight),
            child: SingleChildScrollView(
              primary: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16 + bars.left,
                  8,
                  16 + bars.right,
                  16 + bars.bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (elsewhere != null) _waitingElsewhere(t),
                    if (!low) ...[
                      _settings(t, asking: asking != null),
                      const SizedBox(height: 8),
                    ],
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('ask-question'),
                            controller: _question,
                            focusNode: _focus,
                            enabled: asking == null,
                            minLines: 1,
                            maxLines: 4,
                            textCapitalization: TextCapitalization.sentences,
                            textInputAction: TextInputAction.send,
                            onChanged: (_) => _typed(),
                            onSubmitted: (_) => unawaited(_ask()),
                            decoration: InputDecoration(
                              hintText: t.phoneAskHint,
                              border: const OutlineInputBorder(),
                              errorText: unready,
                              errorMaxLines: 6,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Beside the field, at its first line's height.
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: IconButton(
                            key: const ValueKey('ask-history'),
                            tooltip: t.phoneAskEarlier,
                            icon: ActionIcon(
                              Icon(Icons.history),
                              t.phoneAskEarlier,
                            ),
                            onPressed: asking == null && _history.isNotEmpty
                                ? () => unawaited(_earlierQuestions())
                                : null,
                          ),
                        ),
                        if (beside && asking == null) ...[
                          const SizedBox(width: 8),
                          askButton,
                        ],
                      ],
                    ),
                    if (asking == null && (!beside || unready != null)) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (unready != null)
                            OutlinedButton(
                              key: const ValueKey('ask-set-up'),
                              onPressed: () => unawaited(_setUp()),
                              child: ActionWords(
                                Icons.settings_outlined,
                                Text(t.phoneAskSetUp),
                              ),
                            ),
                          if (!beside) askButton,
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Whether this screen is so low, for the size its text and buttons
  /// have, that the row over the question field would leave no room for
  /// the answers and the changes under them (obf-1418): it then ends the
  /// thread and scrolls with it. Told by the whole screen, so that nothing
  /// moves when the keyboard opens.
  bool _low(BuildContext context) {
    final grown =
        MediaQuery.textScalerOf(context).scale(16) /
        16 *
        (Pictograms.of(context) ? 1.3 : 1);
    // In the normal look only a phone held sideways is that low.
    return MediaQuery.sizeOf(context).height < (grown > 1 ? 650 * grown : 480);
  }

  /// The row over the question field (obf-1346): the badge of the model
  /// asked, whose tap opens the list to pick another, and whether Ask only
  /// reads or may change the Notes, two named choices (obf-1419); all still
  /// while a question is asked. Under them, while changes are on with an
  /// OpenAI-compatible provider, that a local model needs a larger
  /// context (obf-1288).
  Widget _settings(AppLocalizations t, {required bool asking}) {
    final theme = Theme.of(context);
    final provider = _provider;
    final model = provider?.model ?? '';
    final changes = _mayChange;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          key: const ValueKey('ask-badges'),
          spacing: 8,
          runSpacing: 8,
          children: [
            // The Ask widget's tip (obf-1337) follows the model's.
            Spotlight(
              id: 'ask-widget',
              child: Spotlight(
                id: 'ask-model',
                child: SettingBadge(
                  key: const ValueKey('ask-model'),
                  setting: t.phoneAskBotModel,
                  icon: askModelIcon,
                  value: model.isEmpty ? t.phoneAskModelNoneYet : model,
                  dropDown: true,
                  onTap: asking ? null : (_) => unawaited(_openModels()),
                ),
              ),
            ),
            // Both states named, the active one filled (obf-1419).
            SegmentedButton<bool>(
              key: const ValueKey('ask-changes'),
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: theme.colorScheme.primary,
                selectedForegroundColor: theme.colorScheme.onPrimary,
              ),
              segments: [
                ButtonSegment(
                  value: false,
                  label: ActionWords(
                    Icons.edit_off_outlined,
                    Text(t.phoneAskReadOnly),
                  ),
                ),
                ButtonSegment(
                  value: true,
                  label: ActionWords(
                    Icons.edit_outlined,
                    Text(t.phoneAskMayChange),
                  ),
                ),
              ],
              selected: {changes},
              onSelectionChanged: asking
                  ? null
                  : (picked) => unawaited(_setChanges(picked.single)),
            ),
          ],
        ),
        if (changes && provider?.protocol == AskProtocol.openai) ...[
          const SizedBox(height: 4),
          Text(
            t.phoneAskBotChangesContext,
            key: const ValueKey('ask-changes-context'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  /// The question asked, at the end of the thread, with its status line
  /// and Stop (#317).
  Widget _waiting(AppLocalizations t, String asking, String provider) {
    return Column(
      key: _newest,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        const Divider(),
        const SizedBox(height: 8),
        AskQuestionBubble.alone(asking),
        const SizedBox(height: 8),
        Row(
          key: const ValueKey('ask-waiting'),
          children: [
            const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _read == 0
                    ? t.phoneAskAsking(provider)
                    : t.phoneAskAskingReading(provider, _read),
                key: const ValueKey('ask-status'),
              ),
            ),
            TextButton(
              key: const ValueKey('ask-stop'),
              onPressed: _stop,
              child: ActionWords(Icons.stop, Text(t.phoneAskStop)),
            ),
          ],
        ),
      ],
    );
  }

  /// The last question not answered, with its cause and fix (#317).
  Widget _failure(AppLocalizations t, _Failed failed) {
    final theme = Theme.of(context);
    return Column(
      key: _newest,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        const Divider(),
        const SizedBox(height: 8),
        AskQuestionBubble.alone(
          failed.question,
          textKey: const ValueKey('ask-failure-question'),
        ),
        const SizedBox(height: 8),
        Text(
          failed.cause,
          key: const ValueKey('ask-failure'),
          style: TextStyle(color: theme.colorScheme.error),
        ),
        const SizedBox(height: 4),
        Text(failed.fix, key: const ValueKey('ask-failure-fix')),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            key: const ValueKey('ask-failure-details'),
            onPressed: () => _details(failed),
            child: ActionWords(
              Icons.info_outline,
              Text(t.phoneAskFailureDetails),
            ),
          ),
        ),
      ],
    );
  }

  /// One question with Edit, greyed while a question is asked (#315), and
  /// its answer, whose links open their Notes.
  Widget _answer(
    AppLocalizations t,
    _Asked asked,
    int i, {
    required bool newest,
  }) {
    final theme = Theme.of(context);
    final weak = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final kept = asked.kept;
    final added = asked.added;
    final words = asked.answer.text.trim().isNotEmpty;
    return Column(
      key: newest ? _newest : ValueKey('ask-entry-$i'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        const Divider(),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton.icon(
              key: ValueKey('ask-edit-$i'),
              onPressed: _asking == null ? () => _edit(asked) : null,
              icon: besideWords(context, const Icon(Icons.edit_outlined)),
              label: ActionWords(Icons.edit_outlined, Text(t.edit)),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: AskQuestionBubble(
                asked.question,
                key: ValueKey('ask-bubble-$i'),
                textKey: ValueKey('ask-question-$i'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        MarkedText(
          asked.answer.text,
          key: ValueKey('ask-answer-$i'),
          format: TextFormats.markdown,
        ),
        if (asked.answer.cut) ...[
          const SizedBox(height: 4),
          Text(t.phoneAskCut, style: weak),
        ],
        if (asked.answer.unchecked) ...[
          const SizedBox(height: 4),
          Text(
            t.phoneAskUnchecked,
            key: ValueKey('ask-unchecked-$i'),
            style: weak,
          ),
        ],
        for (final (heading, key, notes) in [
          (t.phoneAskFromNotes, 'ask-source', asked.sources),
          (t.phoneAskAlsoRead, 'ask-also-read', asked.alsoRead),
        ])
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(heading, key: ValueKey('$key-$i'), style: weak),
            for (final (id, title) in notes)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: ValueKey('$key-$i-$id'),
                  onPressed: () => _open(id),
                  icon: besideWords(context, const Icon(Icons.notes)),
                  label: ActionWords(Icons.notes, Text(title)),
                ),
              ),
          ],
        const SizedBox(height: 8),
        // Copy text, Keep as Note, Add to Note… and Share to an app
        // (#316), Copy and Share only for an answer with words, then
        // Report answer (obf-1193) under every answer.
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (words)
              TextButton.icon(
                key: ValueKey('ask-copy-$i'),
                onPressed: () => _copy(asked),
                icon: besideWords(
                  context,
                  const Icon(Icons.content_copy_outlined),
                ),
                label: ActionWords(
                  Icons.content_copy_outlined,
                  Text(t.copyText),
                ),
              ),
            kept == null
                ? OutlinedButton.icon(
                    key: ValueKey('ask-keep-$i'),
                    onPressed: () => _keep(asked),
                    icon: besideWords(
                      context,
                      const Icon(Icons.note_add_outlined),
                    ),
                    label: ActionWords(
                      Icons.note_add_outlined,
                      Text(t.phoneAskKeep),
                    ),
                  )
                : TextButton.icon(
                    key: ValueKey('ask-kept-$i'),
                    onPressed: () => _open(kept),
                    icon: besideWords(context, const Icon(Icons.check)),
                    label: ActionWords(Icons.check, Text(t.phoneAskKept)),
                  ),
            TextButton.icon(
              key: ValueKey('ask-add-to-note-$i'),
              onPressed: () => unawaited(_addTo(asked)),
              icon: besideWords(context, const Icon(Icons.playlist_add)),
              label: ActionWords(Icons.playlist_add, Text(t.addToNote)),
            ),
            if (words)
              TextButton.icon(
                key: ValueKey('ask-share-$i'),
                onPressed: () => unawaited(_share(asked)),
                icon: besideWords(context, const Icon(Icons.share_outlined)),
                label: ActionWords(Icons.share_outlined, Text(t.shareToApp)),
              ),
            TextButton.icon(
              key: ValueKey('ask-report-$i'),
              onPressed: () => unawaited(_report(asked)),
              icon: besideWords(context, const Icon(Icons.report_outlined)),
              label: ActionWords(Icons.report_outlined, Text(t.phoneAskReport)),
            ),
          ],
        ),
        if (added case (final id, final title))
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: ValueKey('ask-added-$i'),
              onPressed: () => _open(id),
              icon: besideWords(context, const Icon(Icons.check)),
              label: ActionWords(Icons.check, Text(t.phoneAskAddedTo(title))),
            ),
          ),
      ],
    );
  }
}

/// Earlier questions (obf-1231): the questions asked on this phone, the
/// newest first, each to be picked into the question field.
class _EarlierQuestions extends StatelessWidget {
  /// The questions asked, the oldest first.
  final List<String> history;

  const _EarlierQuestions({required this.history});

  @override
  Widget build(BuildContext context) {
    final newestFirst = history.reversed.toList();
    return Scaffold(
      appBar: pageBar(context, title: context.t.phoneAskEarlier),
      body: ListView.builder(
        key: const ValueKey('ask-history-list'),
        padding: clearOfSystemBars(
          context,
          const EdgeInsets.symmetric(vertical: 8),
        ),
        itemCount: newestFirst.length,
        itemBuilder: (context, i) => ListTile(
          key: ValueKey('ask-history-$i'),
          title: ContentText(
            child: Text(
              newestFirst[i],
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          onTap: () => Navigator.of(context).pop(newestFirst[i]),
        ),
      ),
    );
  }
}

/// Chats (obf-1232): the earlier chats kept on this phone, the one left
/// last first, each named by its first question; the one tapped is
/// popped by its place in [chats].
class _Chats extends StatelessWidget {
  final List<List<AskThreadEntry>> chats;

  const _Chats({required this.chats});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: pageBar(context, title: context.t.phoneAskChats),
      body: ListView.builder(
        key: const ValueKey('ask-chats-list'),
        padding: clearOfSystemBars(
          context,
          const EdgeInsets.symmetric(vertical: 8),
        ),
        itemCount: chats.length,
        itemBuilder: (context, i) => ListTile(
          key: ValueKey('ask-chat-$i'),
          title: ContentText(
            child: Text(
              chats[i].first.question,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          onTap: () => Navigator.of(context).pop(i),
        ),
      ),
    );
  }
}

/// A question of the thread as chat apps show one (obf-1230): at the
/// right in a bubble tinted with the accent's container tone, its words
/// at the answers' size, which grows with Text size as they do; the
/// answer stands under it at the left.
class AskQuestionBubble extends StatelessWidget {
  final String question;

  /// The key of the question's words.
  final Key? textKey;

  const AskQuestionBubble(this.question, {super.key, this.textKey});

  /// The bubble at the right of its row, with room at its left as chat
  /// apps leave it, where no Edit stands beside it.
  static Widget alone(String question, {Key? textKey}) => Padding(
    padding: const EdgeInsets.only(left: 48),
    child: Align(
      alignment: Alignment.centerRight,
      child: AskQuestionBubble(question, textKey: textKey),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        // Its bottom right corner nearly square, as chat apps draw a
        // message sent.
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(16),
          topRight: Radius.circular(16),
          bottomLeft: Radius.circular(16),
          bottomRight: Radius.circular(4),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: ContentText(
          child: Text(
            question,
            key: textKey,
            style: TextStyle(color: scheme.onPrimaryContainer),
          ),
        ),
      ),
    );
  }
}

/// Why [provider] cannot be asked yet and what to do, one sentence each;
/// null while it can be (#317, obf-1192).
(String, String)? unreadyWhy(AppLocalizations t, AskProvider provider) =>
    switch (provider.unready) {
      null => null,
      AskUnready.noModel => (
        t.phoneAskUnreadyModelCause,
        t.phoneAskUnreadyModel,
      ),
      AskUnready.noKey => (
        t.phoneAskUnreadyKeyCause(provider.name),
        t.phoneAskUnreadyKey,
      ),
      AskUnready.badUrl => (
        t.phoneAskUnreadyUrlCause(provider.name),
        t.phoneAskUnreadyUrl,
      ),
      // The desktop's switch; the phone's Ask has its own in Settings.
      AskUnready.aiOff => (
        t.phoneAskUnreadyCause(provider.name),
        t.phoneAskUnreadyFix,
      ),
    };

/// The model badge's list (obf-1249, obf-1346): [offered], followed
/// while it is open, the one [asked] marked, a tap picking it; each with
/// its x, which takes it off through [onRemove], for a screen reader the
/// row's action; one weak line while the provider lists none. Under them
/// "Other model…", a name typed and sent picking it.
class _AskModels extends StatefulWidget {
  final ValueListenable<List<String>> offered;
  final String asked;
  final void Function(String model) onRemove;

  const _AskModels({
    required this.offered,
    required this.asked,
    required this.onRemove,
  });

  @override
  State<_AskModels> createState() => _AskModelsState();
}

class _AskModelsState extends State<_AskModels> {
  final _other = TextEditingController();

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  void _typed(String name) {
    if (name.trim().isEmpty) return;
    Navigator.of(context).pop(name.trim());
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ValueListenableBuilder(
          valueListenable: widget.offered,
          builder: (context, offered, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (offered.isEmpty)
                Text(
                  t.phoneAskModelsNone,
                  key: const ValueKey('ask-model-none'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              for (final model in offered) _row(t, theme, model),
            ],
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          key: const ValueKey('ask-model-other'),
          controller: _other,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          onSubmitted: _typed,
          decoration: InputDecoration(
            labelText: t.phoneAskModelOther,
            border: const OutlineInputBorder(),
          ),
        ),
      ],
    );
  }

  /// One model of the list, with its x.
  Widget _row(AppLocalizations t, ThemeData theme, String model) {
    final asked = model == widget.asked;
    return Row(
      key: ValueKey('ask-model-entry-$model'),
      children: [
        Expanded(
          // The row is one node for a screen reader, which offers the x
          // as its action.
          child: Semantics(
            container: true,
            selected: asked,
            customSemanticsActions: {
              CustomSemanticsAction(label: t.phoneAskModelRemove(model)): () =>
                  widget.onRemove(model),
            },
            child: InkWell(
              onTap: () => Navigator.of(context).pop(model),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    // The model asked, marked.
                    SizedBox(
                      width: 32,
                      child: asked
                          ? Icon(
                              Icons.check,
                              key: const ValueKey('ask-model-asked'),
                              size: 20,
                              color: theme.colorScheme.primary,
                            )
                          : null,
                    ),
                    Expanded(
                      child: Text(
                        model,
                        key: ValueKey('ask-model-row-$model'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        ExcludeSemantics(
          child: IconButton(
            key: ValueKey('ask-model-remove-$model'),
            tooltip: t.phoneAskModelRemove(model),
            icon: ActionIcon(Icon(Icons.close), t.remove),
            onPressed: () => widget.onRemove(model),
          ),
        ),
      ],
    );
  }
}
