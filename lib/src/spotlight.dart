import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'l10n.dart';
import 'pictograms.dart';

/// Spotlights (obf-1043): a screen explains itself on a person's first
/// visit, one element at a time. The page dims, the element shows
/// through, a card beside it says one sentence; Next goes on, Skip, a
/// tap outside or Back end the screen's tour; No more tips, like "Show
/// tips" off in the Settings (obf-1060), ends every tour to come. Never
/// an unskippable tutorial.
///
/// What this Device has shown is kept per tip, as local settings never
/// synced and never in a Backup (ADR 0008): the ids under
/// `spot:<screen>`, so a thing added to a screen later still gets its
/// own tip once. Tours run only under a [SpotlightScope], which only the
/// app started by `main.dart` puts in place: tests and screenshots see
/// none.
class SpotlightItem {
  final String id;
  final String Function(AppLocalizations t) text;

  const SpotlightItem(this.id, this.text);
}

/// The tips of every screen, in the order its tour shows them. A ticket
/// that adds something to a screen adds that thing's tip to its screen
/// here, and never adds it to [before070]. The tip of a changelog's
/// Added entry has `// tip for obf-NNNN` above it, the entry's ticket,
/// which `tool/feature_help_check.py` looks for (obf-1248, ADR 0070).
final Map<String, List<SpotlightItem>> spotlightManifest = {
  // The capture "+" left the Agenda for the Dashboard's Quick section
  // (obf-1277), and the folder left its bar (obf-1279). Its "+" came back
  // making Reminders, Routines and Sessions (obf-1304), its tip anew, so
  // a Device that saw the capture "+"'s tip sees it too.
  'agenda': [
    SpotlightItem('agenda-add', (t) => t.spotAgendaAdd),
    SpotlightItem('agenda-today', (t) => t.spotAgendaToday),
    SpotlightItem('agenda-unsorted', (t) => t.spotAgendaUnsorted),
    SpotlightItem('agenda-quiet', (t) => t.spotAgendaQuiet),
    // tip for obf-1305: a tap on a day's heading folds or unfolds it; the days after tomorrow start folded.
    SpotlightItem('agenda-fold', (t) => t.spotAgendaFold),
  ],
  // The Profile left the Agenda's bar for the Dashboard (obf-1276).
  'dashboard': [
    // tip for obf-1276: every place of the app is a button on the Dashboard, with counts.
    SpotlightItem('dashboard-buttons', (t) => t.spotDashboardButtons),
    // tip for obf-1299: Logins, Tallies and lists each open the search filtered to their Kind.
    SpotlightItem('dashboard-kinds', (t) => t.spotDashboardKinds),
    // tip for obf-1277: each Quick button captures at once; Reminder sets one up.
    SpotlightItem('dashboard-quick', (t) => t.spotDashboardQuick),
    // tip for obf-1278: the starred Areas, Topics and Notes are listed on the Dashboard.
    SpotlightItem('dashboard-favourites', (t) => t.spotDashboardFavourites),
    // tip for obf-1329: a home screen widget opens an Area, Topic or Note with one tap.
    SpotlightItem('dashboard-place-widget', (t) => t.spotDashboardPlaceWidget),
  ],
  'capture': [
    SpotlightItem('capture-nudge', (t) => t.spotCaptureNudge),
    SpotlightItem('capture-more', (t) => t.spotCaptureMore),
  ],
  'editor': [
    SpotlightItem('editor-kind', (t) => t.spotEditorKind),
    SpotlightItem('editor-place', (t) => t.spotEditorPlace),
    SpotlightItem('editor-remind', (t) => t.spotEditorRemind),
    SpotlightItem('editor-code-language', (t) => t.spotEditorCodeLanguage),
    SpotlightItem('editor-linked-from', (t) => t.spotEditorLinkedFrom),
    SpotlightItem('editor-favourite', (t) => t.spotEditorFavourite),
    SpotlightItem('editor-format-bar', (t) => t.spotEditorFormatBar),
    SpotlightItem('editor-login-code', (t) => t.spotEditorLoginCode),
    // tip for obf-1235: one tap shows a text read out as Markdown formatted.
    SpotlightItem('editor-show-formatted', (t) => t.spotEditorShowFormatted),
    // tip for obf-1363: a Person's bank accounts, with IBAN, BIC and holder.
    SpotlightItem('editor-bank-accounts', (t) => t.spotPersonBankAccounts),
    // tip for obf-1174: a paste from Word, Teams or a web page keeps its formats.
    SpotlightItem('editor-rich-paste', (t) => t.spotEditorRichPaste),
    // tip for obf-1236: marked text split off into a Note of its own.
    SpotlightItem('editor-split', (t) => t.spotEditorSplit),
    // tip for obf-1349: a Section's ⋮ deletes it or undoes its Merge.
    SpotlightItem('editor-section-more', (t) => t.spotEditorSectionMore),
    // tip for obf-1237: a Note related to another, both showing it.
    SpotlightItem('editor-relate', (t) => t.spotEditorRelate),
    // tip for obf-1238: a Note's parts below it as one document.
    SpotlightItem('editor-parts', (t) => t.spotEditorParts),
    // tip for obf-1241: a Person keeps names, birthday, phone numbers and addresses.
    SpotlightItem('editor-person', (t) => t.spotEditorPerson),
    // tip for obf-1243: a birthday reminds every year by a Routine of its own.
    SpotlightItem('editor-person-birthday', (t) => t.spotEditorPersonBirthday),
    // tip for obf-1245: an Account keeps transactions in one currency with balance and monthly sums; a transfer is two transactions in "Transfer".
    SpotlightItem('editor-account', (t) => t.spotEditorAccount),
    // tip for obf-1287: a Login made of the Note's lines, each field picked or typed.
    SpotlightItem('editor-make-login', (t) => t.spotEditorMakeLogin),
    // tip for obf-1420: a button turns a Note with a table or code, or a PDF, sideways.
    SpotlightItem('editor-turn', (t) => t.spotEditorTurn),
    // tip for obf-1247: a bank's CAMT or CSV statement imported into an Account; what is already there is skipped.
    SpotlightItem(
      'editor-import-statement',
      (t) => t.spotEditorImportStatement,
    ),
    // Last, as the UI laws say (obf-1072).
    SpotlightItem('editor-add-part', (t) => t.spotEditorAddPart),
  ],
  // The Areas list's Favourites and Grooming left for the Dashboard
  // (obf-1278), and their tips with them.
  // The bar of a list of cards while it selects.
  'selection': [SpotlightItem('selection-all', (t) => t.spotSelectionAll)],
  // An Area's list and a Topic's alike.
  'area': [
    SpotlightItem('area-search', (t) => t.spotAreaSearch),
    SpotlightItem('area-add', (t) => t.spotAreaAdd),
    SpotlightItem('area-compact', (t) => t.spotCardsView),
    // tip for obf-1240: a long Note's text reads in pages on its card.
    SpotlightItem('area-pages', (t) => t.spotReadPages),
    // tip for obf-1401, obf-1404, obf-1405, obf-1407: the ⋮ of an attached file shares that file to an app.
    SpotlightItem('attachment-menu', (t) => t.spotAttachmentMenu),
  ],
  'unsorted': [
    SpotlightItem('unsorted-card', (t) => t.spotUnsortedCard),
    SpotlightItem('unsorted-compact', (t) => t.spotCardsView),
  ],
  'routine': [
    SpotlightItem('routine-sentence', (t) => t.spotRoutineSentence),
    SpotlightItem('routine-times', (t) => t.spotRoutineTimes),
    SpotlightItem('routine-heads-ups', (t) => t.spotRoutineHeadsUps),
    // tip for obf-1256: the sound the Routine rings with on Android and the desktop.
    SpotlightItem('routine-ring', (t) => t.spotRoutineRing),
    // tip for obf-1258: Pick a file… and Record make a sound of one's own.
    SpotlightItem('routine-own-sound', (t) => t.spotRoutineOwnSound),
    SpotlightItem('routine-save', (t) => t.spotRoutineSave),
    // tip for obf-1378: Pause… stops a repeating Routine until a day or until Unpause.
    SpotlightItem('routine-pause', (t) => t.spotRoutinePause),
  ],
  'settings': [
    SpotlightItem('settings-search', (t) => t.spotSettingsSearch),
    SpotlightItem('settings-show-tips', (t) => t.spotSettingsShowTips),
    SpotlightItem('settings-features', (t) => t.spotSettingsFeatures),
    SpotlightItem('settings-tips-switch', (t) => t.spotSettingsTipsSwitch),
    SpotlightItem('settings-passwords', (t) => t.spotSettingsPasswords),
    // tip for obf-1263: Save after a sign-in in another app puts its password into a Login.
    SpotlightItem(
      'settings-passwords-save',
      (t) => t.spotSettingsPasswordsSave,
    ),
    // tip for obf-1328: Date format writes every date in numbers as picked, on all the person's Devices.
    SpotlightItem('settings-date-style', (t) => t.spotSettingsDateStyle),
    // tip for obf-1339: longer Snooze choices for something put off until the evening.
    SpotlightItem('settings-snooze-level', (t) => t.spotSettingsSnoozeLevel),
    // tip for obf-1376: First day of the week sets the day the weeks start on.
    SpotlightItem('settings-first-day', (t) => t.spotSettingsFirstDay),
    // tip for obf-1422: Pictograms draws a large symbol over every button's text.
    SpotlightItem('settings-pictograms', (t) => t.spotSettingsPictograms),
    // tip for obf-1427: after a forgotten PIN the Backups' passphrase or Recovery Sheet lets back in.
    SpotlightItem('settings-app-lock', (t) => t.spotSettingsAppLock),
  ],
  // The page Grooming (obf-1209), its tip waiting while nothing is empty.
  'grooming': [
    // tip for obf-1250: empty Areas and Topics, ticked, deleted by Do it.
    SpotlightItem('grooming-empty-places', (t) => t.spotGroomingEmptyPlaces),
    // tip for obf-1282: Persons that are one, Do it joins them.
    SpotlightItem('grooming-same-person', (t) => t.spotGroomingSamePerson),
  ],
  // The Calendar page.
  // The Imports page (obf-1096).
  'people': [
    // tip for obf-1280: the People page makes and imports Persons; Select acts on several.
    SpotlightItem('people-actions', (t) => t.spotPeopleActions),
    // tip for obf-1281: Join two Persons makes one of two selected.
    SpotlightItem('people-join', (t) => t.spotPeopleJoin),
  ],
  // The Code languages page, which left the Settings (obf-1285), its
  // tip with it.
  'code-languages': [
    SpotlightItem('settings-grammar', (t) => t.spotSettingsGrammar),
  ],
  // The Finances page (obf-1283) and its Categories, which left the
  // Settings, their tip with them.
  'finances': [
    // tip for obf-1283: the Finances page imports statements, keeps Categories and Payee rules, and makes Accounts.
    SpotlightItem('finances-actions', (t) => t.spotFinancesActions),
    // tip for obf-1246: the categories of transactions renamed, added or removed; payee rules fill them in.
    SpotlightItem('settings-categories', (t) => t.spotSettingsCategories),
    // tip for obf-1379: Add card… keeps a payment card in an Account.
    SpotlightItem('finances-add-card', (t) => t.spotFinancesAddCard),
  ],
  'imports': [
    // tip for obf-1323: Mails forwarded to a mailbox of one's own come in as Notes.
    SpotlightItem('imports-mail', (t) => t.spotImportsMail),
    // tip for obf-1242: People from the phone's contacts or a vCard file, and back.
    SpotlightItem('imports-people', (t) => t.spotImportsPeople),
    // tip for obf-1033: another app on the same Wi-Fi sends its records here by a code.
    SpotlightItem('imports-nearby', (t) => t.spotImportsNearby),
  ],
  // The page of an AXT file opened (obf-1146).
  'axt': [
    // tip for obf-1033: ticked, the app's later files come in without asking.
    SpotlightItem('axt-remember', (t) => t.spotAxtRemember),
  ],
  'calendar': [
    // tip for obf-1248: what connects the calendar to the Agenda.
    SpotlightItem('calendar-agenda', (t) => t.spotCalendarAgenda),
  ],
  // The Ask page.
  'ask': [
    // tip for obf-1249: the model picked from the provider's list or typed, kept for later questions.
    SpotlightItem('ask-model', (t) => t.spotAskModel),
    // tip for obf-1232: New chat keeps the chat under Chats to open again.
    SpotlightItem('ask-new-chat', (t) => t.spotAskNewChat),
    // tip for obf-1288: Review shows what Ask changed, kept only once accepted.
    SpotlightItem('ask-review', (t) => t.spotAskReview),
    // tip for obf-1421: two versions of a text beside each other, in Ask, a Note's History and a Conflict.
    SpotlightItem('ask-side-by-side', (t) => t.spotAskSideBySide),
    // tip for obf-1337: a home screen widget opens Ask with one tap.
    SpotlightItem('ask-widget', (t) => t.spotAskWidget),
  ],
  // The Sync page (obf-1298).
  'sync': [
    // tip for obf-1298: each paired Device says whether it is reachable; Sync now syncs with it at once.
    SpotlightItem('sync-now', (t) => t.spotSyncNow),
  ],
  // The page Running (obf-1078).
  'running': [
    // tip for obf-1325: Pause holds a job where it is; Resume goes on from there.
    SpotlightItem('running-pause', (t) => t.spotRunningPause),
  ],
  // The page of an Area's or a Topic's colour and icon.
  'area-look': [
    // tip for obf-1426: one emoji typed or pasted is the icon of the Area or Topic.
    SpotlightItem('own-emoji', (t) => t.spotOwnEmoji),
  ],
};

