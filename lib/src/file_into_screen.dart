import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import 'app_lock.dart';
import 'area_look.dart';
import 'areas_screen.dart';
import 'browser.dart';
import 'l10n.dart';
import 'look.dart';
import 'page_bar.dart';
import 'place_names.dart';
import 'system_bars.dart';

/// Picks the Area or Topic to file a Note into; pops with its id (#272):
/// a filter over the names, the places this Device filed into last at
/// the top, and "New Area…" and "New Topic…", which make the place and
/// pick it at once. The pick is kept as filed into last. The Areas are a
/// tree (obf-1262): folded, but for the one the Note sits in; a tap on an
/// Area's name files into it, its arrow shows or hides its Topics, and
/// while the filter has text every Area it shows is open.
class FileIntoScreen extends StatefulWidget {
  final Places places;

  /// Where the Note sits now, marked in the list.
  final String? current;

  const FileIntoScreen({super.key, required this.places, this.current});

  @override
  State<FileIntoScreen> createState() => _FileIntoScreenState();
}

/// An Area as File into… lists it, with the Topics it shows and whether
/// "New Topic…" goes under it.
typedef _Branch = ({Area area, List<Topic> topics, bool addsTopic});

class _FileIntoScreenState extends State<FileIntoScreen> {
  final _query = TextEditingController();
  List<_Branch> _tree = const [];
  List<_Branch> _shown = const [];

  /// The Areas open while nothing is typed: at first the one the Note
  /// sits in, by itself or by one of its Topics.
  final _open = <String>{};

  /// The Areas open while the filter has text: every Area it shows,
  /// anew with each change of the text.
  final _openFiltered = <String>{};

