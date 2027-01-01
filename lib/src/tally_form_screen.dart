import 'package:material_ui/material_ui.dart';
import 'package:oldbrainfix_core/oldbrainfix_core.dart';

import '../l10n/app_localizations.dart';
import 'app_lock.dart';
import 'l10n.dart';
import 'leave_saves.dart';
import 'look.dart';
import 'note_card.dart';
import 'note_editor_screen.dart';
import 'page_bar.dart';
import 'person_note_view.dart';
import 'pictograms.dart';
import 'setting_badges.dart';
import 'system_bars.dart';
import 'tally_field_screen.dart';
import 'tally_unit_match.dart';
import 'tally_view.dart';
import 'unit_system.dart';

/// One field of the New Tally page as it is typed: its name, its unit as
/// typed and the known one a chip picked, its rule, which follows the
/// unit until it is picked, and its target as typed.
class _FieldDraft {
  final name = TextEditingController();
  final focus = FocusNode();
  var unitText = '';

  /// The code of the known unit a chip put into the unit, until it is
  /// typed in again.
  String? picked;
  var rule = TallyRule.sum;
  var rulePicked = false;
  var targetText = '';

  /// Whether it is a Check field (#264): no unit and no rule.
  var check = false;

  /// Set by a Save that found the target no number.
  var targetInvalid = false;

  /// The unit as it is stored; a Check field has none.
  String unit(UnitSystem system) =>
      check ? '' : picked ?? unitOfTyped(unitText, system);

  /// The target as typed; none for a Check field, which no page shows
  /// a target of (obf-1381).
  String get typedTarget => check ? '' : targetText.trim();

  /// The target in the base unit; null for none or no number.
  double? target(UnitSystem system) {
    final text = typedTarget;
    return text.isEmpty
        ? null
        : TallyUnits.parseShown(text, unit(system), system);
  }

  /// Whether anything was set in it (#275).
  bool get touched =>
      name.text.trim().isNotEmpty ||
      unitText.trim().isNotEmpty ||
      picked != null ||
      rulePicked ||
      targetText.trim().isNotEmpty ||
      check;

  void dispose() {
    name.dispose();
    focus.dispose();
  }
}

/// A new Tally made from the browser's "+" (#161), on one page with
/// Save in the top bar: its name, then a row per field, one at first,
/// and "Add field" for the next. A field's row is its name and its
/// settings as badges, its kind (#264), a number or a Check field, how
/// several sets or entries in a bar count ("Σ Sum") and its unit, which a
/// Check field has not, and its target, which a Check field has not
/// either (obf-1381), each opening its small editor; the unit is
/// typed with the known units it may mean as suggestions (#159), and the
/// rule follows its kind until it is picked. Save files the Tally into
/// [place], Unsorted for none, with every row that has a name; rows left
/// without one are dropped. It pops the new Tally's Note id. Leaving by
/// Back saves as Save does (#275); without a name or a named field, or
/// with a target that is no number, it asks once whether to discard what
/// was typed. Left as it opened, it makes nothing. With [metWith], "Met
/// with someone…" above it asks only who was met, a Person picked or
/// made of a name (obf-1244), and makes their Tally of one Check field
/// (obf-1203), "Met with Anna", linked to the Person, instead.
class TallyFormScreen extends StatefulWidget {
  final Notes notes;

  /// The Area or Topic it goes into; null for none.
  final String? place;

  /// What its name starts with, such as the tags a Session's pool is
  /// filtered by (#220).
  final String text;

  /// Whether it offers "Met with someone…" (obf-1203), as from "+".
  final bool metWith;

  const TallyFormScreen({
    super.key,
    required this.notes,
    this.place,
    this.text = '',
    this.metWith = false,
  });

  @override
  State<TallyFormScreen> createState() => _TallyFormScreenState();
}

class _TallyFormScreenState extends State<TallyFormScreen> {
  late final UnitSystem _system = deviceUnitSystem(widget.notes.store);