/// The tips of what the screens held up to 0.6.1, by screen: a Device
/// updated from there counts them as shown once ([seedSpotlights]), so
/// it sees only the tips of what is new. Frozen: never computed from
/// [spotlightManifest], and nothing is ever added.
const before070 = <String, List<String>>{
  'agenda': [
    'agenda-plus',
    'agenda-today',
    'agenda-unsorted',
    'agenda-browse',
    'agenda-profile',
  ],
  'capture': ['capture-nudge'],
  'editor': ['editor-kind', 'editor-place'],
  'area': ['area-search', 'area-add', 'area-compact'],
  'unsorted': ['unsorted-card', 'unsorted-compact'],
  'routine': ['routine-sentence', 'routine-times', 'routine-save'],
  'settings': ['settings-search', 'settings-features'],
};

/// The local setting that holds the ids of [screen]'s tips shown here.
String spotlightKey(String screen) => 'spot:$screen';

/// The local setting set once this Device first ran with Spotlights on.
const spotlightsStartedKey = 'spotStarted';

/// The local setting that holds "Show tips" off (obf-1060), 'true'
/// then; nothing kept, or 'false', is on, the default.
const tipsOffKey = 'tipsOff';

/// "Show tips" (obf-1060): while off, no screen shows a tip, a new one
/// neither; what is due stays due for when it is on again. One per
/// store, so the switch in the Settings follows "No more tips" on a tip
/// shown over them.
class TipsSwitch extends ValueNotifier<bool> {
  static final _of = Expando<TipsSwitch>('tips switch');