  /// The places filed into last that may still be filed into, each as
  /// its Area and, for a Topic, the Topic.
  List<(Area, Topic?)> _recent = const [];
  bool _loaded = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    final t = context.t;
    int byName(String a, String b) =>
        a.toLowerCase().compareTo(b.toLowerCase());
    final lock = LockScope.of(context);
    // A closed locked Area takes Notes, but keeps its Topics to itself;
    // a Shared Area this Device was removed from takes none (ADR 0013).
    // A new Topic goes where "+" would make one (ui-laws, #197).
    final places = widget.places;
    final store = places.store;
    _tree = [
      // The Areas in the person's own order (#280), their Topics by name.
      for (final area in store.areasInOrder(shown: (a) => areaName(t, a)))
        if (store.mayWriteIn(area.id))
          if (lock?.isAreaClosed(area.id) ?? false)
            (area: area, topics: <Topic>[], addsTopic: false)
          else
            (
              area: area,
              topics: places.topics(area.id)
                ..sort((a, b) => byName(topicName(t, a), topicName(t, b))),
              addsTopic: store.advanced && store.mayManage(area.id),
            ),
    ];
    _recent = [for (final id in store.recentlyFiledInto) ?_listed(id)];
    if (widget.current case final current?) {
      if (_listed(current) case (final area, _)) _open.add(area.id);
    }
    _shown = _tree;
    _loaded = true;
  }

  /// The place [id] as the tree lists it; null when it does not.
  (Area, Topic?)? _listed(String id) {
    for (final (:area, :topics, addsTopic: _) in _tree) {
      if (area.id == id) return (area, null);
      for (final topic in topics) {
        if (topic.id == id) return (area, topic);
      }
    }
    return null;
  }

  /// The tree with what the filter matches: an Area whose name matches
  /// with all its Topics, else with the Topics whose names match.
  List<_Branch> _filtered() {
    final t = context.t;
    final query = _query.text.trim().toLowerCase();
    if (query.isEmpty) return _tree;
    bool matches(String name) => name.toLowerCase().contains(query);
    return [
      for (final branch in _tree)
        if (matches(areaName(t, branch.area)))
          branch
        else if (branch.topics
                .where((topic) => matches(topicName(t, topic)))
                .toList()
            case final topics when topics.isNotEmpty)
          (area: branch.area, topics: topics, addsTopic: branch.addsTopic),
    ];
  }

  void _filter(String _) => setState(() {
    _shown = _filtered();
    _openFiltered
      ..clear()
      ..addAll([for (final branch in _shown) branch.area.id]);
  });

  /// Shows or hides the Topics of the Area [areaId].
  void _toggle(String areaId, {required bool filtering}) => setState(() {
    final open = filtering ? _openFiltered : _open;
    if (!open.remove(areaId)) open.add(areaId);
  });

  /// Picks [placeId] and keeps it as filed into last.
  void _pick(String placeId) {
    widget.places.store.filedInto(placeId);
    Navigator.of(context).pop(placeId);
  }

  /// Asks the name of a new Area, the filter's text filled in, makes it
  /// and picks it.
  Future<void> _newArea() async {
    String? made;
    await askName(
      context,
      title: context.t.newArea,
      initial: _query.text.trim(),
      creates: true,
      taken: TakenNames.areas(context.t, widget.places),
      save: (name) => made = widget.places.addArea(name).id,
    );
    if (!mounted) return;
    if (made case final id?) _pick(id);
  }

  /// Asks the name of a new Topic in [area], makes it and picks it. The
  /// filter's text is left out: it matched a name there already.
  Future<void> _newTopic(Area area) async {
    String? made;
    await askName(
      context,
      title: context.t.newTopic,
      taken: TakenNames.topics(context.t, widget.places, area.id),
      save: (name) => made = widget.places.addTopic(area.id, name).id,
    );
    if (!mounted) return;
    if (made case final id?) _pick(id);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final scheme = Theme.of(context).colorScheme;
    final filtering = _query.text.trim().isNotEmpty;
    Widget? marked(String id) =>
        id == widget.current ? Icon(Icons.check, color: scheme.primary) : null;
    Widget areaMark(Area area) => Icon(
      areaIconData(area.icon) ?? Icons.folder,
      color:
          areaColour(area.colour, Theme.of(context).brightness) ??
          scheme.outline,
    );
    // The rows' ink shows on the card, not under it.
    Widget card(List<Widget> rows) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Embossed(
        child: Material(
          type: MaterialType.transparency,
          child: Column(children: rows),
        ),
      ),
    );
    return Scaffold(
      appBar: pageBar(
        context,
        title: t.fileInto,
        background: searchHeaderColour(context),
      ),
      body: Column(
        children: [
          // The places scroll under its line (obf-1088).
          SearchBand(
            child: BrowserSearchField(
              controller: _query,
              hint: t.fileIntoFilterHint,
              onChanged: _filter,
            ),
          ),
          Expanded(
            child: ListView(
              padding: clearOfSystemBars(
                context,
                const EdgeInsets.symmetric(vertical: 8),
              ),
              children: [
                if (_recent.isNotEmpty && !filtering)
                  card([
                    ListTile(
                      dense: true,
                      title: Text(
                        t.fileIntoRecent,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                    for (final (area, topic) in _recent)
                      ListTile(
                        key: ValueKey(
                          'file-into-recent-${topic?.id ?? area.id}',
                        ),
                        // A Topic's own icon where it has one (obf-1156).
                        leading:
                            (topic == null
                                ? null
                                : topicMark(context, area, topic)) ??
                            areaMark(area),
                        title: Text(
                          topic == null
                              ? areaName(t, area)
                              : topicName(t, topic),
                        ),
                        subtitle: topic == null
                            ? null
                            : Text(areaName(t, area)),
                        trailing: marked(topic?.id ?? area.id),
                        onTap: () => _pick(topic?.id ?? area.id),
                      ),
                  ]),
                if (filtering && _shown.isEmpty)
                  BrowserEmpty(text: t.fileIntoNoMatch),
                for (final (:area, :topics, :addsTopic) in _shown)
                  if ((filtering ? _openFiltered : _open).contains(area.id)
                      case final open)
                    card([
                      ListTile(
                        key: ValueKey('file-into-area-${area.id}'),
                        leading: areaMark(area),
                        title: Text(
                          areaName(t, area),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        trailing: _AreaEnd(
                          mark: marked(area.id),
                          // No arrow where nothing would show under it.
                          fold: topics.isEmpty && !addsTopic
                              ? null
                              : IconButton(
                                  key: ValueKey('file-into-fold-${area.id}'),
                                  tooltip: open
                                      ? t.fileIntoFold
                                      : t.fileIntoUnfold,
                                  onPressed: () =>
                                      _toggle(area.id, filtering: filtering),
                                  icon: Icon(
                                    open
                                        ? Icons.expand_less
                                        : Icons.expand_more,
                                  ),
                                ),
                        ),
                        onTap: () => _pick(area.id),
                      ),
                      if (open) ...[
                        for (final topic in topics)
                          ListTile(
                            key: ValueKey('file-into-topic-${topic.id}'),
                            contentPadding: const EdgeInsets.only(
                              left: 72,
                              right: 16,
                            ),
                            title: _TopicTitle(
                              mark: topicMark(context, area, topic, size: 20),
                              name: topicName(t, topic),
                            ),
                            trailing: marked(topic.id),
                            onTap: () => _pick(topic.id),
                          ),
                        if (addsTopic)
                          ListTile(
                            key: ValueKey('file-into-new-topic-${area.id}'),
                            contentPadding: const EdgeInsets.only(
                              left: 72,
                              right: 16,
                            ),
                            title: Text(
                              t.fileIntoNewTopic,
                              style: TextStyle(color: scheme.primary),
                            ),
                            onTap: () => _newTopic(area),
                          ),
                      ],
                    ]),
                card([
                  ListTile(
                    key: const ValueKey('file-into-new-area'),
                    leading: Icon(Icons.add, color: scheme.primary),
                    title: Text(
                      t.fileIntoNewArea,
                      style: TextStyle(color: scheme.primary),
                    ),
                    onTap: _newArea,
                  ),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A Topic's name in File into, after its icon where it has one
/// (obf-1156).
class _TopicTitle extends StatelessWidget {
  final Widget? mark;
  final String name;

  const _TopicTitle({required this.mark, required this.name});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (mark case final mark?) ...[mark, const SizedBox(width: 8)],
      Flexible(child: Text(name)),
    ],
  );
}

/// The end of an Area's row in File into: the mark of the place the Note
/// sits in, then the arrow that shows or hides its Topics (obf-1262).
class _AreaEnd extends StatelessWidget {
  final Widget? mark;
  final Widget? fold;

  const _AreaEnd({required this.mark, required this.fold});

  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [?mark, ?fold]);
}