  /// The names the known units are matched by, in every language.
  late final _unitNames = unitNames(
    AppLocalizations.supportedLocales.map(lookupAppLocalizations),
    _system,
  );
  late final _name = TextEditingController(text: widget.text);
  final _nameFocus = FocusNode();
  final _fields = [_FieldDraft()];
  var _nameMissing = false;
  var _fieldsMissing = false;

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    for (final field in _fields) {
      field.dispose();
    }
    super.dispose();
  }

  void _addField() {
    final field = _FieldDraft();
    setState(() => _fields.add(field));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) field.focus.requestFocus();
    });
  }

  /// Whether anything differs from the page as it opened (#275).
  bool _changed() =>
      _name.text.trim() != widget.text.trim() ||
      _fields.length > 1 ||
      _fields.any((field) => field.touched);

  /// Whether Save would make the Tally.
  bool _valid() {
    final kept = _fields.where((field) => field.name.text.trim().isNotEmpty);
    return _name.text.trim().isNotEmpty &&
        kept.isNotEmpty &&
        !kept.any(
          (field) =>
              field.typedTarget.isNotEmpty && field.target(_system) == null,
        );
  }

  void _save() {
    final name = _name.text.trim();
    final kept = [
      for (final field in _fields)
        if (field.name.text.trim().isNotEmpty) field,
    ];
    setState(() {
      _nameMissing = name.isEmpty;
      _fieldsMissing = kept.isEmpty;
      for (final field in _fields) {
        field.targetInvalid =
            kept.contains(field) &&
            field.typedTarget.isNotEmpty &&
            field.target(_system) == null;
      }
    });
    // The field to fix comes into view.
    if (_nameMissing) {
      showField(_nameFocus);
      return;
    }
    if (_fieldsMissing) {
      showField(_fields.first.focus);
      return;
    }
    for (final field in kept) {
      if (field.targetInvalid) {
        showField(field.focus);
        return;
      }
    }
    final notes = widget.notes;
    final tallies = Tallies(notes.store);
    final id = notes.store.batch(() {
      final note = notes.capture(name, place: widget.place);
      for (final field in kept) {
        tallies.addField(
          note.id,
          name: field.name.text.trim(),
          unit: field.unit(_system),
          target: field.target(_system),
          rule: field.check ? TallyRule.sum : field.rule,
          check: field.check,
        );
      }
      return note.id;
    });
    Navigator.of(context).pop(id);
  }

  /// "Met with someone…" (obf-1203): asks who was met, a Person picked
  /// or a new one made of the name typed in the page's place (obf-1244),
  /// and makes their Tally there, holding the Relation "Met" to the
  /// Person, which the page pops; what was typed on the page goes. A new
  /// Person that is the first offers the Area for people, as the first
  /// Person does. Leaving the dialog makes nothing.
  Future<void> _metWith() async {
    final t = context.t;
    final store = widget.notes.store;
    final persons = PersonNotes(store);
    final picked = await showDialog<_MetPick>(
      context: context,
      builder: (_) => _MetWithDialog(persons: _personsShown()),
    );
    if (!mounted || picked == null) return;
    final known = picked.personId;
    // A sync while it asked may have taken the Person away.
    if (known != null && !_personsShown().any((p) => p.id == known)) return;
    final (tally, person) = store.batch(() {
      final person = known ?? persons.add(picked.name, place: widget.place);
      final tally = Tallies(store).makeMetWithPerson(
        person,
        prefix: t.tallyMetWithPrefix,
        check: t.tallyMetField,
        place: widget.place,
      );
      return (tally, person);
    });
    if (known == null) await offerPeopleArea(context, store, person);
    if (!mounted) return;
    Navigator.of(context).pop(tally);
  }

  /// The Persons "Met with someone…" offers, by name: those in the lists
  /// with a name, but those of a closed locked Area.
  List<({String id, String name})> _personsShown() {
    final store = widget.notes.store;
    final persons = PersonNotes(store);
    final shown = [
      for (final placed in placeNotesShown(Places(store), [
        for (final note in widget.notes.all())
          if (persons.isPerson(note.id)) note,
      ], LockScope.of(context)))
        if (NoteKinds.name(placed.note.screenText).trim() case final name
            when name.isNotEmpty)
          (id: placed.note.id, name: name),
    ];
    shown.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return shown;
  }

  /// The kind's editor: a number or a Check field; a pick closes it.
  Future<void> _editKind(_FieldDraft field) async {
    final t = context.t;
    final picked = await showDialog<bool>(
      context: context,
      builder: (context) => BadgeDialog(
        setting: t.tallyFieldKind,
        icon: Icons.check_box_outlined,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            ChoiceChips<bool>(
              key: const ValueKey('tally-field-kind'),
              value: field.check,
              onChanged: (check) => Navigator.of(context).pop(check),
              options: [
                RadioOption(
                  key: const ValueKey('tally-field-kind-number'),
                  value: false,
                  title: Text(t.tallyFieldKindNumber),
                ),
                RadioOption(
                  key: const ValueKey('tally-field-kind-check'),
                  value: true,
                  title: Text(t.tallyFieldKindCheck),
                ),
              ],
            ),
            Text(
              t.tallyFieldKindCheckDetail,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
    if (!mounted || picked == null) return;
    setState(() => field.check = picked);
  }

  /// The rule's editor: its two choices as radio buttons; a pick closes
  /// it.
  Future<void> _editRule(_FieldDraft field) async {
    final t = context.t;
    final picked = await showDialog<TallyRule>(
      context: context,
      builder: (context) => BadgeDialog(
        setting: t.tallyRule,
        icon: Icons.functions,
        content: ChoiceChips<TallyRule>(
          key: const ValueKey('tally-rule'),
          value: field.rule,
          onChanged: (rule) => Navigator.of(context).pop(rule),
          options: [
            RadioOption(
              key: const ValueKey('tally-rule-sum'),
              value: TallyRule.sum,
              title: Text(t.tallyRuleSum),
            ),
            RadioOption(
              key: const ValueKey('tally-rule-max'),
              value: TallyRule.max,
              title: Text(t.tallyRuleMax),
            ),
          ],
        ),
      ),
    );
    if (!mounted || picked == null) return;
    setState(() {
      field.rule = picked;
      field.rulePicked = true;
    });
  }

  /// The unit's editor: the unit typed, with the known units it may mean
  /// as suggestions under it. It changes the field as it is typed.
  Future<void> _editUnit(_FieldDraft field) => showDialog<void>(
    context: context,
    builder: (context) => _UnitDialog(
      field: field,
      system: _system,
      names: _unitNames,
      onChanged: () => setState(() {
        if (!field.rulePicked) {
          field.rule = TallyUnits.defaultRule(
            TallyUnits.kindOf(field.unit(_system)),
          );
        }
      }),
    ),
  );

  /// The target's editor: a number in the field's unit, or nothing.
  Future<void> _editTarget(_FieldDraft field) => showDialog<void>(
    context: context,
    builder: (context) => _TargetDialog(
      field: field,
      system: _system,
      onChanged: () => setState(() => field.targetInvalid = false),
    ),
  );

  Widget _fieldRow(AppLocalizations t, int index, _FieldDraft field) {
    final unit = shownUnit(field.unit(_system), _system);
    final target = field.targetText.trim();
    final error = TextStyle(color: Theme.of(context).colorScheme.error);
    // One field of the Fields group in the page's one card (obf-1118),
    // a line above all but the first.
    return Column(
      key: ValueKey('tally-form-field-$index'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (index > 0) const Divider(height: 32),
        TextField(
          key: ValueKey('tally-form-field-name-$index'),
          controller: field.name,
          focusNode: field.focus,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: t.tallyFieldName,
            hintText: t.tallyFieldNameHint,
            errorText: index == 0 && _fieldsMissing
                ? t.tallyFieldsMissing
                : null,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            SettingBadge(
              key: ValueKey('tally-form-kind-$index'),
              setting: t.tallyFieldKind,
              icon: Icons.check_box_outlined,
              value: field.check
                  ? t.tallyFieldKindCheck
                  : t.tallyFieldKindNumber,
              onTap: (_) => _editKind(field),
            ),
            if (!field.check)
              SettingBadge(
                key: ValueKey('tally-form-rule-$index'),
                setting: t.tallyRule,
                icon: Icons.functions,
                value: field.rule == TallyRule.sum
                    ? t.tallyRuleSumShort
                    : t.tallyRuleMaxShort,
                valueIcon: tallyRuleIcon(field.rule),
                onTap: (_) => _editRule(field),
              ),
            if (!field.check)
              SettingBadge(
                key: ValueKey('tally-form-unit-$index'),
                setting: t.tallyUnit,
                icon: Icons.straighten,
                value: unit.isEmpty ? t.tallyNoUnit : unit,
                onTap: (_) => _editUnit(field),
              ),
            // A Check field shows its ticked days, never a target
            // (obf-1381).
            if (!field.check)
              SettingBadge(
                key: ValueKey('tally-form-target-$index'),
                setting: t.tallyTargetBadge,
                icon: Icons.track_changes,
                value: target.isEmpty
                    ? t.tallyNoTarget
                    : unit.isEmpty
                    ? target
                    : '$target $unit',
                onTap: (_) => _editTarget(field),
              ),
          ],
        ),
        if (field.targetInvalid && !field.check)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              t.tallyNotANumber,
              key: ValueKey('tally-form-target-error-$index'),
              style: error,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return LeaveSaves(
      changed: _changed,
      valid: _valid,
      save: _save,
      // Save shows what to fix without saving.
      onKeep: _save,
      child: Scaffold(
        appBar: pageBar(
          context,
          title: t.newTally,
          actions: [
            TextButton(
              key: const ValueKey('tally-form-save'),
              onPressed: _save,
              child: ActionWords(Icons.save_outlined, Text(t.save)),
            ),
          ],
        ),
        // A short page, built whole, so a field to fix can come into view.
        body: SingleChildScrollView(
          padding: clearOfSystemBars(context, const EdgeInsets.all(16)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Above the page's card, clear of the keyboard the name
              // brings up.
              if (widget.metWith)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      key: const ValueKey('tally-form-met-with'),
                      onPressed: _metWith,
                      icon: besideWords(
                        context,
                        const Icon(Icons.people_outline),
                      ),
                      label: ActionWords(
                        Icons.people_outline,
                        Text(t.tallyMetWith),
                      ),
                    ),
                  ),
                ),
              // One card for the page, its fields in headed groups
              // (obf-1118).
              EditorPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const ValueKey('tally-form-name'),
                      controller: _name,
                      focusNode: _nameFocus,
                      autofocus: true,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        labelText: t.kindName,
                        errorText: _nameMissing ? t.kindNameMissing : null,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(t.tallyFields, style: sectionHeading(context)),
                    const SizedBox(height: 8),
                    for (final (index, field) in _fields.indexed)
                      _fieldRow(t, index, field),
                    const SizedBox(height: 16),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        key: const ValueKey('tally-form-add-field'),
                        onPressed: _addField,
                        icon: besideWords(context, const Icon(Icons.add)),
                        label: ActionWords(Icons.add, Text(t.tallyAddField)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The unit badge's editor on the New Tally page.
class _UnitDialog extends StatefulWidget {
  final _FieldDraft field;
  final UnitSystem system;
  final Map<String, List<String>> names;
  final VoidCallback onChanged;

  const _UnitDialog({
    required this.field,
    required this.system,
    required this.names,
    required this.onChanged,
  });

  @override
  State<_UnitDialog> createState() => _UnitDialogState();
}

class _UnitDialogState extends State<_UnitDialog> {
  late final _text = TextEditingController(text: widget.field.unitText);
  late var _matches = _match();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  List<KnownUnit> _match() =>
      matchingUnits(_text.text, widget.system, widget.names);

  void _typed() {
    widget.field.unitText = _text.text;
    setState(() => _matches = _match());
    widget.onChanged();
  }

  void _pick(KnownUnit known) {
    final shown = shownUnit(known.code, widget.system);
    widget.field.picked = known.code;
    _text.value = TextEditingValue(
      text: shown,
      selection: TextSelection.collapsed(offset: shown.length),
    );
    _typed();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return BadgeDialog(
      setting: t.tallyUnit,
      icon: Icons.straighten,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('tally-unit-text'),
            controller: _text,
            autofocus: true,
            decoration: InputDecoration(
              hintText: t.tallyUnitHint,
              helperText: t.tallyUnitHelper,
              helperMaxLines: 3,
            ),
            onChanged: (_) {
              widget.field.picked = null;
              _typed();
            },
            onSubmitted: (_) => Navigator.of(context).pop(),
          ),
          UnitSuggestions(
            matches: _matches,
            system: widget.system,
            onPick: _pick,
          ),
        ],
      ),
    );
  }
}

/// The target badge's editor on the New Tally page.
class _TargetDialog extends StatefulWidget {
  final _FieldDraft field;
  final UnitSystem system;
  final VoidCallback onChanged;

  const _TargetDialog({
    required this.field,
    required this.system,
    required this.onChanged,
  });

  @override
  State<_TargetDialog> createState() => _TargetDialogState();
}

class _TargetDialogState extends State<_TargetDialog> {
  late final _text = TextEditingController(text: widget.field.targetText);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final field = widget.field;
    final typed = _text.text.trim();
    final invalid = typed.isNotEmpty && field.target(widget.system) == null;
    return BadgeDialog(
      setting: t.tallyTargetBadge,
      icon: Icons.track_changes,
      content: TextField(
        key: const ValueKey('tally-field-target'),
        controller: _text,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(
          signed: true,
          decimal: true,
        ),
        decoration: InputDecoration(
          labelText: t.tallyTarget,
          helperText: t.tallyTargetHint,
          suffixText: shownUnit(field.unit(widget.system), widget.system),
          errorText: invalid ? t.tallyNotANumber : null,
          errorMaxLines: 3,
        ),
        onChanged: (_) {
          field.targetText = _text.text;
          setState(() {});
          widget.onChanged();
        },
        onSubmitted: (_) => Navigator.of(context).pop(),
      ),
    );
  }
}

/// Who "Met with someone…" met (obf-1244): the Person picked, or the
/// name of a new one.
class _MetPick {
  final String? personId;
  final String name;

  const _MetPick({this.personId, this.name = ''});
}

/// "Who did you meet?" (obf-1244): a name, with the Persons whose name
/// holds what is typed listed under it, all of them while nothing is; a
/// tap on one picks it, "New Person" makes one of the name typed.
class _MetWithDialog extends StatefulWidget {
  final List<({String id, String name})> persons;

  const _MetWithDialog({required this.persons});

  @override
  State<_MetWithDialog> createState() => _MetWithDialogState();
}

class _MetWithDialogState extends State<_MetWithDialog> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _create() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    Navigator.of(context).pop(_MetPick(name: name));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final typed = _name.text.trim().toLowerCase();
    final matching = [
      for (final person in widget.persons)
        if (person.name.toLowerCase().contains(typed)) person,
    ];
    return AlertDialog(
      key: const ValueKey('met-with-dialog'),
      title: Text(t.tallyMetWithTitle),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('met-with-name'),
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(hintText: t.tallyMetWithHint),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _create(),
            ),
            if (matching.isNotEmpty)
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final person in matching)
                      ListTile(
                        key: ValueKey('met-with-person:${person.id}'),
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.person_outline),
                        title: Text(person.name),
                        onTap: () =>
                            Navigator.of(context)
                                .pop(_MetPick(personId: person.id)),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: ActionWords(Icons.close, Text(t.cancel)),
        ),
        FilledButton(
          key: const ValueKey('met-with-new-person'),
          onPressed: _name.text.trim().isEmpty ? null : _create,
          child: ActionWords(
            Icons.person_add_alt_1_outlined,
            Text(t.tallyMetWithNewPerson),
          ),
        ),
      ],
    );
  }
}