  final Store store;

  TipsSwitch._(this.store) : super(store.localSetting(tipsOffKey) != 'true');

  /// The switch of [store]'s Device.
  factory TipsSwitch.of(Store store) => _of[store] ??= TipsSwitch._(store);

  /// Switches the tips on or off, and keeps it for this Device.
  void set(bool on) {
    on
        ? store.removeLocalSetting(tipsOffKey)
        : store.setLocalSetting(tipsOffKey, 'true');
    value = on;
  }
}

/// The screen whose manifest holds the tip [id]; none for an unknown id.
String? spotlightScreenOf(String id) {
  for (final MapEntry(key: screen, value: items) in spotlightManifest.entries) {
    if (items.any((item) => item.id == id)) return screen;
  }
  return null;
}

/// Pure due computation: every item of [items] not in [seenCsv], in
/// their order.
List<SpotlightItem> dueSpotlights(String seenCsv, List<SpotlightItem> items) {
  final seen = seenCsv.split(',').toSet();
  return [
    for (final item in items)
      if (!seen.contains(item.id)) item,
  ];
}

/// The ids of [screen]'s tips this Device has shown.
String seenSpotlights(Store store, String screen) =>
    store.localSetting(spotlightKey(screen)) ?? '';

/// Counts [ids] of [screen] as shown, besides those shown already.
void markSpotlightsSeen(Store store, String screen, Iterable<String> ids) {
  final seen = {
    for (final id in seenSpotlights(store, screen).split(','))
      if (id.isNotEmpty) id,
    ...ids,
  };
  store.setLocalSetting(spotlightKey(screen), seen.join(','));
}

/// Once per Device, at the app's start with Spotlights on and before the
/// first start or the help Notes run: a Device that ran an earlier
/// version, [firstStartDue] false, counts the tips of what it already had
/// as shown ([before070]). A fresh Device, a new person, a Device added
/// or a Backup restored, keeps every tip due.
void seedSpotlights(Store store, {required bool firstStartDue}) {
  if (store.localSetting(spotlightsStartedKey) != null) return;
  if (!firstStartDue) {
    for (final MapEntry(key: screen, value: ids) in before070.entries) {
      markSpotlightsSeen(store, screen, ids);
    }
  }
  store.setLocalSetting(spotlightsStartedKey, '1');
}

/// Counts every tip of every screen as shown: the screenshot harness's,
/// so no frame is taken with a tip on it.
void markAllSpotlightsSeen(Store store) {
  for (final MapEntry(key: screen, value: items) in spotlightManifest.entries) {
    markSpotlightsSeen(store, screen, [for (final item in items) item.id]);
  }
}

/// "Show tips again": every screen shows its tips again on its next
/// visit, "Show tips" on. The Device stays seeded: an update does not
/// count them shown.
void resetSpotlights(Store store) {
  TipsSwitch.of(store).set(true);
  for (final screen in {...spotlightManifest.keys, ...before070.keys}) {
    store.removeLocalSetting(spotlightKey(screen));
  }
}

/// Tells the Spotlights a page came back on top, so its tips still due
/// show; the app's navigator observes with it.
final spotlightRoutes = RouteObserver<PageRoute<dynamic>>();

/// Where tours run: holds the store their marks go to, the anchors in
/// place and the one tour at a time. Without it a [Spotlight] is its
/// child alone.
class SpotlightScope extends StatefulWidget {
  final Store store;
  final Widget child;

  const SpotlightScope({super.key, required this.store, required this.child});

  @override
  State<SpotlightScope> createState() => _SpotlightScopeState();
}

class _SpotlightScopeState extends State<SpotlightScope> {
  /// The anchors in place by tip id, the latest last; a page under
  /// another keeps its own.
  final _anchors = <String, List<_SpotlightState>>{};

  /// The screens whose tours were asked for, each by one of its anchors.
  final _asked = <String, _SpotlightState>{};
  var _scheduled = false;
  var _running = false;

  static _SpotlightScopeState? _of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_SpotlightInherited>()?.scope;

  void _add(_SpotlightState anchor) =>
      _anchors.putIfAbsent(anchor.id, () => []).add(anchor);

  void _remove(_SpotlightState anchor) {
    final list = _anchors[anchor.id];
    list?.remove(anchor);
    if (list != null && list.isEmpty) _anchors.remove(anchor.id);
  }

  /// A tour of [anchor]'s screen once this frame is drawn.
  void _ask(_SpotlightState anchor) {
    final screen = spotlightScreenOf(anchor.id);
    if (screen == null) return;
    _asked[screen] = anchor;
    if (_scheduled || _running) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      unawaited(_drain());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _drain() async {
    if (_running) return;
    _running = true;
    try {
      while (mounted && _asked.isNotEmpty) {
        final screen = _asked.keys.first;
        if (_asked.remove(screen) case final asker? when asker.mounted) {
          await _tour(asker, screen);
        }
      }
    } finally {
      _running = false;
    }
  }

  /// The anchor of [id] on [route] that shows now, if any.
  _SpotlightState? _anchorOn(ModalRoute<Object?> route, String id) {
    for (final anchor in (_anchors[id] ?? const []).reversed) {
      if (anchor.mounted && anchor._route == route && anchor.rect() != null) {
        return anchor;
      }
    }
    return null;
  }

  /// [screen]'s tour on [asker]'s page: its due tips whose element shows
  /// now, one after another, each marked shown before it shows.
  Future<void> _tour(_SpotlightState asker, String screen) async {
    final items = spotlightManifest[screen];
    final route = asker._route;
    if (items == null || route == null) return;
    final store = widget.store;
    final tips = TipsSwitch.of(store);
    // Off, nothing shows and nothing is marked: the tips stay due.
    if (!tips.value) return;
    if (dueSpotlights(seenSpotlights(store, screen), items).isEmpty) return;
    // Anchors move while the page slides in, or back as the one over it
    // goes: measured early, the light falls beside them. The page
    // settles first.
    await _settled(route.animation);
    await _settled(route.secondaryAnimation);
    await _nextFrame();
    // Only on the page on top: never over a dialog, a menu or another
    // page, never under the App Lock.
    if (!mounted || !route.isCurrent || !tips.value) return;
    final due = [
      for (final item in dueSpotlights(seenSpotlights(store, screen), items))
        if (_anchorOn(route, item.id) != null) item,
    ];
    for (final (i, item) in due.indexed) {
      if (!mounted || !route.isCurrent || !tips.value) return;
      final anchor = _anchorOn(route, item.id);
      if (anchor == null) continue;
      await _bringOnScreen(anchor);
      if (!mounted || !anchor.mounted || !route.isCurrent) return;
      final rect = anchor.rect();
      if (rect == null) continue;
      // Marked before it shows: a tour cut short never comes again.
      markSpotlightsSeen(store, screen, [item.id]);
      final answer = await showDialog<SpotlightAnswer>(
        context: anchor.context,
        barrierColor: Colors.transparent,
        // The tip paints where the anchor was measured, in the overlay;
        // the safe area would shift it by the status bar.
        useSafeArea: false,
        builder: (context) => SpotlightTip(
          target: rect,
          // By its id: the element may come back built anew elsewhere,
          // as Quiet today going into ⋮ when the bar fills.
          measure: () => _anchorOn(route, item.id)?.rect(),
          text: item.text(context.t),
          isLast: i == due.length - 1,
        ),
      );
      switch (answer) {
        case SpotlightAnswer.next:
          continue;
        case SpotlightAnswer.gone:
          // Its page went out of sight, as under the App Lock, or the
          // element left the page (obf-1214): the rest stays due for its
          // next showing.
          return;
        case SpotlightAnswer.off:
          // No more tips: "Show tips" goes off at once; the rest stays
          // due should it be switched on again.
          tips.set(false);
          return;
        case SpotlightAnswer.end || null:
          // Skip, a tap outside, Back: the tour ends, the rest of it
          // counts as shown.
          markSpotlightsSeen(store, screen, [for (final rest in due) rest.id]);
          return;
      }
    }
  }

  /// Waits until [animation] stands still, two seconds at most.
  static Future<void> _settled(Animation<double>? animation) async {
    if (animation == null || !animation.isAnimating) return;
    final settled = Completer<void>();
    void listener(AnimationStatus status) {
      if (!status.isAnimating && !settled.isCompleted) settled.complete();
    }

    animation.addStatusListener(listener);
    await settled.future.timeout(const Duration(seconds: 2), onTimeout: () {});
    animation.removeStatusListener(listener);
  }

  /// The end of the next frame, which is asked for: a tour starts after
  /// a frame, when none may be coming by itself.
  static Future<void> _nextFrame() {
    WidgetsBinding.instance.scheduleFrame();
    return WidgetsBinding.instance.endOfFrame;
  }

  /// An anchor out of sight in its list scrolls into view; one in view
  /// stays where it is. Only a list up and down moves, never the pages
  /// beside each other.
  Future<void> _bringOnScreen(_SpotlightState anchor) async {
    final rect = anchor.rect();
    final box = anchor.context.findRenderObject();
    final stage = anchor._stage();
    if (rect == null || box == null || stage == null) return;
    if (rect.top >= 0 && rect.bottom <= stage.size.height) return;
    var scrollable = Scrollable.maybeOf(anchor.context);
    while (scrollable != null &&
        axisDirectionToAxis(scrollable.axisDirection) != Axis.vertical) {
      scrollable = Scrollable.maybeOf(scrollable.context);
    }
    if (scrollable == null) return;
    await scrollable.position.ensureVisible(
      box,
      alignment: 0.5,
      duration: const Duration(milliseconds: 200),
    );
    await _nextFrame();
  }

  @override
  Widget build(BuildContext context) =>
      _SpotlightInherited(scope: this, child: widget.child);
}

class _SpotlightInherited extends InheritedWidget {
  final _SpotlightScopeState scope;

  const _SpotlightInherited({required this.scope, required super.child});

  @override
  bool updateShouldNotify(_SpotlightInherited old) => old.scope != scope;
}

/// Holds the tours of the Spotlights under it while [held], as the page
/// of the Agenda and the Areas list that is not shown; they run once it
/// is let go.
class SpotlightHold extends InheritedWidget {
  final bool held;

  const SpotlightHold({super.key, required this.held, required super.child});

  /// Whether the hold over [context] holds: one set under it holds too
  /// while this one does, as the nearest is the one asked.
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SpotlightHold>()?.held ??
      false;

  @override
  bool updateShouldNotify(SpotlightHold old) => old.held != held;
}

/// The element the tip [id] points at. Once it shows, on the page on
/// top, its screen's tour runs for the tips still due; again when its
/// page comes back on top or out from under the App Lock. While not [on]
/// it is its child alone, kept in the tree so a child with a state of
/// its own, as a text field, keeps it when the tip comes to apply.
class Spotlight extends StatefulWidget {
  final String id;
  final bool on;
  final Widget child;

  const Spotlight({
    super.key,
    required this.id,
    this.on = true,
    required this.child,
  });

  @override
  State<Spotlight> createState() => _SpotlightState();
}

class _SpotlightState extends State<Spotlight> with RouteAware {
  _SpotlightScopeState? _scope;
  ModalRoute<Object?>? _route;
  late String id = widget.id;

  /// Whether it showed at the last look: drawn, not held.
  var _live = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = _SpotlightScopeState._of(context);
    if (scope != _scope) {
      _scope?._remove(this);
      _scope = scope;
      scope?._add(this);
    }
    if (scope == null) return;
    final route = ModalRoute.of(context);
    if (route != _route) {
      spotlightRoutes.unsubscribe(this);
      _route = route;
      if (route is PageRoute<dynamic>) spotlightRoutes.subscribe(this, route);
    }
    final live =
        TickerMode.valuesOf(context).enabled &&
        !(context.dependOnInheritedWidgetOfExactType<SpotlightHold>()?.held ??
            false);
    if (live && !_live) scope._ask(this);
    _live = live;
  }

  @override
  void didUpdateWidget(Spotlight old) {
    super.didUpdateWidget(old);
    if (old.id == widget.id) {
      if (widget.on && !old.on) _scope?._ask(this);
      return;
    }
    _scope?._remove(this);
    id = widget.id;
    _scope?._add(this);
    _scope?._ask(this);
  }

  @override
  void didPopNext() => _scope?._ask(this);

  @override
  void dispose() {
    spotlightRoutes.unsubscribe(this);
    _scope?._remove(this);
    super.dispose();
  }

  /// The box tips paint in: the root navigator's overlay, which an
  /// announcement at the top pushes down.
  RenderBox? _stage() {
    final stage = Navigator.maybeOf(
      context,
      rootNavigator: true,
    )?.overlay?.context.findRenderObject();
    return stage is RenderBox && stage.attached && stage.hasSize ? stage : null;
  }

  /// Where it shows in the box tips paint in; none while it is out of
  /// sight, held, not [Spotlight.on], or of no size.
  Rect? rect() {
    if (!mounted || !widget.on) return null;
    if (!TickerMode.getValuesNotifier(context).value.enabled) return null;
    if (context.getInheritedWidgetOfExactType<SpotlightHold>()?.held ?? false) {
      return null;
    }
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final stage = _stage();
    if (box.size.isEmpty || stage == null) return null;
    return box.localToGlobal(Offset.zero, ancestor: stage) & box.size;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// How a tip was left.
enum SpotlightAnswer {
  /// Next, or the last one's Done.
  next,

  /// Skip or a tap outside the card; Back too, which answers nothing.
  end,

  /// Its element went out of sight while it showed.
  gone,

  /// No more tips: "Show tips" goes off.
  off,
}

/// Widest a tip card gets: one sentence stretched across a tablet is the
/// wrong shape.
const tipMaxWidth = 400.0;

/// Smallest gap between the card and the edge of the screen.
const tipMargin = 24.0;

/// Gap between the card and the element it explains.
const tipGap = 16.0;

/// The room a card needs at least, its buttons included: No more tips,
/// Skip and Next (obf-1060) take a row each on a narrow phone.
const tipMinHeight = 240.0;

/// How far the light reaches beyond the element.
const tipInflate = 6.0;

/// Where a tip sits for a highlighted [target] on a [screen] whose
/// [padding] the system bars take: centred on the target, capped in
/// width, inside the screen, and on the side of the target with more
/// room, so it never covers a target that leaves it room.
({double left, double width, double? top, double? bottom}) tipPlacement(
  Rect target,
  Size screen, {
  EdgeInsets padding = EdgeInsets.zero,
}) {
  final width = math.min(tipMaxWidth, screen.width - 2 * tipMargin);
  final rightmost = math.max(tipMargin, screen.width - tipMargin - width);
  final left = (target.center.dx - width / 2)
      .clamp(tipMargin, rightmost)
      .toDouble();
  final top = padding.top + tipMargin;
  final bottom = padding.bottom + tipMargin;
  final below = screen.height - target.bottom >= target.top;
  // A target at or past an edge, or one taller than the room, would push
  // the card off the screen: it stays inside, buttons included.
  final most = math.max(top, screen.height - bottom - tipMinHeight);
  return (
    left: left,
    width: width,
    top: below ? (target.bottom + tipGap).clamp(top, most).toDouble() : null,
    bottom: below
        ? null
        : (screen.height - target.top + tipGap)
              .clamp(bottom, math.max(bottom, most))
              .toDouble(),
  );
}

/// One tip: the page dimmed with [target] cut out of it and a card
/// beside it. [measure] follows the element after every frame should it
/// move, as when the keyboard goes; null from it closes the tip as gone.
/// Public so a test places it without a tour.
class SpotlightTip extends StatefulWidget {
  final Rect target;
  final Rect? Function()? measure;
  final String text;
  final bool isLast;

  const SpotlightTip({
    super.key,
    required this.target,
    this.measure,
    required this.text,
    required this.isLast,
  });

  @override
  State<SpotlightTip> createState() => _SpotlightTipState();
}

class _SpotlightTipState extends State<SpotlightTip> {
  late Rect _target = widget.target;
  var _closing = false;

  @override
  void initState() {
    super.initState();
    if (widget.measure != null) {
      WidgetsBinding.instance.addPostFrameCallback(_follow);
    }
  }

  /// Looks where the element is after every frame while the tip shows
  /// (obf-1214): the page under it may move it, as a bar that loses a
  /// button, or take it away. A frame comes only when something changed,
  /// so nothing is drawn for this while the page stands still.
  void _follow(Duration _) {
    final measure = widget.measure;
    if (!mounted || _closing || measure == null) return;
    // A page over the tip, as a share opening Capture, hides its element
    // too: the tip waits under it, and a close would pop that page.
    if (ModalRoute.isCurrentOf(context) ?? true) {
      final now = measure();
      if (now == null) {
        _close(SpotlightAnswer.gone);
        return;
      }
      if (now != _target) setState(() => _target = now);
    }
    WidgetsBinding.instance.addPostFrameCallback(_follow);
  }

  void _close(SpotlightAnswer answer) {
    if (_closing) return;
    _closing = true;
    Navigator.of(context).pop(answer);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    // The overlay's size, which an announcement at the top makes less
    // than the screen's.
    builder: (context, constraints) => _tip(context, constraints.biggest),
  );

  Widget _tip(BuildContext context, Size screen) {
    final t = context.t;
    final lit = _target.inflate(tipInflate).intersect(Offset.zero & screen);
    final place = tipPlacement(
      lit,
      screen,
      padding: MediaQuery.paddingOf(context),
    );
    return Stack(
      children: [
        // A tap outside the card ends the tour; nothing under it is hit.
        Positioned.fill(
          child: GestureDetector(
            key: const ValueKey('spotOutside'),
            behavior: HitTestBehavior.opaque,
            onTap: () => _close(SpotlightAnswer.end),
            child: CustomPaint(painter: _DimPainter(lit)),
          ),
        ),
        Positioned(
          left: place.left,
          width: place.width,
          top: place.top,
          bottom: place.bottom,
          child: Material(
            color: Colors.transparent,
            child: Card(
              key: const ValueKey('spotCard'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.text),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      children: [
                        TextButton(
                          key: const ValueKey('spotOff'),
                          onPressed: () => _close(SpotlightAnswer.off),
                          child: ActionWords(
                            Icons.lightbulb_outline,
                            Text(t.spotNoMoreTips),
                          ),
                        ),
                        TextButton(
                          key: const ValueKey('spotSkip'),
                          onPressed: () => _close(SpotlightAnswer.end),
                          child: ActionWords(Icons.close, Text(t.spotSkip)),
                        ),
                        FilledButton(
                          key: const ValueKey('spotNext'),
                          autofocus: true,
                          onPressed: () => _close(SpotlightAnswer.next),
                          child: ActionWords(
                            widget.isLast ? Icons.check : Icons.arrow_forward,
                            Text(widget.isLast ? t.spotDone : t.spotNext),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DimPainter extends CustomPainter {
  final Rect target;

  const _DimPainter(this.target);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRect(Offset.zero & size)
      ..addRRect(RRect.fromRectAndRadius(target, const Radius.circular(12)))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(path, Paint()..color = Colors.black.withValues(alpha: 0.6));
  }

  @override
  bool shouldRepaint(_DimPainter old) => old.target != target;
}
