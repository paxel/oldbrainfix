# UI laws

Rules every screen follows. Check a change against them before it lands;
a screen that breaks one is a bug, not a style choice. Terms are those of
`CONTEXT.md`. #n refers to issue n on https://github.com/paxel/oldbrainfix/issues.

The laws come in three parts (#196): **Both apps** binds the phone and the
desktop alike; **Phone** and **Desktop** hold what only one app does, and
replace a law of Both apps where they say so. A desktop law marked
"(draft, #196)" waits for the user's review.

## Design system

The building blocks every screen is made of, defined once for both apps
(obf-1081, C24). This section stands before the three parts and binds
the phone and the desktop alike. A screen uses these blocks and invents
no others; a block missing here is added here first. The page that
shows each one live was approved on 2026-11-24 (obf-1081), and each
app builds its screens from one shared widget set.

- **Everything tappable is recognisable as tappable** (obf-1081): a
  fill, an outline, or the accent's colour on its words and icon says
  "this does something". A label with an icon in the text's or the weak
  text's colour, without a frame, is never the only sign of an action;
  text in the weak colour reads as a hint, never as a button.

### Buttons

There are three kinds, and an action takes the first that fits.

- **Filled: the main action.** At most one on a dialog or page (Save,
  Create, Done, Use, Restore, Continue), on the accent with its words
  in `on_accent`. An action that deletes or removes (Delete, Remove,
  Move to trash) is filled on the error colour instead. Phone:
  `FilledButton` / `FilledButton.icon`, and `DestructiveButton` in
  `look.dart`. Desktop: `theme::primary`,
  `theme::main_action` (which Ctrl+Enter also runs) and
  `theme::destructive` in `theme.rs`. Do not use it for a second action
  beside the main one, nor as a page's only way to leave. A page's bar
  is the exception: Save there stays the bar's labelled button, as
  "The bar" says, and the filled kind is for the actions inside the
  page (obf-1105).
- **Outlined: a standing action that is not the main one.** It has a
  1 px outline and its words, an icon before them where one says more,
  for example the quick note's full-width "Open in the editor"
  (obf-1080) or the list band's "+ New Note", "View" and "Show Notes
  by…" (obf-1067). Phone: `OutlinedButton` / `OutlinedButton.icon`,
  which `lookTheme`'s `outlinedButtonTheme` in `look.dart` gives the
  tonal fill with the outline. Desktop: every button egui draws (`ui.button`, `Button::new`) wears
  the secondary look of "Buttons look like buttons" (Desktop ▸ Buttons
  and look, #218), a tonal fill with the outline, except Cancel and
  Close in a dialog's action row, which are text buttons without an
  icon (`design::row_button`, obf-1102); `band_button` in
  `app.rs` draws that frame at the band's height, and
  `capture_choices::open_in_editor` wears it across the width
  (obf-1081). Do not use it for the main action or in a menu.
- **The Dashboard's navigation buttons are the outlined kind, tall**
  (obf-1276): the outline and tonal fill of the outlined kind, radius
  16, 88 high, in columns of equal width, two on a phone and up to four
  as the page grows; inside, at the left, the place's icon over its
  words, both in the accent, and under them its count in the weak
  colour, where one says what waits, else nothing. A screen reader reads
  the words and the count as one. Phone: `DashboardButton` in
  `dashboard_screen.dart`. Desktop: `dashboard_view::button`. Use it
  only on the Dashboard. Its Quick section's buttons (obf-1277) are the
  plain outlined kind, an icon before the words, 48 high, in the same
  columns. Phone: `QuickButton` in `dashboard_screen.dart`. Desktop:
  `dashboard_view::quick_button`.
- **Text with icon: a lesser action inside a card or a row** ("Copy
  text", the Frogs' "Another one"). It has no frame: the icon and the
  words are both in the accent, which is what makes it a button, and it
  gets a tinted ground under the finger or pointer. Phone:
  `TextButton.icon`. Desktop: `design::text_button` in `design.rs`
  (obf-1081), its words and icon in the accent's text colour. Do not draw it
  in the text's or the weak colour, and do not leave out its icon. A
  dialog's action row is the one place a text button goes without an
  icon (Cancel, Close, Not now beside the filled main action), because
  the row itself shows that these are its buttons; desktop:
  `design::row_button` (obf-1102).
- Icon-only buttons (⋮, the pencil, the view button, the format bar)
  get a rounded ground under the pointer and the ring while focused
  (desktop `theme::icon_button_back`, phone `IconButton`), and they
  always have a tooltip and a screen-reader label. On the desktop the
  count stepper's − and + wear the outlined kind's frame in place of
  that ground (`design::framed_icon_button`, obf-1112). Menu entries stay
  flat, links stay links, and badges keep their own look (#192).
- **The setting badge is a block of its own** (#160, obf-1117): a
  Note's setting in the Note editor and the Note dialog is a split box
  with radius 8, its icon in a tinted cell on the left and its value on
  the right, a drop-down mark after the value where a tap opens a
  choice. The phone's Ask page has one over its question field, the
  model (obf-1346). It is neither a button nor a chip; the buttons beside it in a
  group keep their own kind and shape. Phone: `setting_badges.dart`.
  Desktop: `setting_badges.rs`. On the desktop's Ask panel one such
  badge stands left of the question field, in its row (obf-1346,
  `ask_view.rs`): the model, its value the model asked as short text
  with ▾, whose click opens the models the provider listed and were not
  taken off, the one asked marked, each with its ✕, and last the field
  "Other model…", taken with Enter. Over the field stand two named choices
  side by side, "Read only" and "May change Notes", the active one filled
  (obf-1419), the second at first, kept on this computer only
  (`ask:mayChange`). All are greyed while a question is asked. With Read
  only, Ask is told the prompt that only reads
  and offered only the tools that read; a change tool called anyway is
  refused and opens no AI Task.

### The header band

- **One band carries a list's or a picker's search** (#351, obf-1041,
  obf-1064, obf-1088). It is filled with a tone set off from the
  ground, has a line along its bottom, and whatever scrolls goes under
  that line. On the desktop the band of a list of Notes has two rows:
  back, forward and the path with the place as its title (22), then
  the search field (its text 16), the view switch, "Show Notes by…"
  with its chips, and "+ New Note", all one height (36), wrapping under
  the field below 200 wide; while two or more cards are selected, the
  selection bar is its last row (obf-1205, Desktop ▸ Cards and
  selection).
- Phone: `SearchBand`, and `SearchHeaderSliver` for a list that scrolls
  it away, followed by `SearchHeaderLine`, whose line stays under the
  bar once the band is gone (obf-1129), in `browser.dart`; its fill is
  `searchHeaderColour`, the
  marks' tone (`LookTones.mark` in `look.dart`). Desktop:
  `theme::search_band` with `theme::band_fill`, and `list_band` /
  `band_tools` with `BandSizes` in `app.rs`.
- Use it on every page or dialog that searches what it lists. Do not
  use it as a decoration on a page without a search, and never put a
  second band under it.

### Cards

- **A card is an embossed panel, radius 16**: the card fill, a shade
  below and right, a highlight above and left, and a stronger lift for
  important ones (see Cards). Phone: `Embossed` in `look.dart`. Desktop:
  `theme::embossed`, laid out by `embossed` / `agenda_card` in `app.rs`.
  An Area's colour runs down its left edge, 6 wide (`theme::area_band`).
  An Area's colour is drawn everywhere in its shade for the look, at
  least 3:1 to the ground, the question marks and the cards (phone
  `areaColour`, desktop `area_colour`, obf-1156); a Topic's icon is
  drawn in its Area's colour. The icons to pick stand by theme under its
  heading (obf-1424), each told apart from the others of its theme at a
  small size and named for what it shows, for a screen reader and on a
  long press or hover. A new one is shown to a reader who does not know
  the app first; one they cannot name does not join. Above them one
  emoji of the person's own can be typed (obf-1426): it keeps its own
  colours, stands in the square an icon takes, and is drawn by the same
  function everywhere (phone `placeIcon`, desktop `place_icon` and
  `paint_symbol`), on the desktop from the bundled colour font.
- Its kinds are a Note's card (`NoteCard`, padding 16, on the desktop
  14; the card text is 16), a Settings section's card with its title on top
  (obf-1085, phone `SettingsSection`), and the one card of a Checklist,
  Shopping List or Tally, its name, description and content together
  (obf-1071).
- Use a card for a thing (a Note or a section of settings) that stands
  over the question marks. Do not nest a card in a card, and do not
  give a Section, a Line or a field a card of its own.

### Chips

- **A chip is a short, tappable word with rounded ends**, a 1 px
  outline, and its fill tinted with the accent while picked (the phone
  gives Material's chip the pill and 32 inside the outline once, in
  `lookTheme`'s `chipTheme` in `look.dart`; the desktop
  `design::Chip` and `design::chip` in `design.rs`, a full pill 32
  high, in a list's band the band's 36, obf-1081). There are
  three uses:
  - **Filter chips** pick what a list shows and can be taken back
    (the Session pool's tags, #220; a Routine's weekdays; the person
    filter's kept people, whose ✕ takes them out, obf-1064). Phone:
    `FilterChip` / `InputChip`. Desktop: `design::chip`, a kept
    person's with `Chip::closing`.
  - **Tag chips** start a search for a tag, as do the tags a typed "#…"
    suggests; the row ends in "All tags…" (obf-1074), and on the
    phone's Areas list starts with it (obf-1316).
    Phone: `TagChipRow` (`ActionChip`) in `tag_tree_screen.dart`.
    Desktop: `tag_tree_view::most_used_row` and
    `tag_tree_view::suggestions`, of `design::Chip`.
  - **Choice chips** pick exactly one of a few short options (Theme,
    Text size). Phone: `ChoiceChips` in `look.dart`. Desktop:
    `chip_row` in `app.rs` (`Chip::radio`).
- Use a chip for a short word in a row of equals. Do not use one for
  an action with a consequence (use a button), nor for a choice with
  details (that is a `RadioColumn` or `radio_column`).

### Fields

- **Fields share one height** (obf-1128): on the desktop a framed
  single-line field is as tall as a button beside it, whatever its
  font and the text size, its text 8 inside the outline at the sides.
  Desktop: `theme::field`, and `theme::field_margin` for a field in
  another font. A list's search field is the band's 36 (`band_search`
  in `app.rs`); a field without a frame inside a card, a cell or a
  Line keeps its own measures.
- **An editable combo box is a field with a list beside it**
  (obf-1287): what it holds is typed, or picked from its list, which
  offers every row whatever the field holds. Phone: `DropdownMenu`
  with `enableFilter` off, its outline as every field's
  (`make_login_dialog.dart`). Desktop: `theme::field` and beside it the
  ▾ step button whose popup lists the rows (`ask_view::model_box`,
  `make_login::combo_box`). Use it where a value is mostly one of a
  few known rows but may be anything; a choice of exactly those rows
  is a choice chip or a radio column.

### Spacing and type

- **Spacing comes in steps of 4, 8, 12, 16, 24 and 32** (logical pixels
  on the phone, points on the desktop) for the room between blocks and
  a card's padding. Use 4 between a control's parts, 8 between chips,
  the rows of a card or the controls of a row, 12 between groups, 16
  for a card's padding and the page's side gutter, and 24 or 32 between
  sections. Any other step there is a break. A block's own inner
  measures (a button's 10 × 4 padding, a chip's, the Area band's 6) are
  part of its look and stay as this section gives them.
- **Text sizes**: content (a card's text, Lines, typed text, Ask's
  answers on the desktop, obf-1229) is 16 and
  grows with Text size (#326; phone `bodyLarge` in `ContentText`,
  desktop `theme::content`). A page's or band's title is 22 (phone
  `titleLarge`, desktop egui's heading text style, `ui.heading`, and
  `BandSizes::title`, both `theme::TITLE`, obf-1121). A dialog's heading is
  Material's dialog title on the phone and 18 strong on the desktop
  (`design::dialog_title`, obf-1125). A card's or section's heading is 16
  medium (phone `titleMedium`, through `sectionHeading` in `look.dart`,
  obf-1124), on the desktop strong. Strong text on the desktop is set
  off by the theme's strong tone (`TextTones::strong`, darker than the
  text in light, brighter in dark) and carries no colour of its own,
  which would win over it (obf-1126). Labels and
  buttons are 14 (phone `labelLarge` / `bodyMedium`, desktop egui's
  body and button text styles, `theme::LABEL`). A caption, meta line
  or hint is 12 in the weak colour (phone `bodySmall`, desktop
  `.small()`, `theme::CAPTION`). The desktop sets these once in egui's
  text styles (`theme::install`), grown by Text size as content is
  (obf-1081). Fat fingers grows all of them (#224); on the phone Text
  size grows only content.

## Both apps

### Navigation

- Every browser level (Areas, Topics, Notes) has a "+" that adds the
  thing shown on that level. On the Areas list it adds an Area. **In an
  Area, a Topic and All Notes "+" offers Note, Checklist, Shopping
  List, Tally, Session and Frog** (#161), and in an Area New Topic
  (obf-1014);
  Session, Frog and Topic only for who may set them up, and Tally,
  Session, Frog and Topic only in Advanced (#197). What it makes is
  filed into the Area or Topic shown, from All Notes into none: Note
  opens Capture; Checklist and Shopping List ask their name, then open
  the editor with the cursor in the first Line or the field at the top;
  Frog asks its name only. **Tally is one page**: its name, a row per
  field, one at first, with "Add field" for the next, each field's rule,
  unit and target as badges whose tap opens their small editor, the unit
  typed with suggestions; rows left without a name are dropped on Save.
  **Session is one page**: its name, its pool as a list of checkboxes
  ending in "New Tally", which opens the Tally page and comes back with
  that Tally ticked, then its count, rule and schedule as badges, the
  schedule every day, all day, at first; it makes the Session's Note
  with its first Routine (#191). **Every Session pool list filters by
  tag** (#220), on this page, the Session Note's page and the Routine
  editor: the #tags of its Tallies' texts as filter chips above it,
  those most Tallies carry first; the Tallies carrying any chip picked,
  or a tag nested under it (`#sport/run` under `#sport`, #267), show,
  ticks the filter hides stay and a line counts them, "New Tally"
  starts its name with the tags picked, and Rolling's order moves only
  unfiltered. The filter is a view, kept while the page is open, never
  stored. Leaving a name dialog without Create makes nothing. **Leaving
  saves what is valid and asks only about what isn't** (#275, Q658):
  the Tally and Session pages, the Routine editor and a Tally entry,
  left by Back, the swipe back or the bar's arrow, on the desktop by
  Esc, a click beside the dialog, Alt+Left or the mouse's back button,
  save as their Save does once something changed; when it can't be saved, a schedule that
  never happens or an empty required value, they ask once "Discard
  changes?", Discard or Keep editing, which shows what to fix. Left as
  they opened they make nothing; a Tally made on the way stays. The
  desktop's Cancel leaves without saving.
- **Nothing slides in from the bottom**, anywhere: a bottom sheet is a
  bug. A menu opens where the finger is; choices that outgrow a menu
  are a page.
- **Simple or Advanced** (#197, ADR 0041) is one switch of the
  person, asked on the first start's Starter Set page above the Areas,
  two radio buttons with Simple picked, and changed in Settings ▸ Help
  ▸ Complexity (obf-1284). **Simple hides only making**:
  Tally, Session, Frog and Topic in "+", New Topic… in File into…
  (#272), Frog and Session in every spawn menu, New Session, Tally and
  Session in the kind badge, "Make it a Tally", the format bar, and
  roles when sharing and in People.
  What exists shows and works as in Advanced, but for one setting: a
  Ring's Re-nag and Escalation are set in Advanced only, and still ring
  in Simple (obf-1257). Never chosen is Advanced.

### Clicks and taps

- A checkbox or switch is the only thing that toggles state; the row
  around it does not.
- **A tick shows at once** (#338, Q752): a box ticks, and its Line
  strikes through, in the frame of the tap or click; the save follows
  after that frame. A save that fails shows the box as stored again and
  says so at the top. On the phone, on the desktop, everywhere a box is.
- **A time budget** (#339, Q753): every tap or click shows its effect
  within 100 ms, every page change within 500 ms, counted from the tap to
  the frame that shows it. A notification tapped while the app runs
  opens what it is about within the 500 ms (obf-1039). On the phone and
  on the desktop.
- **A tap that does something shows a green "!"** (obf-1143,
  obf-1204), as cat(a)log's paw: every tap or click that does
  something shows a green "!" 56 high above the finger, on the desktop
  above the pointer. That is a button of any kind (filled, outlined,
  text and icon buttons and the "+"), a card, a row, a menu's entry, a
  chip, a switch, a checkbox, a choice and a selection. A tap into a
  text field or on plain text, a drag and a greyed control show none.
  It grows and fades out over 0.9 s, silent, drawn over dialogs too,
  taking no touch and saying nothing to a screen reader. An action
  that ends more than half a second after its tap shows a second "!"
  where it was tapped once it is done: green when it went, red in the
  error colour when it failed; one stopped by Abort or Stop shows
  none. With the system's "remove animations" it stands still and goes
  after 0.9 s, on the phone; the desktop reads no such setting. A
  switch in Settings ▸ Look (on the desktop Settings ▸ This computer)
  turns both off on that Device; it is on from the start.
- **The desktop's "!"** (obf-1143, obf-1204): a click with the mouse
  shows it, also in a Note's own window and the capture popup; a click
  by the keyboard or a screen reader shows none. The second "!" follows
  a click in the main window that starts an Import, writing or
  rebuilding the vault, saving or opening a Pack or an AXT file,
  opening or adding a Backup's Notes, Back up now, a question to Ask,
  reading a recording, photo or file again, opening a Legacy copy,
  emptying the trash or deleting an Area.

### Announcements

- Everything the app has to say goes to the top of the screen, under
  the status bar: one announcement at a time, the page pushed down
  below it. Nothing ever appears at the bottom, where the gestures and
  the keyboard live: a snackbar is a bug.
- An announcement goes by itself or by a tap; it is never swiped away.
  A horizontal swipe stays navigation only.
- An announcement says only that a job finished, failed or waits; the
  tap opens the details, or, on an offer, does what its last word
  names: "Undo" undoes, and "Show", after a Note made that the person
  filter hides (obf-1070), clears the filter. Values never go into an
  announcement.
- A quick local success the screen already shows (copied, saved) gets
  no announcement. The one exception is the phone's offer to undo what
  was just deleted, skipped or moved to tomorrow (#268, #269; see Phone,
  "Announcements").
- A failure's tap opens a dialog with cause, fix and the full text,
  Close and Report; the page it belongs to is a line inside, not a
  third button.
  The one exception is a join by pair code that broke off (obf-1170):
  tried three times, it says "The sync stopped before it finished. Both
  Devices on the same Wi-Fi? Try again." on one line, with no dialog
  and no Report: the user can act on it, a developer could not.
- An answer to a form field (name taken, not a code) is that field's
  own error text, red, under the field. A taken Area or Topic name shows
  it as it is typed and greys out Create or Rename, the text kept
  (obf-1220).
- **The playing bar is no announcement** (obf-1155): while a recording
  plays, and its Note is left, every screen shows a slim bar at the
  top, under the status bar (on the desktop under the menu bar, and at
  the top of a dialog where its announcements go), pushing the page
  down; never at the bottom. It holds the Note's name, its first line
  as rows show it, whose tap opens the Note, and Stop. A recording of a
  closed locked Area, or any behind the App Lock, reads "Private
  recording", and the tap asks to unlock first. It goes once the
  recording ends or stops, and does not show on the page or dialog of
  the Note playing, where its own stop button is. It stacks: the bar
  stays on top and the one announcement shows under it, both pushing
  the page down. Phone: `PlayingBar` in `playing_bar.dart`. Desktop:
  `playing_bar` in `app.rs`.

### Capture

- **Capture never asks anything and never needs unlocking.** The App
  Lock and Area Locks guard browsing, not Capture.
- Voice recording starts at once and **ends by tapping one big stop
  button**. No hold-to-talk; a pause ends it only where "End a
  recording after a pause" in Settings ▸ Capture is set on that Device
  (obf-1053), as Stop ends it. After Stop, and after
  the photo or the pictures picked, the user is on the capture screen
  with the recording or photo on it and room to type. Leaving saves.
- **The quick note is the text, three Nudge buttons and Open in the
  editor, nothing else** (#352): the text field at the top, under it
  remind me in **10 min, 30 min, 1 h**, and under them Open in the
  editor, a full-width outlined button with the editor's pencil
  (obf-1080), which saves the Note as leaving does and opens it in the
  full editor in its place (on the desktop the Note dialog). On the phone they sit right under the text field and do
  not move when the keyboard opens (#396); a long text scrolls and they
  stay above the keyboard. Simple and Advanced alike, on the phone, in the desktop's
  quick note dialog and in the capture popup. No Save and no Back on
  top: Android's system Back saves, the iPhone keeps a back arrow top
  left that saves, the desktop's Esc and the dialog's cross save, each
  as the 1 h button does; an empty text saves nothing. Everything else,
  Photo, Voice, Gallery, Paste, File, the Kind, Add to Note… (there Merge
  into…), Remind me…, File into…, the Frog, the Importance and the format bar, lives
  in the full editor and the Note dialog. An entry point that starts
  with something, voice, the camera, a picker, the clipboard or a share,
  still opens the quick note with it: what it brought shows above the
  text, and Open in the editor takes it on; an Area's or a Topic's "+"
  opens the full editor instead (obf-1140).
- Leaving without tapping a Nudge button means 1 h. The three are
  actions, not a choice of value: a tap saves the Note with that Nudge
  time, so the single-choice law does not apply to them. Where the
  Device switched the Nudge buttons off (Settings ▸ Quick note), one
  Save takes their place, and it nudges in 1 h as leaving does.
- **The Kind is the full editor's** (#352): the quick note makes a Plain
  Note; its kind badge, in the Note editor and the Note dialog, makes it a
  Checklist, a Shopping List, a Tally or a Session, each line a Line
  unless the first is a heading, which is then its Name (#309).
- **Add to a Shopping List**, in the Note editor and the Note dialog
  (#352), makes each line of a Plain Note a Line of the list picked, and
  keeps no Note. It is offered only for a Note that holds no photo, file
  or Section and has nothing spawned from it. **A Note with a recording
  is offered it with a speech model or without** (#311, Q716): it stays
  on the list as a Section under a tear line, so a misheard item can be
  listened to, and its typed lines become Lines at once. The items said
  in the recording's Transcript become Lines too, split at commas, at
  "und" and "and" and at the pauses Whisper marks; at once when it is
  transcribed already, else as soon as it is, on this Device or another,
  also when the speech model is downloaded later. They are added once:
  transcribing again adds nothing.
- **Everything is saved together** when the user leaves the screen or
  taps a Nudge button, Save or Open in the editor. Nothing is half-saved: for an
  empty Note nothing is saved.
- **A sorted Note needs no Nudge.** From an Area or a Topic a new Note
  skips the quick note (obf-1140): who is there has taken the time to
  sort, and its "+" ▸ Note opens the full editor, the phone's Note editor
  and the desktop's Note dialog, on a new Note filed there without a
  Nudge. Left with nothing in it, it makes nothing. The widgets, the
  Dashboard's Quick section (obf-1277), the lock screen, the tray, Quick
  note and All Notes keep the quick note, and so does a file dropped onto an Area or a Topic on
  the desktop, which files it there with one Save and no Nudge.

### Agenda

- **The Agenda holds what time triggers, and makes Reminders, Routines
  and Sessions**: **New Reminder**, **New Routine** and **New Session**
  (only in Advanced, #197) each open the editor of a new one whose Note
  is the text typed there. On the phone they are what the Agenda's
  floating **"+"** fans out (obf-1304), in this order from the button
  upward, as the "+" in an Area does (see Phone ▸ Navigation), and
  nothing else: no Note and no other capture, which is the Dashboard's
  Quick section (obf-1277); **Quiet today** is a button of its bar (see
  "A quiet day" and Phone ▸ Agenda). The phone has no row of buttons
  over the rows any more (obf-1304). On the desktop they stand over
  everything it lists (obf-1279), a row of buttons of the outlined kind,
  an icon before the words (see Design system, Buttons), wrapping onto
  a second line where the page is too narrow, with **Quiet today** last
  (see "A quiet day"); the row scrolls with the rows. Phone: `_plus` in
  `agenda_screen.dart`. Desktop: the row under the bar in `agenda_pane`
  in `app.rs`, the band's framed buttons (`band_button`).
- Order: on the desktop the row of buttons (obf-1279), then the quiet day's line while today is quiet (obf-1044), then
  the Missed Summary card, then the "x Unsorted" banner, then
  the "x Sent Items waiting" line while a stranger's Sent Item waits for
  "Show", then the "x shared Areas waiting" line while an offered Area
  waits for Accept or Decline, then today's all-day Occurrences, then the
  all-day appointments of the calendars picked, then the Shopping Lists'
  groups as the user chose for each list (today only, oldest capture
  first, none for a list without open Lines or Lines checked today), then the
  Checklists' groups (today only, oldest capture first), then today's timed
  Occurrences and timed appointments together by time (an Occurrence
  before an appointment at the same time), then the "Eat a frog" section
  while today's pick holds a Frog (never above what is due). Every later
  day orders its rows the same way.
- After a visible gap comes tomorrow, in dimmer colours, then the five
  days after it, each under its weekday and date, dimmed alike. Every
  day shows, an unfolded empty one with "Nothing planned"; only an empty today
  says how to capture instead ("Nothing due today. Capture a thought
  from the Dashboard.", obf-1277). The later days'
  Occurrences can be checked off today.
- **Every day of the Agenda folds** (obf-1305): its heading (Today,
  Tomorrow, a weekday and date) is a button, a chevron after it, whose
  tap or click folds the day's rows away, or unfolds them. A folded
  day shows its heading alone with the count of its entries after it,
  "Thursday, 18 Dec · 3" (each top-level row or group one, today's
  Shopping Lists and Checklists among them; "· 0" on an empty day).
  Today and tomorrow start unfolded, every day after tomorrow folded.
  What a tap or click chose holds for that date until the app is
  closed, kept in memory only; the next start folds by the rule again.
  The "Eat a frog" section is not part of today's fold. A screen
  reader hears a button named as the heading reads and whether it is
  expanded. A notification tap or click that marks a row unfolds its
  day first. The tip of the folds sits on the first day after
  tomorrow. Phone: `_DayHeading` and `_folds` in `agenda_screen.dart`.
  Desktop: `day_heading` and `agenda_folds` in `app.rs`.
- **Every group on the Agenda is a heading with its entries under it**
  (#208): a Shopping List, a Checklist, a Checklist Routine's Occurrence
  and a Session's Occurrence alike. The heading leads with its box, or
  with its kind's icon where it has none, then its time and words, its
  Area's colour and icon and, on an Occurrence, ⋮; the entries are
  indented so their boxes stand where the heading's words begin, a Line
  under another Line one step further, and every entry looks alike: its
  box and its words. A tap on a heading opens its list or Note (#270:
  an Occurrence's the editor of its Note, with its Due line once it
  is due), a tap on
  an entry's words what its heading opens (a pick its entry form; a
  list's Line the list as it is, without the new Line its heading
  starts, #276), a box checks its entry. One card holds a group. Which Lines a
  Checklist's group shows is decided in one place (`agendaLines`, on the
  desktop `agenda_lines`).
- **Every Occurrence row has ⋮**, which opens the same menu as a long
  press: **Snooze** (10 min, 30 min, 1 h) while it is due, started and
  not yet Missed, and **Not today** (Skip, and Tomorrow) while it is
  neither Done nor skipped and this Device may check it off (#269), each
  under its heading; then **Edit schedule**, which opens the Routine or
  Reminder editor (#270), as the Routine's badge in the Note editor
  does; and History for a Routine. The row shares no calendar file
  (obf-1014). Edit schedule and History ask a Masked row's Area to open
  first; Snooze and Not today answer it as its box does.
- **A Checklist without a Routine or Reminder is a group today** while
  it has open Lines or Lines checked today (#143, #208, #276): its name
  as the heading, without a box, and its open Lines under it, each with
  its box, which strikes it for the day, as an Occurrence: a Line
  checked today stays struck in its place until the day ends, and its
  box unchecks it; or, as the user chose under **Show on the Agenda** in
  the ⋮ of its card or in its badge in the editor (#219), the heading
  alone with the count, "Before the trip: 3 of 7 open", while a Line is
  open, or not at all: the three radio choices of a Shopping List,
  there only for such a Checklist. A tap on the heading or on a Line's
  words opens the list as it is, without a cursor and without the
  keyboard (obf-1374, which replaces #276's new Line). A Masked
  one is the heading alone, "Private Checklist: 3 of 7 open".
- **A Shopping List's group today** (#186, #208): its name as the
  heading, without a box, and its open Lines under it, each with its
  box, which strikes it for the day, as an Occurrence (#276): a Line
  checked today stays struck under the open ones until the day ends,
  also one checked Once, and its box brings it back; chosen to show
  "one row with the number of open Lines", or Masked, it is the heading
  alone, "Weekly: 4 open", while a Line is open. A tap on the heading
  or on a Line's words opens the list as it is, without a cursor and
  without the keyboard (obf-1374).
- The Missed Summary stays until the user taps "seen"; opening the app
  never clears it.
- **A quiet day shows everything and rings nothing** (obf-1044, ADR
  0053): **Quiet today**, with a bell, on the phone a button of the
  Agenda's bar (obf-1304), on the desktop the last of the Agenda's row
  of buttons (obf-1279), makes today quiet on all of the person's own
  Devices, without an announcement. While the day is quiet it stays and
  reads **End quiet day** (obf-1066, obf-1304), which ends it as End
  does. While it holds, the Agenda's first line reads "Quiet day until
  midnight" with **End**; End ends it at once and Quiet today is offered
  again; at midnight the line goes by itself.
  Today's rows stay as they are, each checked off on its own; nothing
  notifies, no ring, Re-nag, Heads-up, Escalation, Nudge or Changes
  Nudge, and what is left undone counts as skipped from midnight, never
  as Missed. After End what is still to come rings, not what passed.
- **Checked off today, there all day.** An Occurrence checked off today
  stays on the Agenda for the day as Done, box checked and title struck
  through; the box unchecks it. Checking off opens nothing. **A skipped
  Occurrence stays for the day struck as skipped** (#269), "Skipped"
  under its title, or "The day after instead" when Not today ▸ Tomorrow
  skipped it; its box still checks it off. The one-time Occurrence
  Tomorrow added shows the day after, at the same time, with "From the
  day before" under its title. **Unless the
  Device hides what is checked** (#217): with "Hide what's checked on
  the Agenda" in Settings ▸ Agenda, off by default, a Done Occurrence, a
  checked Line and a pick with its entry leave the Agenda and the widget
  at once instead of striking through, a skipped Occurrence with them,
  and a group with nothing left
  goes with them, a Session's heading once it is Done and "Eat a frog"
  once today's Frog is eaten.
- **Done can move its Note to the trash** (#211): with "Move a Note to
  the Trash when its one-time Reminder is done" in Settings ▸ Agenda,
  off by default and the person's, the same on all of their own Devices,
  Done on a one-time Reminder that is a Plain Note's only Routine or
  Reminder moves the Note with it to the trash wherever it is checked
  off: the Agenda and its Missed rows, the widget, the notification and
  the full-screen alarm, the Note editor and dialog, which close, and the
  card's box. Its row and card go at once. Lists, Tallies, Sessions and
  Notes with a Routine or a second Reminder stay, and so does a Note this
  Device may not change. Unchecking brings nothing back; the Note comes
  back from the trash, still Done.
- **A Session's group today lists its picks under its title** (#208),
  in the order picked, each an entry with its box, checked and struck
  through once it has an entry, each Tally's name with its targets
  ("Push-ups 20 times"), and "×3" after them for a Tally of three Sets
  (obf-1159). The pick's box and words open its entry form,
  prefilled as any new entry; saving records it for this Occurrence.
  Each pick without an entry offers "Another one" under it while the
  pool holds a Tally not picked. **The heading's box only shows Done**:
  it checks itself once every pick has an entry, removing an entry
  unchecks it, and a tap on it does nothing, on every day. Tomorrow and
  later days show only the title and how many it picks: the picks are
  made on the day.
- **The Agenda reads its rows beside the app** (#207): on the phone in
  an isolate, on the desktop on a thread, each on a connection of its
  own. While a read runs, the rows read last stay; nothing empties, no
  spinner shows. Before the first read is in, no day shows, so no
  "Nothing planned" that is not so. A read the log has changed since is
  dropped and read again. On the phone a box tapped shows its new state
  at once, and a second tap undoes the first, before the read is in.

### Cards

- A Note is drawn as a card with a soft embossed look, visibly above the
  background.
- **A card starts with its text** (#330, Q733): one top row holds, on
  the left, another person's picture and where the Note is filed (its
  Area's icon and "Household / Kitchen", or "Unsorted"), and on the
  right the card's buttons; no divider follows, and the text starts in
  the second row. On the desktop the buttons (the star of a Favourite,
  obf-1208, Hidden from AI, the view button, ⋮, the pencil) stand in a
  column of their own on the right,
  the check mark of a card selected along at its head, its place kept
  while the card is not selected, so selecting moves nothing; on the
  phone the compact view's ⋮ and the Important and Hidden from AI marks
  stand there, the box of a list that selects leads the row, and the
  detailed view's pencil and ⋮ stay in its action row. With nothing on
  the left the text starts in the top row, beside the buttons. "From
  Ann" (#164) and today's boxes (#215) follow the top row, over the
  text. **The place is left out in the list of the Area or Topic the
  Note is in**: All Notes, Unsorted, the trash, a search across Areas,
  Merge into… and the Agenda's just captured card name it, and an
  Area's search names the Topic of a hit in one of its Topics.
- **A Note is read on its card; the editor is the last step.** Every
  kind has a **compact view** and a **detailed view** (#189). The
  detailed view shows the whole Note: every Section oldest first, the original
  and then each Amend and Merge, each with its date and Capture
  Context, with all its photos, recordings, Transcripts and Photo Texts.
  A Transcript or Photo Text shows whole under its recording or photo,
  dimmed and labelled "Transcript" or "Photo Text", so it never reads as
  typed text.
- **A long Note reads in Reading pages** (obf-1240, ADR 0074), on the
  phone and the desktop alike: a Plain Note's own text longer than
  one page shows a page of about 25 lines on the phone's detailed card,
  and on the desktop where the Note dialog shows it as it reads (a
  formatted text not being edited, a text this Device may not change)
  and in a Note window's reading view; a plain text the dialog edits is
  a field and stays whole, and so does the desktop's card. Its
  Sections, parts and Linked from follow on every page. Under the page stand Back and Next, text buttons with a
  chevron, greyed on the first and the last page, "Page 2 of 5"
  between them, then Whole Note, wrapping onto a second row where a
  phone is narrow. A page turned shows from its top. Whole Note shows
  the whole text of every long Note instead, with Read in pages under
  it, a setting of the Device (ADR 0008). Editing always shows the
  whole text and opens at the page read, the keyboard down on the
  phone; the current place of a search's card and of the find bar
  turns to its page. A text of one page shows as before, with none of
  them.
- **A recording and its Transcript are removed each on its own**
  (obf-1207, Q53, Q54), on the phone and the desktop alike: under a
  recording with a Transcript stand Remove generated text, Remove
  recording and Transcribe again. Remove recording, asked once and
  naming the recording alone, leaves the Transcript as it was, where the
  recording was, with Replace Note text, Append to Note text and Remove
  generated text but no Transcribe again; the Note's text does not
  change. A photo keeps "Remove photo, keep text" (obf-1084).
- A photo in the detailed view fills the card's width in its own proportions,
  its height capped, and is decoded no larger than it shows, so an
  extreme picture (12 × 34,000 px) cannot break the card; a tap opens it
  full screen with zoom.
- **A part's meta is one weak line under its text** (#170): under the
  Note's text in the detailed view, and under each Section's there and
  in the Note editor, its time, place (the Named Place, else the coordinates),
  calendar events, Bluetooth devices and source app go on one line,
  joined by " · " ("12:40 · Home · Dentist"), wrapping only where it
  must, smaller than the text and in the weak text colour, so the text
  reads first. A Section captured the same day as the part before it
  shows only its time; another day the date too, by the app's date
  rule. A Section's "Edited … by …" is a second weak line under it. The
  Captured badge's dialog keeps each detail on a line of its own, with
  Remove; in the editor a Section's line opens the same dialog for it.
- **A Note reads as one Note** (#307, Q712): a Section has no box or
  border of its own and reads on as the Note's text does, parted from
  the part before it only by a **tear line**, a row of short grey dashes
  like the perforation of a roll of paper, its meta
  line the small time stamp under it. In the detailed view each Section
  follows the Note under its tear line. In the Note editor, the Note
  dialog and a Note's own window a Plain Note's Sections read on in the
  box of its text, under the text and above the badges; a Note of a
  kind keeps them below as its diary part (#188), each under its tear
  line on the page. Everything a Section does stays: its text edited
  in place, its line's dialog, who edited it and when, its photos,
  recordings, files, Transcripts and Photo Texts. **A Section's own
  buttons stand beside it** (obf-1236, Q21): in the Note editor, the
  Note dialog and a Note's own window each Section this Device may edit
  has, at the right of its meta line, its own Text format button, the
  format badge's icon and dialog for its text alone, a Code text's
  language included; the Note's badge changes only the Note's own text.
- **A Section's ⋮** (obf-1349): every Section in the phone's Note
  editor, the desktop's Note dialog and a Note's own window has a ⋮
  beside its format button, where this Device may change it and the
  Note is not in the trash; the reading view has none. Delete there
  asks nothing and offers Undo, as a Note's does; a merged Note's ⋮
  also has Undo Merge. An Amend's Section deleted shows in the trash
  under its Note's name with Restore; a merged Note deleted shows there
  as a Note.
- **Split to own Note** (obf-1236): while part of the text of a Plain
  Note or of one of its Sections this Device may edit is marked, not
  all of it, the phone's selection toolbar and the desktop's right-click
  menu of the text offer Split to own Note. It makes the marked text a
  Plain Note in the Note's Area or Topic, and "Moved to its own Note"
  offers Open and Undo, one step that puts the text back and the new
  Note in the trash.
- **Merge into… offers only what may merge** (obf-1236): its picker
  lists only the Notes the Note, or every ticked Note, may merge into by
  Kind (a Plain Note into a Plain Note, a list into a list of its kind,
  a Login into a Login of the same username and address); a Note whose
  Kind never merges, a Tally or a Session, has no Merge into…, and a
  selection holding one greys it.
- **A Note shows the Notes that link to it** (obf-1035, Q22): at its
  end, after its Sections, "Linked from" in the weak text colour, then
  one row per Note whose text or Sections hold an App link to it, the
  link icon before its first line with words as it reads (its capture
  time where it has none), newest first; a tap or click opens that Note
  as its link does. In the detailed view, the Note editor, the Note
  dialog and a Note's own window, its reading view too; never on the
  compact view, nor on a card in the trash, and only while a Note links
  there. Only Notes this reader may see: none from the trash, merged
  ones, a Shared Area they are no member of, or a closed locked Area.
  On a desktop card a row takes its own click, not the card's.
- **A Note shows its parts below it as one document** (obf-1238, ADR
  0073): in the Note editor, the Note dialog and a Note's own window,
  after its own Sections and files, each Note that is Part of it, in the
  order kept with it, under a tear line as a Section and in no box of
  its own, with its own Kind and its own buttons (its text as it reads,
  a Checklist's or Shopping List's Lines to tick, a Tally's entries and
  charts; boxes in its text tick as on its card); its first line or
  name is its title and opens it in its own editor, never edited in
  place. Where this Device may change the Note and it has two parts or
  more, each part has a drag handle that moves it, the order written at
  once, and Move up, Move down, Move to the start and Move to the end
  for the keyboard and screen readers (the phone's reorder actions, the
  desktop's ⋮ "Move …" on each part, greyed where it cannot go); the remove
  button, "Take out of this document", takes it out of the document
  where this Device may change the part, which stays a Note, and
  "Relation removed" offers Undo. Only one level: a part's parts are not
  shown under it. The desktop's reading view shows the parts too,
  tickable, without handle, ⋮ or remove. The note of a "Part of"
  Relation is not shown on the Note the part belongs to.
- **A Note shows its Relations** (obf-1237, ADR 0072): after its
  Sections and parts and before Linked from, "Related" in the weak text
  colour (obf-1238), then one row per Relation that is none of its
  parts, its wording from this Note's side ("Part of", "Written about
  in", a kind another app wrote by its name) and the other Note's first line with words, the Relation's note
  under it, and under a "Met" one with a Tally that Tally's first Check
  field's "Last: …" and "This week … · this month … · this year …" in
  the weak colour (obf-1244); a tap or click opens that Note. Each row
  ends in its buttons (obf-1352): **Add entry** where the other Note is
  a Tally this Device may add an entry to; the pencil, "Open the other
  Note", which opens it in its own editor on top of this one, closing it
  coming back (the phone's editor on top; the desktop's Note dialog
  shows it and closing it shows this Note again; a Note's own window
  opens it in a window of its own); and where this Device may change the
  Note holding it, **Change Relation** (the tune icon), the dialog of
  Relate to… with the Relation's kind chosen, the kinds worded from this
  Note's side and those its holder holds to that Note already left out,
  its note in the field and Save, then the remove button. The desktop's
  reading view shows the rows without buttons. In the Note editor,
  the Note dialog and a Note's own window, only while it has one. Only
  Notes this reader may see, as for Linked from. **Relate to…** under
  Add picks the other Note as Merge into… does, then the kind, worded
  from this Note's side, and an optional note.
- **The compact view is a glance, by the Note's kind** (#189): a Plain
  Note its first line and the two lines after it, a Checklist its name
  and how many Lines are open ("3 of 7 open"), a Shopping List its name
  and how many are open ("4 open"), a Tally its name and each field's
  but one counting sets total of the current bar, today's for a Tally
  of days (#264), against its target ("Steps 7000 / 10000 steps"), "×3"
  after the target for a Tally of three Sets (obf-1159), in a
  Shared Area of the user's own entries, as its detailed view counts at
  first (#190), a Session
  its name, the next run of any of its Routines and "done 4 / skipped 1
  this week" over all of them (#191); a Note without words its photos and recordings.
  It shows no Capture Context and **none of the buttons at the bottom of
  the card** (File into, Routine, Merge, the pencil); **its ⋮ sits top
  right** and offers in its groups what the action row would (#281,
  obf-1014): File into… under This Note, Remind me… (#344) and in
  Advanced Frog and Session… (#197) under Add, and Merge into… under
  Tidy: the spawns only for who may set them up (ADR 0013) and Session…
  only on a plain Note. **An Unsorted Note's card names its Merge
  "Merge into…" too** (#308, obf-1014), in the action row, the ⋮ and on
  the desktop the right-click, as the Note editor, the Note dialog and a
  selection do: the same Merge, its page titled Merge into… and picking
  the Note as Add to Note… does, the Notes added to last first (see
  Dialogs and pages). In the detailed view a Shopping List shows its open Lines,
  tickable, the struck ones folded under them ("2 struck through") until
  a tap shows them, kept open per Note on this Device. **A Tally's
  detailed view is the Tally** (#190): under its name and description
  "Add entry", in a Shared Area "Show entries" (Mine at first,
  Everyone's, or one person's), a chart per field shown but those
  counting sets, a bar per the Tally's bar length with no choice of it
  here (#264): slim bars of a fixed width with gaps, the newest on the
  right, as many as fit, the target as a thin line, never scrolled
  sideways; a Check field instead, under "Last: …" and its counts, its
  last three weeks as a grid for every bar length (obf-1375): a row per
  week from the first day of the week, the current one at the bottom,
  the weekday letters over the columns, one X on a day ticked however
  often, today outlined, the days to come empty, and a tap on a day
  ticks nothing; it shows so on the compact view and a Person's card
  too; then its entries (ticks as "✓ Wiped", fewer sets than the
  Tally's number as "2/3 sets" (obf-1159), several sets a line each,
  "1. Weight 60 kg · Reps 10"), newest first, the latest five and
  the older
  folded under how many ("12 older entries") until a tap shows them,
  kept open per Note on this Device; a tap on an entry edits it, a long
  press offers Edit and Delete, and the folded "Removed entries" restore.
  On the desktop the card shows the same, its buttons taking their own
  clicks. On the desktop a Check field shows, in place of its chart and
  whatever the bar length, a grid of the last three weeks under "Last: …"
  and its counts (obf-1375): the weekdays' short names over seven columns
  from the first day of the week, a row per week, this week the last, one
  X on a day ticked however often, today outlined, the days still to come
  empty; it takes no click, and a screen reader reads each day as
  "Tue, Oct 20: ticked" or "not ticked", a day to come by its date; the
  compact view shows the same grid under the field's counts line. **A Session's detailed view is the Session** (#191): under its
  name and description its pool, then today's picks of each of its
  Routines under the Routine's time, each pick opening its entry form
  and offering "Another one" as on the Agenda, then "done N / skipped
  M" for each of the last four weeks, this week first, then its latest
  five past runs (#264), each its date and time and each pick "done" or
  "not done", with how many older ones its page lists; a Session
  without a Routine shows its pool alone.
- **A card ticks today's Occurrences of its Note** (#215): in either
  view, under where it is filed and over its text, a box with the time
  for each of its Routines and Reminders with an Occurrence today, its
  first one neither Done nor skipped, else its last one, Done or
  skipped ("08:00 · Skipped") and struck through. The box
  checks off and unchecks as the Agenda row's does and opens nothing; a
  Session's only shows Done, one Done from every Line checked stays
  checked, and where this Device may not check it off it only shows. A
  long press on the card still opens the editor.
- **The Note editor checks off what is due** (#215): at the top, over
  the name, for each Routine and Reminder of the Note an Occurrence due
  now, "Due 15:00" (with its day when it began on an earlier one), else
  its latest Missed one, "Missed" with its day and time, whether the
  Missed Summary was seen or not, each with **Done**, beside it
  **Snooze** while it is not Missed and **Not today** (#269), each
  opening its choices where the finger is, Tomorrow only for an
  Occurrence of today or later, and for a one-time
  Reminder that is the Note's only Routine or Reminder also **"Done and
  move to trash"**, where this Device may move the Note: it checks it
  off, moves the Note with the Reminder to the trash and closes the
  editor. On the desktop the same lines open the Note dialog, Done on the
  accent and "Done and move to trash" on the error colour.
- **A card's ⋮ holds Edit and the Note editor's four groups** (#281,
  obf-1014): Edit, then **This Note ▸**, **Add ▸**, **Share ▸** and
  **Tidy ▸**, each holding what the card offers of the editor's group
  of that name, as the editor names it; a group with nothing this
  Device may do is left out. On the phone the Importance is not in it
  (the editor's badge and the selection change it, #182, #273); see
  Phone ▸ Cards for what each group holds there.
- **The detailed card's action row has a pencil** (#281), right before
  its ⋮: one tap opens the Note editor, as the long press and ⋮ ▸ Edit
  do. Where the card is too narrow for the whole row, as with Fat
  fingers on a small phone, the pencil and ⋮ go onto a line of their own
  under the other buttons, at the right, so no button is cut.
- **Copy text** in a card's ⋮ (under Share ▸) puts the text
  of the Note and of each Section on the clipboard as they show, oldest first, a blank line
  between them, and says nothing (#183); a Checklist's or Shopping List's Lines come after its
  text as a Markdown task list, `- [ ] Milk`, `- [x] Eggs`, a group indented (#323).
- **A Section's text is edited in place in the Note editor** (#183), in
  the same field and with the same format bar as the Note's text, by the
  same people (the Section's author, in a Shared Area also the
  Managers); others read it. Under its meta line it says, small and
  grey, when it was last edited and by whom, once it was.
- **A Note's History** (#193) is History on the Note editor's bar on
  the phone (the clock with an arrow, after Undo, Redo and Find) and
  History in the ⋮ of the Note dialog on the desktop (obf-1065). It lists
  every change of the Note, **the newest first** (unlike a box's
  History, which goes oldest first): its text before and after, its
  Amends added and changed, its Lines added, renamed, checked,
  unchecked, deleted and restored, its Importance, Area and Topic, kind
  and text format before and after, the trash, and photos and
  recordings added and removed; each with who made it, by their
  Profile's name (none for a person not known or blocked), and when.
  An Area or Topic of a locked Area that is not open is named "A
  locked Area", never by its name. **Use this version** under an old
  text of the Note or an Amend, where this Device may edit it and it is
  not the text showing now, writes it as a new edit; nothing is
  deleted, and the History keeps every version.
- **A Note is its kind** (#188): a Plain Note, a Checklist, a Shopping
  List, a Tally or a Session (#191). A Plain Note shows as its text. Every other kind's
  page, in the Note editor and in the detailed view, starts with its
  **name**, the text's first line, as a heading (a list without one,
  made of typed text whose first line was no heading, shows its kind
  there, "Checklist" or "Shopping List", #309), its **description**,
  the rest of the text, small right under it and folded to one line
  until a tap unfolds it (on a card kept open per Note on this Device,
  #189), then **the kind's content** (the Lines; of a Tally its setup in
  the editor, its chart and entries in the detailed view, #190; of a
  Session its pool and count in the editor, its picks and history in the
  detailed view, #191), then
  the badges, the photos and recordings, and the Amends
  below as the dated diary part, each under a tear line in no box
  (#307). In the editor the name is a one-line
  field and the description its own field; nothing is rewritten for the
  display, and leaving both unchanged writes nothing.
- **The Note editor shows each setting of the Note as a badge** (#160),
  in one wrapping row under This Note on the editor's bar (obf-1239,
  obf-1300), like a shield: left an icon for *which
  setting* the badge is, the same for every value (one for the kind,
  one for the Importance, …), right its value (#192), as an **icon**
  where the setting has a fixed set of values (the text
  format, the Importance, Show on the Agenda, Show ticks, a Tally
  field's rule, a Session's rule; an on-or-off setting as `toggle_on` /
  `toggle_off`),
  as **short text** otherwise ("Every day · 08:00", "Household",
  "50 pages", "Reps"). **Never an icon plus the same word.** The
  desktop draws the same Material icons as the phone. **The kind comes
  first and in words** (#310), Plain Note included (#188): "Plain
  Note ▾", "Checklist ▾", the ▾ (`arrow_drop_down`) only while a tap
  opens its choice, and a screen reader reads the words alone. Then the
  Importance; Area and Topic in one; Captured (time, place,
  calendar event, Bluetooth device, app); each Routine and Reminder with
  its schedule; its Frog (#259) while one is open or was eaten today or
  yesterday, the frog with "Open", "Eaten today" or "Eaten yesterday",
  in Simple too, its tap offering at the finger Eat now while it is open
  and this Device may check it off and Move to trash for who may
  manage it, which asks nothing and is undone as the Frog view's Move
  to trash is (#268, obf-1014); for a Member an
  eaten one only shows; the text format of
  a Plain Note (#213), `text_format` with `short_text`, `format_bold` or
  `code`; Show on the Agenda for a Checklist without a Routine and for a
  Shopping List (#186); Show ticks while it has a box; "From Ann" while
  a Pack brought the Note unclaimed (#164), `redeem_outlined` with the
  name, its tap offering "Remove “From Ann”" at the finger, which asks
  nothing and is undone (#268). A Tally's setup
  is the Tally's own badges, "One bar per" (#264) and "Sets", its number
  of Sets with − and +, 1 at first, each step written at once
  (obf-1159), each opening its small editor, then its fields (#190),
  each its name with its rule, unit and target as badges, as on the
  Tally page, the target with "×3" for three Sets, a
  Check field its kind and target, a field that counted sets as a
  multiplier did "Counts the sets of older entries" without its rule and
  target, and "Hidden" while it is hidden, a tap
  on the name or a badge opening the field's page, then "Add field"; the
  editor shows no chart and no entries. A Session's setup (#191) is its
  pool, a list of checkboxes ending in "New Tally" as on its "+" page,
  and how many it picks with − and +, then its rule and its weekdays'
  counts as badges; each of its Routines is a Routine badge, and the
  Routine editor of one holds only its schedule; its past runs (#264)
  follow the badges. A setting that does not apply has no badge. A tap
  opens its small editor, a dialog with the same setting icon and the
  setting's name, its values in words, which changes it at once: Importance as choice chips (only
  here, not in the card's ⋮, #182), a Shopping List's Show on the
  Agenda as radio buttons (here and in the card's ⋮),
  the kind as choice chips of the kinds it may become: from a Plain
  Note a Checklist, a Shopping List, a Tally or a Session, from a list
  the other list, keeping its Lines, or a Plain Note, from a Session a
  Plain Note; a Tally's and a Code text's only show it; the text format
  as choice chips of Plain text, Formatted text and Code, a formatted
  text never Plain text again;
  Captured only shows its details. Area and Topic opens File into…, a
  Routine or Reminder its editor. A badge that is only on or off (Show
  ticks, Hidden from AI, Favourite, the Frog while the Note has none)
  opens nothing: a tap switches it at once (obf-1347). Where
  this Device may not change a setting, its badge only shows it. A
  screen reader reads each as "setting: value" in words, an icon's value
  too. The row ends with "+",
  whose menu at the finger offers Remind me…, Frog and Session…,
  there only for who may set them up; no Frog while the Note has an open
  one (#259); on a Session it offers no
  Session, and a Routine or Reminder added there runs the Session. The text, the Lines, the photos and
  recordings and the Sections stay the page's content; the editor has no
  "Make it a Checklist" or "Make it a Shopping List" button of its own,
  the kind badge does it. On the desktop the badges sit in the same place
  in the Note dialog, their small editors
  are dialogs over it, and the menu of "+" opens under it.
- Another person's Note shows their Profile picture, or its
  placeholder, on its card; one's own Notes show none. Tapping another
  person's picture, anywhere it shows, opens their Profile.
- **A Note a Pack brought unclaimed says who it came from** (#164):
  "From Ann" on a weak line with `redeem_outlined` under the card's top row (#330),
  in either view, until "Remove “From Ann”" in the card's ⋮ ▸ This Note or its badge
  in the Note editor takes it away.
- **"Export as Pack…"** (#164) is in the menu of every Area and Topic,
  for anyone who may read them, in a Note card's ⋮ after Copy text
  (under Share ▸, #281, obf-1014) and
  in the Note editor's Share group after Share to an app
  (`redeem_outlined`, obf-1073). It
  opens the Pack's tree: Areas and Topics as headings, each Note with
  its kind's icon and its first line, under it its files with their
  sizes, their texts, its Routines, Reminders and Frog, under a Session
  the Tallies it brings from elsewhere, each a box at the start; an item
  under a Note not ticked cannot be ticked. "Tick all" and "Untick all"
  sit on the bar, the size over the tree. A Pack opened shows the same
  tree, all ticked, under who it is from; its ticks ("Add my Profile",
  "Claim as mine") go below their text.
- **"Export as AXT file…"** (obf-1145, ADR 0056) stands right after each
  "Export as Pack…" and in the bar of a selection of Notes: the Notes of
  the Note, the selection, the Topic or the Area go at once as an AXT
  file named after it (`<title>.axt`), nothing asked, to the share
  sheet; with no Note in it nothing is written and the top says so.
- **An AXT file opened shows its records as an opened Pack does**
  (obf-1146, ADR 0056): told by what it holds, not by its name, it opens
  a page titled "AXT file" with who it is from ("From your own Device",
  else "From" and the app name its file gives) and the key's short
  fingerprint under it, then every record to take, each ticked, by its
  first line with its type and its Reminder or Routine under it, "Tick
  all" and "Untick all" on the bar; the records not taken follow greyed
  under "Not taken", each named by its type. "Take them into" with its
  place, Unsorted at first, opens at the finger Unsorted, then the Areas
  and Topics this Device may file into, as File into… lists them, and
  while a ticked record brings a Reminder or Routine only where it may
  make them. "Take it" makes the ticked records Notes there (a numeric
  Measurement linked to a Note an entry of a Tally below it, obf-1290),
  says how many at the top and closes the page; greyed while nothing is
  ticked.
  A file that does not read, and a place refused, are announced at the
  top with why.
- **A later AXT file of the same sender changes what was taken**
  (obf-1147, ADR 0056): on the same page each update says "Updates
  “Dentist”" and each deletion "Moves “Dentist” to the trash" under its
  line, by the Note it changes, ticked as the new records are; one whose
  Note the user changed since is greyed and cannot be ticked, its line
  ending "· Kept your change". A record refused under the id of a Note
  taken ("May not change “Dentist”") and one no newer than it
  ("“Dentist” has this already") are named under "Not taken". The place
  shows only while the file holds a new record. "Take it" says "1
  record taken" when changes were among them, and "Nothing changed:
  these records were taken before." when it wrote nothing, as for the
  same file taken twice; a Note this Device may not change is refused at
  the top with why, nothing written, and the page stays.
- **"Open a Backup…"** (#285) is on the Backups page, in a card of its
  own ("Take Notes back"), set up or not, and on the desktop also in the
  File menu, its page then alone, without the way back to Backups. It
  picks the file (on Android and the desktop the file picker starts in
  the Backups folder), asks for the
  passphrase or the recovery key as restoring does and refuses what
  restoring refuses, announced at the top. Then the same page shows the
  Pack's tree under the Backup's date: no Note ticked, everything under
  each; a Note from the Backup's Trash says "In the Trash" under its
  name, not by colour alone. The Notes of a locked Area closed now are
  not in the tree; a line over it says so, never naming the Area, and
  "Unlock and show them" asks for the PIN or biometrics and reads the
  Backup again with their Notes, the ticks back at the start; the
  Areas stay closed everywhere but on this page.
  "Untick all" goes back to that start, "Add" is announced as a Pack's
  and closes the page; a failed Add leaves the page open and the log as
  it was.
- An Area's colour and icon mark its cards, Agenda rows and alarms.
- **Important** cards get an accent marker and a stronger emboss;
  **unimportant** ones are dimmed; normal is plain.

### Dialogs and pages

- **Two versions side by side** (obf-1421): "Side by side", a split
  square, stands wherever two versions of one thing can be compared: a
  change of Ask under Inspect, the desktop's review page, an older text
  in a Note's History beside the one showing now, and a Conflict of a
  text. The older stands left, the newer right, each side headed by what
  it is; both are whole, wrapped in their halves, the same line on one
  height, what changed on red and green with "−" and "+" and its words
  marked. Of more than two versions in Conflict the first stands beside
  each of the others. A password and a one-time code stay covered. On the
  phone it is a page of its own that lies sideways, and Back gives the
  phone its way again; on a tablet it lies as the tablet does. On the
  desktop it switches in place, "One below the other" switches back.
  Phone: `side_by_side.dart`; desktop: `side_by_side.rs`; the lines are
  paired by `text_diff` in both.
- A dialog has one question and at most two actions plus Cancel. More
  than that is a page. A list to choose from (Areas, Topics, People) is
  a menu at the finger or a page, never a sheet.
- **A question another Device waits on is a modal popup** (obf-1171),
  never a card built into a page: "Let {name} join?" (on the desktop
  "… wants to sync with this computer. Trust it?") and the Profile to
  confirm when inviting to a Shared Area, and any later question of
  that kind, in both apps. It comes in front of everything, whichever
  page or dialog is open, and stays there until answered; leaving it
  (Back, a tap or click beside it, Esc) refuses. On the desktop, while
  the window is behind others or minimised, a new question asks for
  attention (the taskbar entry flashes, the Dock icon bounces) and
  never takes the focus. The joining Device says "Confirm on {Device}…",
  by the name it knows from pairing before, else "Confirm on the other
  Device…", and waits for as long as the question is open; it gives up
  only when the other Device refuses or stops hosting.
- **File into…** (#272), from a card, the browser or capture alike, is
  a filter field over the Areas and Topics (focused on the desktop, not
  on the phone), then "Filed into recently" with the last three places
  this Device filed into (ADR 0008), the latest first, while nothing is
  typed, then the Areas alphabetically, each with its Topics. An Area
  whose name matches shows with all its Topics, else with those that
  match. **"New Topic…" ends each Area** for who may set up a Topic
  there, only in Advanced, never in a closed locked Area; **"New Area…"
  ends the list**, also when it is empty or nothing matches. Each asks
  the name (New Area… with the filter's text filled in), makes the
  place and files into it at once, from capture too, where the place
  stays when the Note is not saved; Cancel makes nothing and stays. A
  place File into… does not list (deleted, a Topic of a closed locked
  Area, a Shared Area the Device left) is not offered among the recent
  ones either. On the phone the Areas are a tree (obf-1262): folded,
  but for the Area the Note sits in, open with its place marked; a tap
  on an Area's name files into it, the arrow beside it shows or hides
  its Topics with "New Topic…" at their end, and while the filter has
  text every Area it shows is open.
- **Add to Note…** (#308), from capture or an answer of Ask (#316), and
  the page of an Unsorted Note's Merge into… (obf-1014), is
  a filter over the Notes, the core's search (focused on the desktop,
  not on the phone), then "Added to recently" with the last three Notes
  this Device added to, the latest first, while nothing is typed, then
  every Note found, newest first. It offers only Notes this Device may
  add to (ADR 0013), none in the trash, none of a closed locked Area,
  not the Note being added, and to a capture Hidden from AI none of a
  Shared Area (#267). A Note it does not offer is not among the recent
  ones either.
- **The Shopping List pick** of Add to a Shopping List lists the lists
  this Device may add to, oldest capture first, but the one a capture on
  this Device went into last at the top (#276, ADR 0008).
- **A Tally's new entry** starts with each number field's target, and a
  field without one with the value of the user's latest entry that
  holds one (#276), selected as the field takes the cursor, so typing
  replaces it. Left as it opened, it writes nothing.
- **A short single choice is choice chips, a long one radio buttons**
  (#226). A choice of one value whose options are fixed words of one to
  about four, at most about seven of them, with no detail line under
  any, is a wrapping row of choice chips, exactly one selected, as the
  Routine editor's weekday chips look: the Routine editor's Simple or
  Advanced, repeat kind and Ends, the reappear time, Day, Week, Month or
  Year, the Importance, kind and text format badges, Re-nag minutes, the
  theme. A choice whose options are long, carry a detail line or are
  names the user made (people, a Tally's fields, Shopping Lists) is a
  column of radio buttons, one option per line: Show on the Agenda, the
  unit system, a Session's rule, the person's Simple or Advanced (#197),
  the speech model, a role, whom a Note is sent to. Never segmented
  buttons. The choices inside a menu stay the menu's own marked entries.
  The chips are one radio group to a screen reader, each chip a
  selectable button, the chosen one announced as selected. Several
  options that can be picked together are checkboxes or filter chips. A
  setting that is only on or off is a switch, not a choice. Tabs that
  switch pages are not a choice of value. Suggestions under a text field
  are chips that fill in what is typed, such as the known units under a
  Tally field's unit (#159): the value is the text, so they are not a
  choice.
- **The Routine editor's schedule starts with its sentence** (#227, ADR
  0044): a line, "When", that always shows the schedule as a sentence
  in the app's language ("Weekdays Mon, Thu at 08:00, until 12/31").
  Typing in it fills the chips and times as it is typed, with the next
  word, the weekday names and times as suggestion chips under it; the
  words it does not understand are marked in the error colour, said
  under it, and change nothing. Left, or when a chip changes, it shows
  the schedule again. It also reads a one-time Reminder in words that
  count from now (#271): "today", "tonight", "tomorrow", "in N
  minutes/hours/days/weeks" and their German words, "tomorrow" without a
  time at the end of the Device's Quiet Hours (09:00 while off),
  "tonight" at 19:00, against the store's clock. On an Advanced schedule
  it is read-only, the schedule's summary with "Switch to Simple to
  type". The sentence is never stored.
- **The Routine editor lists the Heads-ups** (obf-1046): under the
  schedule, "Heads-ups" lists each one set ("20 min before", "1 day
  before"), earliest warning first, each with its remove ✕, and "Add
  heads-up" offers 5, 10, 15 and 30 min, 1 h, 2 h, 1 day, 2 days and
  1 week before, and "Custom…" at its end (obf-1087): a number and a
  unit, minutes, hours, days or weeks, up to 30 days, listed as the
  others are ("45 min before"), with its ✕; it stays when every other
  is set, and one set already is not set twice. An all-day schedule
  offers and keeps whole days only (1, 2 and 3 days, 1 week, and in
  Custom… days and weeks only). The lists come from the core
  (`heads_up_keys`). They are the person's own, on their own
  Devices: in a Shared Area a Member who may not change the Routine
  still sets their own, and nobody else sees them: the editor opens for
  them with everything else shown, not edited, and its Save keeps only
  the Heads-ups. Saved with the editor's Save.
- **The Routine editor has a Ring section** (obf-1256, ADR 0086): after
  the Heads-ups, "Ring" holds the sound the Routine rings with, in
  Simple and Advanced: "This Device's sound" first, then the sounds that
  ship with the app from gentle to urgent (Chime, Bell, Marimba, Pulse,
  Rising beeps, Urgent) as a choice, and "Listen" plays the one chosen
  where the platform can. In Advanced (obf-1257) its Re-nag and
  Escalation follow under Listen, each with its heading, summary and
  choices as their sections had them; there are no Re-nag or Escalation
  sections of their own any more. Folded on the phone, open on the
  desktop, Re-nag and Escalation indented under the sound there. A Ring
  saved by a newer version says so in place of the sound's choice, shows
  Re-nag and Escalation without their choices and cannot be changed; a
  Member who may not change the Routine sees it, not edited. Saved with
  the editor's Save. A sound of one's own (obf-1258) is one more choice
  after the shipped ones, shown by its file's name or "Recording" and its
  length ("Pills.m4a · 0:04"); under the choice a row "Own sound" with
  "Pick a file…" and "Record", "Stop" and the running time up to 0:30
  while recording. A file of 30 seconds or longer, or one without a
  sound, is refused with the reason under the row. In a Shared Area a
  chosen sound of one's own says that everyone there hears it and that it
  syncs to their Devices. The iPhone offers neither button and says that
  it rings with its own notification sound; a Member who may not change
  the Routine gets neither either.
- **The Routine editor pauses a Routine** (obf-1378, ADR 0091): a
  saved repeating Routine, never a Reminder, has a panel before the
  Heads-ups with "Pause…", which opens a dialog, "Pause this Routine":
  a switch "Come back by itself on a day?", the hint, and a calendar from
  tomorrow on; no day is picked unless it is paused until one already,
  picking a day turns the switch on, picking it again or turning the
  switch off picks none. OK pauses it at once, not with Save: until the
  day picked, the first day it runs again, or without one until
  Unpause. While paused the panel shows its line, "Back on 11 Jan"
  ("Wieder ab 11. Jan.", the year only for a day a year or more ahead)
  or "Paused", then Unpause, which ends the pause at
  once, and Pause… to change the day. It is the person's own: a Member
  who may not change the Routine pauses it too. All Routines and
  Reminders shows the line under the paused Routine's schedule, and the
  Note's card under its Occurrence boxes, beside a pause icon.
  On the desktop (obf-1378) the dialog lies over the editor, which stays
  open under it; its switch is a checkbox, its calendar the month
  calendar's grid with the days up to today dimmed and without a click;
  Esc, a click beside it, Alt+Left or the mouse's back button leave it as
  Cancel does.
- **A new Reminder offers its chips** (#271): on the phone and the
  desktop, a new Reminder, or a new Routine set to Once in Simple, shows
  a wrapping row of chips under the When line: In 1 h, Tonight (until
  19:00), Tomorrow and In a week, each with its time, Tomorrow and In a
  week at the end of the Quiet Hours. One tap or click sets the
  schedule, read again at that moment, then Save; nothing is saved by
  it. They are shortcuts that set a value, not a choice: none is shown
  as selected, and on the desktop they are plain buttons. A saved
  Reminder and a Session show none.
- **Send feedback shows what it sends** (#214): Settings ▸ "Send
  feedback" is a page with a field for the words, ticks for what goes
  along (version, system and device, install method ticked at first,
  and the last notification taps while there are any (obf-1039); the
  phone's last crash report and Notes as a Pack not) and the
  preview, the exact text sent, always above its buttons, which wait
  for words: Mail, a mail link to the developer while the text fits one,
  and on the phone Share…, the text and the Pack to the app picked, on
  the desktop "Save as file…" and, while Notes go along, "Save the
  Pack…" to attach it. Notes are picked in the Pack's tree of every
  open Area, nothing ticked at first. Nothing leaves without the
  preview and a tap.
- Two sentences at most in a dialog body. Concrete nouns, no metaphors.
- **Deleting for good confirms once; what can be restored is undone
  instead** (#268, Q646 (c)). Emptying the Trash, deleting from the
  Trash, deleting an Area, a Topic or a Named Place ask once, in a
  dialog whose confirm button carries the verb and the error colour.
  Deleting what comes back asks nothing: a Note moved to the Trash, a
  Routine or Reminder, a Frog, a Tally entry, a Checklist or Shopping
  List Line, the "From …" label, and a Transcript or Photo Text, which
  can be made again; the Transcript of a removed recording cannot and
  asks once (obf-1207). It goes at once and is undone at the moment of the
  mistake: on the phone by the announcement at the top, on the desktop
  by Ctrl+Z and Edit ▸ Undo. Done that moves a Note to the Trash
  ("Done and move to trash", #211) is a check-off, not a delete: it
  offers no undo on the phone, and the Note comes back from the Trash. The undo uses the restore that exists and writes
  nothing more than it does; where it has nothing left to bring back,
  it does nothing.
- Deleting a Note takes its Routines and Reminders into the trash with
  it, on every path and in both apps (#262), and its undo, as restoring
  the Note, brings them back. There is no "Delete only the Note". All
  Routines and Reminders marks one whose Note is in the trash or
  deleted.

### Text editor

- **The format bar goes with the field**: ☐, bold, italic,
  strike-through, two headings, bullets, numbers, quote, link, "Link
  to…" (#261: a picker of the app's pages, Areas, Topics and Notes with
  a search, never an id typed), code,
  code block (on the lines touched, or taking a block's fences off), in
  and out, each on the selection or the word at the cursor, and table,
  which puts a new table at the cursor and edits its first cell, or goes
  into the one at the cursor. On the phone
  it sits directly above the bottom row while the keyboard is open, and
  the buttons without room go into ⋮ at its end, opening at the finger.
  There the two headings, bullets, numbers and quote are one Line kind
  button after code (obf-1189): it shows the kind of the line the cursor
  is on with a dropdown's arrow, a screen reader hearing "Line kind,
  Bulleted list" or Mixed for lines of several kinds, and opens at the
  finger, never a sheet, Normal text, Large heading, Small heading,
  Bulleted list, Numbered list and Quote, the kind shown ticked; the one
  picked goes on every line the selection touches, a kind they all have
  already stays, and Normal text takes the kind off. Line kind is dimmed
  on a code block's, a table's or an image's line and is not offered in a
  table's cell. The phone bar's underline follows strike-through, and
  Text colour (the six colours and No colour), Highlight (yellow, green,
  blue, pink, orange, purple and No highlight, obf-1182) and Font size (Small, Normal, Large, Very
  large) follow "Link to…" (obf-1181): each opens its choices in a menu
  at the finger, or where ⋮ was, never a sheet, the colour, highlight or
  size the cursor's words show ticked and its button highlighted.
  Ring and Arrow (obf-1184) end the phone's bar, after Image, and are
  not offered in a table's cell: Ring rings the selection or the word at
  the cursor and, highlighted in a ring's words, takes that ring off;
  Arrow starts at the selection or the word at the cursor, the bar then
  shows "Tap the words the arrow points to" with Cancel in its place,
  and the next tap or selection is the end (words it cannot end at keep
  it waiting, typing stops it). In words an arrow starts or ends at,
  Arrow opens a menu at the finger: "New arrow from here" and "Remove
  the arrow to/from …" for each arrow there. Doodles are drawn over
  their words in the field, on cards and in the text being read, never
  on a compact line, and follow the words wherever the lines wrap.
  On the desktop it sits above the field, which shows a formatted text's
  Markdown while it is edited and the text as it reads otherwise, and
  stays in view on a long text (see Desktop ▸ Text editor and Lines).
  There Line kind replaces the two headings, bullets, numbers and quote
  after underline (obf-1189): a button with the short name of the kind
  of the lines the selection touches, "Normal", "H1", "H2", "• List",
  "1. List", "Quote" or "Mixed", and a dropdown's arrow, as wide as its
  widest name, its menu under it holding the phone's names, the
  headings each in its size, the kind shown marked; a screen reader
  hears "Line kind, Bulleted list". It is greyed on a code block's, a
  table's or an image's lines and in a table's cell.
  There its underline follows strike-through and its Text colour and
  Font size follow "Link to…", each opening a menu under its button
  (obf-1181): the colours with a round swatch in the theme's shade and
  No colour, the sizes each in its size, the one the cursor's words
  show marked; the button is highlighted while they show one, Text
  colour with a line in that colour under its "A", and a screen reader
  hears the button's name and what is shown, "Text colour, Red". A
  menu closed with nothing picked gives the field its keyboard back,
  unless a click beside it closed it. Ctrl+U underlines, Ctrl+K is Link
  (obf-1188). Highlight
  follows Text colour (obf-1182), its menu the six highlights with a
  round swatch in the theme's shade and No highlight, its button with a
  line in the highlight's shade under its pen, "Highlight, Yellow"; a
  place a find or a search found on a highlight is underlined beside its
  tint, which is near the yellow and the orange. Its ☐
  puts ☐ in at the cursor, also in the middle of a word.
- **Enter in a list item starts the next item** (obf-1186), on both
  apps, in Simple and Advanced: in a formatted text the next line gets
  the item's indent and mark, a numbered item the next number, an item
  with a box a fresh ☐ and an item in a quote the quote's marks; the
  words after the cursor go with it. Enter in an empty item, its mark
  and box alone, ends the list: the mark goes and the line stays empty;
  an empty item further in moves one level out first (obf-1187), as
  Outdent does. In a code block, a table, a plain text and a Code text
  Enter starts no item; on the desktop Shift+Enter breaks the line
  alone, starting no item and carrying no box.
- **Lists behave as in usual editors and nest three levels**
  (obf-1187), on both apps, in Simple and Advanced. An item indented by
  two or more beyond the item above it is one level further in; a
  fourth level shows on the third, and a line that is no item ends the
  list. Read, the phone and the desktop draw • on the first level, ◦ on
  the second and ▪ on the third, each level 20 further in, a numbered
  item counting per level; the field shows the text as written, the
  phone's with the bullet of its level for the mark. Indent and Outdent
  move the items the selection touches one level, Indent under the
  words of the item above and never past the third level or for the
  first item of a list, the items further in under one going along;
  a numbered item first of its new level counts from 1. Backspace right
  after an item's mark takes the bullet or number off, the words and a
  box staying as a plain line; anywhere else it deletes as it does.
  "- " or "1. " typed at a line's start makes it an item, and makes a
  plain text formatted. On the phone the format bar's Indent and
  Outdent do the moving; on the desktop Tab and Shift+Tab do it too
  (see Desktop ▸ Text editor and Lines).
- **In Simple there is no format bar** (#197): no ☐ and no formats
  over any field, while a field's own buttons, such as a Line's in and
  out, stay. Typed and pasted Markdown still formats, a formatted text
  shows formatted and a table is still edited as its grid, with its +,
  menus and Show as lines.
- **In the editor a table is edited as its grid** (#257), on both apps,
  pasted tables included: a tap or click on a cell edits it in place;
  Tab and Shift+Tab go to the next and previous cell row by row, Enter
  to the cell below, and the arrow keys at a cell's edge to the cell
  beside it, past the grid's edge into the text before or after it; the
  arrow keys from the text go into it. "+" after the last row and after
  the last column adds one. A row's number and a column's letter open
  its menu: insert, move, delete (asking once while it holds words; the
  last one deletes the table), for a column Align left, Centre and Align
  right, and for the first column First column as headings. A column's
  menu groups them (obf-1014): Insert ▸, Move ▸, Align ▸, Sort rows ▸,
  Delete column and First column as headings; full screen Insert ▸,
  Move ▸, Delete column, Show sorted ▸ and First column as headings. While a
  cell is edited, the format bar, where the field has one, holds only ☐,
  bold, italic, strike-through, link and code, on the cell's words (on
  the phone also underline, Text colour and Font size, obf-1181; on the
  desktop also underline, Text colour, Highlight and Font size greyed,
  obf-1182, Ring and Arrow, obf-1184, and Cover, obf-1190, as a click
  on them would end the cell's editing).
  Every change writes the table's lines anew (ADR 0033); the Markdown
  stays the source. **Show as lines** on the grid shows that table's
  lines as text until the cursor leaves them, the field loses focus or
  Show as table is pressed. Column widths are the view's only, never
  stored. Cards and texts that are only read show the grid at the text
  size, long cells wrapping and a table wider than its room moving
  sideways inside it, the header row and a heading first column in view;
  a card shows the first 10 rows and "Show all N" (obf-1048). A click
  opens the table full screen; a click on a cell of its header row sorts
  the rows shown by that column instead, in the view only (obf-1052,
  see Phone ▸ Text editor and Desktop ▸ Text editor and Lines). A small ⋮ at a table's top right corner
  (obf-1050) offers Copy wherever the table shows, and Move up, Move
  down (past the block above or below) and Delete table where the Note
  is edited; Undo takes them back. **Copy in the bar of the table full screen**
  (#324) puts the table on the clipboard as an HTML table and, as the
  plain text, as Markdown, each box in the state it shows, the cell
  being edited written first; on the phone the HTML goes through the
  app's own channel, else the Markdown alone. Copied says nothing.
- **A Code text has no format bar and no ☐** (#213): the field shows it
  in the fixed-width font on the light tint of code, unwrapped, and it
  moves sideways. **A paste that looks like code** into a Plain Note's
  text in the Note editor formats nothing and puts "Keep as code" under
  the text, with a cross that lets the paste be; Capture never asks.
- **A rich paste keeps its formats** (obf-1174, ADR 0033): HTML on the
  clipboard pasted into a Note's, a description's or a Section's text in
  the Note editor goes into a formatted text as Markdown at once; into a
  plain text it asks once "Make this a formatted text?" with No and Yes
  (filled), Yes pasting with the formats, No the words, Back, Esc or a
  tap beside it nothing. Ctrl+Shift+V on the desktop pastes the words
  alone; a Code text, a table's cell, Capture and every other field take
  the words; a paste that looks like code keeps "Keep as code". Phone:
  `TwoRowTextField.richPaste`. Desktop: `rich_paste.rs`.
- **Code is coloured by its language** (obf-1036, ADR 0054): a Code text
  with a language and a code block whose fence names a language a
  grammar knows are drawn in the syntax colours wherever they show
  (cards, read views, the editor's field), only the glyphs' colour
  changing: font, size, tint and line room stay as above. Eleven colours
  (comment, string, number, constant, keyword, operator, type, function,
  tag, attribute, variable), the same values in both apps, one set for the
  light look and one for the dark, each readable on the code tint.
  Without a language, with one this Device does not know, or a fence
  naming none, code stays in the text's colour. The text format badge's
  dialog, while Code is picked, offers "Language": "No language" and the
  grammars by name, and a pick is written at once; "Keep as code" picks
  the language the first line names. Search, Share and Copy give the
  text as written.
- **Grammars of one's own on the Code languages page** (obf-1037; out
  of the Settings since obf-1285): "Code languages…" under the
  Language of the text format badge's dialog (the Note's and a
  Section's alike) closes the dialog and opens it, a page of its own on
  the phone and a Page dialog over the Note on the desktop, with its
  title and the arrow back. Its line says what a grammar is, then each grammar the
  person added by name, with "Replaces the built-in grammar for …"
  under it when it takes a built-in one's place (else its scope), and
  Remove beside it, which removes it at once; under them "Add
  grammar…" opens the system's file picker, any file shown. A file
  refused says so red under the button, with the file's name and what
  is wrong, and nothing is added; the next add clears it. A setting of
  the person, the same on all of their own Devices, in Simple and
  Advanced, on the phone and the desktop alike. An added grammar's
  language is offered in the text format badge's Language after the
  built-in ones, one replacing a built-in one in its place.

### Boxes

- **A tap on a box opens its menu at the finger**: Check, Fail and
  Open, the state it shows left out, and History once it has been
  ticked. It works wherever the box is drawn: in either view of a
  card, in a Section, in a table full screen and in the editor's field,
  also where the text is only read. A box being typed becomes one when
  the text is saved.
- **A tick is no edit of the text.** In a Shared Area everyone with a
  role there ticks any box of any Note and Section; adding, moving and
  deleting boxes stays an edit of the text, the author's and the
  Managers'.
- **A box's id is never seen.** In the field the cursor and a selection
  step over a box as one character and never end inside it; typing next
  to it keeps its id with its glyph, and deleting the glyph, or any part
  of the box, deletes all of it.
- **Show ticks** is a switch in the ⋮ of a Note's card and in its badge
  in the editor, there only while the Note or a Section of it has a box: while
  it is on, each ticked box says after it, small and grey, who ticked it
  last and when ("Ann, Tue 14:02", "You" for one's own, the time alone
  for a person not known or blocked). It is kept per Note in a setting
  of this Device.
- **History** opens a dialog listing every change of the box, the oldest
  first: the state, who and when.

### Checklist and Shopping List Lines

- **A Checklist and a Shopping List are edited the same way**, as one
  block of text with boxes (#184): in the Note editor every Line is a
  text row starting with its box, the rows close together, and the
  cursor moves between them. Cards only check them.
- **A new list starts with one empty boxed Line**, the cursor in it. A
  list this Device may add to always has a Line to type in. **Any other
  list opens without a cursor** and without the keyboard (obf-1374),
  also from its group's heading on the Agenda: a person may only want
  to check a Line or change who sees it.
- **Return** adds a new Line with an empty box under the cursor's Line,
  in the group of a Line with one; in the middle of a Line it moves the
  rest of the Line into the new one. **Backspace at the start** of a
  Line joins it with the Line above: its text goes to the end of that
  Line, which keeps its box and state, and the Line goes, its checks
  staying in the log; an empty Line simply goes. Return makes new Lines.
  **A tap on a Line** puts the cursor where it is tapped; **a tap on the
  empty space under the Lines** puts it at the end of the last Line this
  Device may edit, or into the empty Line a list without one has
  (obf-1374). There is no Add a Line field (obf-1374 removed obf-1071's).
- **The frame around a group holds the group's own Line** and the Lines
  under it, on cards and in the editor.
- **Nothing typed is lost on leaving**: what was typed is stored when
  the cursor leaves a Line and when the editor saves or is left; Lines
  left empty are dropped on leaving.
- On a Shopping List the open Lines keep the order the user gives them,
  as typed in or moved by ⋮ Move up and Move down (#283), also the next
  time; a Line checked while the editor is open stays in its row, and
  shows below the open ones the next time. A struck Line does not move;
  it comes back where it was among the open ones. A name the list
  has already brings its Line back instead of a second.
- **A Shopping List's struck Lines show the soonest back first** (#328,
  Q731 (a)), the same day in the order of their checks, those without a
  reappear time last; each with a day back has it faint beside it at the
  end of its row, before the badge: "tomorrow", "in 3 days", "in 3
  weeks", "in 2 months". A Line ticked shows struck in its row until its
  save, then goes to its place among them (#338); in the editor it stays
  in its row while the editor is open.
- ⋮ of a Line holds the rest (moving it, Delete); a long press in a
  Line's text selects, as in any field.
- **"Removed Lines"** (#268) folds under a list's Lines in the Note
  editor while it has deleted Lines, as a Tally's "Removed entries":
  each deleted Line's text, the last deleted first, with Restore below
  it where this Device may change the Line, which brings it back where
  it was; open or folded as last left, on this Device. A Line goes
  there by ⋮ Delete, and, without an announcement, by emptying or
  joining it while typing, with the text it last had stored.
- **A Shopping List's Line ends in its reappear time badge** (#195),
  before ⋮, in the editor: short text, "—" for none, "Once", "4w",
  "3m", read as "Reappear time: 4 weeks". A tap opens its dialog: Manual,
  Once or After as choice chips, After with a number from 1 to 99 (−
  and +) and Day, Week, Month or Year under it, each change written at
  once, then Close. Where this Device may not change the Line, the badge
  only shows it; a new Line's badge stores it first.
- **A Shopping List has the setting badge "Reappear time for new Lines"**
  (obf-1358) in the Note editor and the desktop's Note dialog, after
  "Show on the Agenda": its value the time in words ("Once", "2 weeks",
  "Manual"), Once until set. A tap opens a Line's reappear time dialog
  under that title, each change written at once, then Close; the Lines
  it has keep theirs, the Lines added after get it, and a new Line's
  badge shows it before it is stored. Where this Device may not change
  the Note, the badge only shows it.

### Lists

- **"Select Lines"** (obf-1359) stands in the ⋮ of a Shopping List's
  Note editor on the phone (always in ⋮) and of its Note dialog on the
  desktop, while the list has a Line this Device may change. It puts a
  box, named "Select Milk", in place of the reappear time badge of each
  such Line; the others keep their badge, which only shows. A bar over
  the Lines holds "Reappear time", greyed while nothing is ticked, and
  Cancel. "Reappear time" opens a Line's reappear time dialog, starting
  at the time of the first ticked Line as they show; each change goes to
  every ticked Line at once. Its Close, and Cancel, end the selection.
  On the phone Undo gives each Line back the time it had.
- A part of a page that is rarely needed folds; the fold is remembered
  per Device in a setting of that Device, closed by default when there
  is already a choice.
- **Every Note list has a compact/detailed switch** on its bar: each
  Area, each Topic, Unsorted (with the Nudge screen), the search results
  and a person's Notes. It is an on/off toggle of the view, not a choice
  of value: one button that says what tapping it does. Detailed is the
  default; each list remembers its own choice in a setting of this
  Device. A search inside an Area or Topic follows that list's switch.
  **A card a tap switched keeps its view** in another setting of this
  Device, per list, until the list's switch changes again, which shows
  every card in the view it sets (#189).
- **Sorting Unsorted goes on to the next Note** (#313, Q718): once a
  Note Unsorted shows is filed, merged or added to a Note, made a
  Checklist, Shopping List or Tally, or given a Routine, Reminder, Frog
  or Session, the Note editor opened from Unsorted or the Nudge screen,
  on the desktop the Note dialog opened from Unsorted, shows the next
  Unsorted Note the list shows (its person filter, on the desktop its
  search), the one after it in the list's order, else the first. The
  list itself stays, on the desktop with its first card selected. Once
  nothing is Unsorted the Agenda shows. A Note opened anywhere else, an
  Area, a search, the Agenda, stays open; a Note moved to the trash
  moves nothing on. On the desktop Ctrl+Z, bringing a sorted Note back,
  shows Unsorted again: the Note in the Note dialog where it was sorted
  there, else its card selected.
- Rows show what the user needs to act, not the stored encoding: dates
  in the device format, values translated, storage keys never.
- **The Areas stand in the person's own order** (#280): on the phone's
  Areas list, the desktop's sidebar and every list of Areas (File
  into…, Area Locks, Link to…, Notes for the feedback), the same on all
  of the person's Devices, a setting of the person (ADR 0040), so the
  others of a Shared Area keep their own. Until the first move they
  stand by the name the app shows, in lower case, a starter Area by its
  translated name, and a new Area sorts in among them; after it a new
  Area goes to the end. Every list passes the core the name it shows,
  so a move counts its place in the order on screen. Topics stay by
  name.
- **An Area's page lists its Topics first, as their own group, its
  Notes under them** (obf-1317): under the heading "Topics" the Topics
  in their order by name, each a row as in the Areas list (phone) or
  the sidebar (desktop), a tap or click opening it; then, under the
  heading "Notes", the Area's own Notes, those of its Topics staying
  inside them. An Area without Topics has neither heading, one without
  own Notes no "Notes"; a search lists its hits alone. Phone:
  `_browsing` in `areas_screen.dart`. Desktop: `area_topics` in
  `app.rs`, over the cards of `Selection::Place`.

### Wording

- The UI speaks in the terms of `CONTEXT.md`: Notes, Areas, Topics,
  Routines, Reminders, People; never of entries, entities or hashes.
- **One action has one name everywhere** (#321, Q724): in a menu, on a
  badge, in the editor and on a button, on the phone and the desktop
  alike.
- **A menu shows at most seven entries** (#321, Q724); the rest go under
  "More…". Entries of one kind go under one entry that opens them as a
  group (the card's This Note ▸, Add ▸, Share ▸, Tidy ▸, a table
  column's Insert ▸, Move ▸, Align ▸, Sort rows ▸, Show sorted ▸,
  obf-1014). The law covers menus of actions only; exempt are **a list
  of choices** (Heads-up lengths, people, calendars, Shopping Lists), **a text
  field's edit menu**, **the badge group** (This Note) and **the
  phone's format bar's ⋮**, which holds every format without room.
- **The names are one per action** (obf-1014): Add a part (the box it
  opens confirms with Add), Merge into…, Find in Note wherever the
  Note's find bar opens (Search stays for the lists and Search all
  Notes), Move to trash (also for a Frog; "Move this Note to the
  trash?" where it asks), Send to a person, Copy text, Open in
  another app, Save photo (Save photo… on the desktop) and Copy photo,
  Share as calendar file,
  Session…, New Topic, Quick note, Share to an app, Attach a file…;
  the card keeps Edit and the quick note Open in the editor, which
  saves first. An Area's entry is Share with people…; the Note's menu
  and group keep Share.
- Errors name the cause and the fix in one sentence each.

### Spotlights

- **Each screen explains itself** (obf-1043, ADR 0055): on a person's
  first visit to a screen its Spotlights show one after another, and
  from then on only a new thing on it gets its Spotlight, once. Each
  screen has its manifest of tips, in the order they show (phone:
  `spotlightManifest` in `spotlight.dart`; desktop: `spotlight.rs`); a
  ticket that adds something to a screen adds its tip there, in English
  and German.
- **The look**: the whole window dims, black at 60 %, with the element
  cut out of the dim, a little larger than it and with rounded
  corners. A card of the theme beside it, on the side with room, over
  it only where a tall element leaves no room elsewhere, at most
  400 wide and 24 from the window's edges, holds one sentence of at
  most 15 words, what the element does for the person, without "tap" or
  "click" where it can do without, then No more tips, Skip and Next at
  its bottom right, Next reading "Got it" on the screen's last tip.
- **It never traps input**: Skip is always on the card; Skip, a tap or
  click outside the card, Esc and Back end the screen's tour and count
  its other tips as shown. A tip is counted as shown before it shows.
- A tour starts only once the screen is on top, its page transition
  settled, with no dialog, menu or other page over it; an element below
  the fold is scrolled into sight first. A tip whose element is not on
  the screen (Advanced only in Simple, Linked from without a link)
  waits for a visit where it is.
- **A tip follows its element** (obf-1214): while it shows, the light
  and the card move with the element after every frame the page draws,
  as when a bar loses a button, and the tip closes as soon as the
  element leaves the page, the rest of the tour still due. The Agenda,
  on the phone and the desktop, starts its tour only once its first
  rows are read, so a tip does not point at a button that changes with
  them, as Quiet today, which reads End quiet day on a quiet day.
- The marks are this Device's (local settings), and "Show tips again"
  in the Settings brings every tip back on it. Tests, kittests and the
  screenshot generators show none; no guide frame shows a tip.
- **They can be switched off** (obf-1060, C3): the switch "Show tips"
  on the Settings' card Tips, on by default and kept on this Device
  (the local setting `tipsOff`), with "Show tips again" under it. Off,
  no screen shows a Spotlight, a new one neither, and none is counted
  as shown; "No more tips" on every tip's card turns it off at once,
  the rest of the tour still due. "Show tips again" turns it on.

### Look

- Light mode: a light teal background. Dark mode: anthracite. The
  accent is teal in both. The theme follows the system, with a manual
  override.
- The background is scattered hand-drawn question marks, a touch darker
  than the background in light mode and a touch brighter in dark mode,
  moving in slow parallax. The parallax stops when the system's "remove
  animations" setting is on.
- Cards and controls must always stand out clearly from the question
  marks.
- **Fat fingers** (#224): one switch of the Device, off at first, on the
  phone in Settings ▸ Look, on the desktop "Bigger text and icons" in
  Settings ▸ This computer. On the phone it grows text 1.3 times on top
  of the system's font size, and icons and tap targets 1.3 times, in one
  place: the theme (`lookTheme`, its `LookScale`) and the text scaler at
  the app's root; a switch, which no density reaches, through
  `LookGrown`. The Agenda's measures (`AgendaSizes`) grow by the same
  factor, and the widget's text with them. On the desktop it is egui's
  zoom at 1.3.
- **Pictograms** (obf-1422): one switch of the Device, off at first, in
  Settings ▸ Look under Fat fingers, on the desktop under "Bigger text
  and icons". With it on every action, a button, a menu entry or a tab,
  shows its symbol large with its words small under it; nothing is
  hidden and the words always stay. So an action is always written as a
  symbol and its words together: on the phone `ActionWords`,
  `ActionIcon` and `ActionRow` (`pictograms.dart`), on the desktop the
  `icon` argument of `alt_keys::button`, `theme::primary` and their kin
  (`pictograms.rs`). `test/pictograms_test.dart` fails on a button
  without one. What is no action stays as it is: the rows of a list, a
  chip, radio button or checkbox that picks a value, the handle that
  drags a Line, a fold's chevron or its + and −, a swatch of colour. A
  bar shows as many pictograms as fit, the rest under ⋮; buttons that
  never go there shrink together where they need more room. A word is
  never broken in the middle.
- **The text has a size of its own** (#326, obf-1019, Q729): Text size,
  a local setting of the Device, Normal (1), Larger (1.15) or Largest
  (1.3), normal at first and for anything unknown, on the phone in
  Settings ▸ Look between the theme and Fat fingers, on the desktop in
  View ▸ Text size and Settings ▸ This computer beside "Bigger text and
  icons". It grows content text only: Notes, Lines, Sections, a table's
  cells, the Agenda's rows and Ask's answers, as they read and in the
  fields they are typed in; buttons, icons, boxes, menus, bars, headings
  of pages and the labels around the text keep their size, which stays
  Fat fingers' alone. On the desktop the words of labels, buttons and
  captions grow with it too, through egui's text styles (Design system
  ▸ Spacing and type, obf-1081); its icons keep their size. The step multiplies the system's font size and
  Fat fingers (the desktop's zoom), never replaces them, and applies
  once where content nests. A formatted text's room, a list item's
  indent and a code block's padding grow with the size it shows at, so
  "Formatted text reads calm" holds at every step. On the desktop
  Ctrl+Plus (and Ctrl+=) and Ctrl+Minus step it, kept at Normal and
  Largest, kept across starts, as the menu bar's keys do (not while
  another dialog is open), and egui's own zoom keys are off: Ctrl+0 does
  nothing. The Agenda's widget keeps Fat fingers alone. Phone:
  `TextSizeScale` and `ContentText` in `look.dart`; desktop:
  `theme::content` and `Look::of` in `text_marks_view.rs`. The AI port
  reads it in read_settings (`textSize`) and, as every setting, does not
  set it.
- **Formatted text reads calm** (#327, obf-1020): wherever a formatted
  text shows, on both apps, every measure in parts of its font's size,
  so a bigger text keeps the look. Its lines lie 1.5 sizes apart. Between
  two lines as it reads lie 0.5 more, 0.8 before a heading, 0.3 after
  one, 0.2 between two items or two quote lines; a blank line makes 1.0
  instead of a line; a compact card's lines keep only the line height.
  Headings are 1.3 and 1.15 sizes, semi-bold on the phone (the desktop's
  bold is its drawn-twice bold). Code is in the fixed-width font at 0.9
  size, on a light tint of the text's colour (8 %, light and dark), no
  frame, the tint only as high as its words (1.3 of code's size) and on
  the desktop a little wider; a code block's lines are 1.3 apart on the
  same tint, and so is a Code text's ground. The font stays the system's
  on the phone and egui's own on the desktop. The phone's field keeps
  the 1.5 line height but no room between lines (a Flutter field could
  only add it unevenly to a wrapped paragraph); the desktop's field
  shows the Markdown with the same room, a code block's and a table's
  lines together, the table's grid where its first line lies. egui puts a
  taller line height under the words and an underline with it, so the
  desktop moves the rows of a laid-out text apart instead (`spread`),
  and a click still finds its character. Phone: `formattedLineHeight`,
  `lineGap`, `codeStyle`, `codeTint` in `text_marks_view.dart`; desktop:
  `LINE_HEIGHT`, `line_gap`, `spread`, `source_spread` in
  `text_marks_view.rs` and `theme::code_tint`.

### Symbols

- **One symbol, one meaning** (obf-1423): a symbol means the same
  wherever it stands, and a thing has the same symbol wherever it
  stands, on the phone and the desktop. The list is
  [symbols.md](symbols.md): each symbol once, with its meaning;
  `test/symbols_test.dart` reads it against both apps.
- **A symbol is clear without its words.** A new one is drawn large and
  shown to two cold readers who are told only the page it stands on.
  Both must say what it does. Two that look alike, such as two calendar
  sheets, are shown on one picture.
- **Words beside a symbol tell where, the symbol tells what**: a table's
  four "Insert …" all show the plus.

### The activity icon

- **While a job runs beside the app, a small ring turns at the very
  right end of the bar** (#225, obf-1326): three quarters of a ring in
  the accent (20 px on the phone, 14 on the desktop) that turns slowly,
  one turn in 2 s, the same for every job, at the right end of every
  phone page's top bar, after ⋮ too (`pageBar`, Capture's bar on the
  iPhone too; Android's quick note has no bar row and shows none), and
  of the desktop's menu bar; the bar's buttons move one place left
  while it shows. On a phone bar without 24 px to spare its last
  button goes into ⋮ while the icon shows, and comes back after. It shows only while a folder round or a join of this
  Device runs, on the desktop also while its paired host answers, or an
  Import runs (obf-1061), or an Area is being deleted (obf-1093), or the
  trash is being emptied (obf-1095), or the Mailbox is being fetched
  (obf-1323), and the app is in view; every sync
  shows it, also the one each minute. The sync runs beside the app (an
  isolate on the phone, a thread with its own connection on the
  desktop): the app stays usable and draws on. With the system's
  "remove animations" the phone's ring stands still as a whole ring;
  the desktop reads no such setting, so its ring always turns. On the
  phone a screen reader hears "Syncing…" once each time the app comes
  into view, not with every sync, and reaches the icon as a button
  named Running; on the desktop the icon is a progress indicator named
  by its job, "Syncing…" for a sync. A tap or click on it opens the
  page Running (obf-1078; see Phone ▸ Dialogs and pages and Desktop ▸
  Menu bar and keys).
- **Each paired Device's row says whether it is reachable and when it
  last synced, with its own Sync now** (obf-1298), in the phone's Sync
  page and the desktop's Sync dialog alike: under its name (on the
  desktop after it, in its row), in the weak colour, "Reachable" or "Not found", a middle dot, then when it last
  synced with this Device, either way round ("Reachable · synced 5 min
  ago", "Not found · synced yesterday": in minutes within the hour, in
  hours the same day, then by the calendar). Reachable means mDNS finds
  it now, or it synced within the last two minutes; on the phone a
  join that reached it at no address makes it Not found until
  discovery hears of it again. Its **Sync now** (the row's kind, beside
  Forget) joins that one Device at once, its switch on or off, in turn
  with the automatic joins, never beside them, and ends a pause Abort
  began; it reads "Syncing…" while asked, and is greyed while the
  Device is Not found or never hosted. Nothing is announced: the row
  itself shows how it went. When it last synced is kept on this Device
  only, in the paired Device's local setting, never synced (ADR 0008).
- **Deleting an Area runs beside the app** (obf-1093), in both apps:
  once the dialog is answered, the Area's row says how many of its Notes
  have gone ("Being deleted: 120 of 340 Notes moved"), a spinner in
  place of its menu (on the desktop, of its chevron), and takes no tap,
  click or drag until the Area is gone; a failure is announced at the
  top, success is not. On the desktop it runs on a thread with its own
  connection, one Note per transaction, its Topics hidden under the
  row; the line is named "Deleting an Area…", and the Delete in the band's ⋮
  asks nothing for it meanwhile.
- On the desktop the same line moves while the Agenda is read for the
  first time after the window opened (obf-1090), named "Reading the
  Agenda…": the window shows at once, the Agenda read on its thread.
- On the desktop it also moves while an Import runs (obf-1061), named
  "Importing…": the Import writes on a thread with its own connection,
  one Note per transaction, and the Import dialog counts its Notes
  ("120 of 340 Notes"); it may be closed and File ▸ Import… shows it
  again, at the end with what went where and Open the Area.

### Alarms and notifications

- An Occurrence's notification offers **Done**, **Snooze** (10 min,
  30 min, 1 h) and **Not today** (Skip, and Tomorrow) without opening
  the app (#269). Done is also at the top of its Note's editor and on
  its card (#215); Snooze and Not today sit in the notification, the
  Agenda row's ⋮ and the Note editor's Due line. **Skip** marks the
  Occurrence neither Done nor Missed: its alarm and Re-nag stop, it
  never shows in the Missed Summary, and it leaves the Adherence, which
  counts it beside it ("92 % this month · 3 skipped"). **Tomorrow**
  skips it and adds a one-time Occurrence of the same Routine the day
  after at the same time; it is offered only for an Occurrence of today
  or later. Neither changes the schedule. Done moves a Plain Note with
  its only Reminder to the trash where the person chose so (#211,
  "Agenda").
- **Quiet Hours are quiet** (obf-1045): in them an Occurrence's
  notification and its Re-nags show on time without sound or vibration,
  never full screen; a Routine with Escalation on rings with sound from
  its first ring, as Escalation is the only way through. An all-day
  Occurrence's first ring still waits until they end (#201).
- **A Heads-up is one plain notification before its Occurrence**
  (obf-1046): the Note's title with how long until it starts ("in
  20 min", "in 1 day"), no Done, Snooze or Not today, no Re-nag, never
  full screen, without sound in the Quiet Hours whether or not the
  Routine escalates. It shows in its Occurrence's notification, so the
  ring replaces it; on the iPhone, which cannot replace a delivered
  notification, it sits in the Occurrence's group beside the ring. Done, Skip or Snooze before it cancels it; the
  Occurrence still rings at its time.

## Phone

### Navigation

- **Never a bottom bar**, on any screen. The bottom edge belongs to the
  system's navigation buttons and gestures; app navigation there only
  causes wrong taps.
- **The end of every page clears the system navigation bar** (#61), on
  gesture and button navigation alike: the last row scrolls fully above
  it, and controls anchored at the bottom sit above it. **The end of a
  page also clears its floating buttons** (#158): the last row scrolls
  fully above them, their margin and a gap included.
- **The Agenda's one floating button is its "+"** (obf-1304), which fans
  out New Reminder, New Routine and New Session (see Both apps ▸
  Agenda) and captures nothing: capture is the Dashboard's Quick
  section (obf-1277, see Capture). Nothing else floats there but what
  it fans out while it is open. **The Agenda's bar has no folder** (obf-1279): the
  Areas list is the Dashboard's Areas button and a swipe left on the
  Agenda (#221); search by text and by #tag stays inside the browser.
- **Tags under the Areas list's search** (obf-1074): while its search
  field is empty, one row of chips right under it shows the most used
  tags, at most twelve, of every level, those more Notes carry first and
  of as many the one first in the tag tree, after "All tags…", which
  starts the row so it shows without a move sideways (obf-1316), there
  also without a tag; a tap on a tag searches for it, as a tap on
  a tag in a text does. Wider than the page the row moves sideways under
  the finger. It leaves out the Notes of a locked Area while it is
  closed, and is read only while the Areas list shows.
- **The Dashboard lists the Favourites** (obf-1208, obf-1278): under
  its Quick section, under the heading "Favourites", the groups Areas,
  Topics and Notes, a group with none left out: an Area opens its page,
  a locked one after its PIN; a Topic, named with its Area under it, its
  page; the Notes are compact cards with their ⋮, no Select and no switch
  of the view. With nothing starred it says "Star Areas, Topics and Notes
  to find them here." It reads only what is starred, again as the log
  changes and back on the Dashboard, and leaves out the Topics and Notes
  of a locked Area while it is closed. While any are left out, one row
  under the heading counts them, "3 Favourites in locked Areas" with
  Unlock beside it, naming no Topic and no Note (obf-1295): its tap asks
  for the fingerprint, face or PIN once ("Show the Favourites in locked
  Areas") and opens all their Areas; refused, nothing opens. The Areas
  opened there or by a starred Area's row stay open while the user works
  from the Dashboard, opening a Favourite and coming back included, and
  close when another page is shown or the app goes to the background
  (not while the system asks for the fingerprint or face). The Areas list
  has no row of Favourites and none of Grooming (obf-1278).
- **Grooming** (obf-1209, ADR 0067), opened by its button on the
  Dashboard (obf-1276). While a locked Area is closed, its tap first asks for
  the fingerprint or PIN ("Search the locked Areas too"): given, the
  locked Areas open as an Area's unlock opens it; refused, only the
  open Areas are searched. The page says "Searching…" while the search
  runs beside the app, in an isolate of its own, and leaving the page
  stops it; nothing runs for it at any other time. Each group then
  shows its title, what Do it does, its Notes as compact cards naming
  their place (a tap opens the Note), the Note kept first, and Later
  (text with icon) and Do it (outlined). Later hides the group until the
  page is opened again; Do it on duplicates or junk moves Notes to the
  trash and offers them back at the top ("Moved to the trash"), on an
  import Area opens the Area. Older versions ("2 versions of one Note")
  and one subject ("3 Notes about one subject", obf-1210) say why they
  were found and that Do it merges the others into the first; Do it
  merges them and says at the top "1 Note merged into Garden plan"
  with Undo, which makes each merged Note its own again. Two Areas, or
  two Topics of one Area, of one name (obf-1221, ADR 0067) come last:
  "Two Areas named Garden", what the first and the second each hold,
  and that Do it merges the second into the first, which cannot be
  undone; Turn round (text with icon) swaps the two, never when the
  first is the app's own Area, and Rename the
  second (text with icon) asks for a new name as Rename does. Done or
  renamed apart, the group goes without an announcement. Two that may
  not be merged say so and have no Do it and no Turn round; Rename the
  second is then outlined, offered where this Device may rename it.
  Persons that are one (obf-1282), Same Person ticked at the top, say
  "2 Persons that are one", why they were found and that Do it joins the
  second into the first, the Persons as compact cards, the one kept
  first; Do it opens Join (obf-1281), joining at once where no field
  differs, and after each Join the group shows the rest, gone once one
  is left; back from the Join page leaves it as it was.
  With nothing found it says "Nothing to tidy up."
- **The tag tree** (#267, Q623, Q639): "All tags…" in the row of tags,
  on the phone first (obf-1316), on the desktop last, opens every tag of the Notes by its levels, the top
  level as written (`#life`), a level below by its own part (`health`),
  indented, each with how many Notes carry it or a tag below it; the
  levels below a tag unfold by its arrow, the top level alone at first.
  A tap on a tag goes back to the Areas list searching for it, as a tap
  on a tag in a text does. Typing `#` in the Areas list's search shows
  the tags starting with what is typed as chips under the field, at most
  twelve, the one typed exactly left out; a tap fills it in. The tree
  and the chips leave out the Notes of a locked Area while it is closed,
  as every list does.
- **The search filters** (obf-1299, obf-1360): every search of Notes, on
  the phone and the desktop and in Ask's search alike, reads a word
  starting with `+` (keep) or `-` (leave out), a filter word, a colon and
  values separated by commas as a filter: `kind:` with a Kind's name in
  one word, lower case (`plainnote`, `checklist`, `shoppinglist`,
  `tally`, `session`, `person`, `account`, `login`), `area:` and `topic:`
  with an Area's or a Topic's name (a Topic in any Area), `tag:` with a
  tag, its `#` optional, which keeps the tags below it too; in German
  `art:` (`einfachenotiz`, `checkliste`, `einkaufsliste`, `strichliste`,
  `einheit`, `person`, `konto`, `zugang`), `bereich:`, `thema:`, `wort:`.
  A value with a blank or a comma is quoted, `+area:"Old car",Work`, with
  `"`, or “ „ before and ” “ after. Any value of a filter counts;
  different filters must all hold (`-area:Car,Work -topic:People`). Every
  language's words count in every language, names and words folded as
  the search folds (`+Art:Zugang`); a Starter Set place counts by the name
  shown and the one stored. Alone filters list every Note they keep; with
  words, those holding them, wherever the filters stand. Each field counts
  once per sign; a later one, a word without a sign (`kind:login`), an
  unknown filter word, a value naming nothing (`+kind:frog`, `+area:Boat`),
  an empty value and an unclosed quote are searched as text. The
  Dashboard's Kind buttons type `+kind:…`. What a search's cards mark and
  the find bar of a Note opened from them find are its words without the
  filters. A closed locked Area's Notes stay out, as in every list (but
  see the Dashboard's Kind buttons). Both cores read a query alike
  (`kind_filter.dart`, `kind_filter.rs`, `kind_filters.json`); the words
  live there, not in the strings.
  Typing `+` or `-` into the search of All Notes, an Area or a Topic
  (obf-1361), phone and desktop alike, opens a popup under the field:
  first the four filter words with that sign in the app's language
  (English where none of its own fits), then after the colon and each
  comma the values starting with what is typed, folded: the Kinds' words
  in the Kinds' order, the Areas and Topics by the names shown, a Topic
  with its Areas beside it, the tags with `#`; the values already in the
  filter and the one typed in full left out. A tap, Tab or Enter (Search
  on the phone's keyboard) takes the row picked, the arrows pick one; a
  name with a blank, a comma or a quote goes in quotes. Escape, or typing
  on past what fits, leaves the text as typed; after a value is taken the
  popup stays shut until the text changes. Only what this reader may see
  is offered: a closed locked Area, its Topics and its Notes' tags not.
  Both cores complete alike (`FilterCompletion` in `kind_filter.dart`,
  `complete` in `kind_filter.rs`).
- **Ask** (#267, ADR 0051, obf-1192, ADR 0063) is experimental and off until "Ask
  (experimental)" (#333), a switch of the phone in Settings offered in
  Advanced only, is on; while it is off there is no Ask button, no Ask
  page and no address by hand, and nothing else of pairing or sync
  changes. While it is on, its group shows in Simple too. The provider
  is no setting of Settings (obf-1285): **⚙** at the end of the Ask
  page's bar (Provider, after New chat, Chats and Start over, not while
  a question runs) opens its page, read again on the way back, the
  phone's twin of the desktop's provider card: the protocol as radio buttons, the
  base URL only for an OpenAI-compatible provider with its error under
  it, the model, the API key hidden as typed with an eye button that
  shows it and the line that it stays on this phone, for an
  OpenAI-compatible provider "Let the model think"; whether Ask may
  change the Notes is chosen on the Ask page (obf-1346, obf-1419). What is typed counts
  at once and is kept in the phone's secure storage (Keychain, Android
  Keystore), never synced and in no Backup; a storage that did not keep
  it is announced at the top. It is a button of the Dashboard (obf-1276),
  shown while Ask is on, and opens the Ask page, which
  asks the phone's own provider directly as the desktop's Ask panel
  does (see Desktop, "Menu bar and keys"), no computer involved. Before
  the first question to a provider, protocol, address and model alike,
  the page shows in place of the question field the provider, its model
  and address and what is sent, with Allow and Not now; nothing is sent
  before Allow, and a provider not allowed is asked about again before
  the next question, which stays in the field. While the provider is not
  set up, the question field says what is missing with the fix as its
  error, Ask cannot be pressed, and "Set up provider" beside it opens
  the provider's page, read again on the way back (#317). **The model's badge and two named choices stand in a row right
  above the question field** (obf-1346, obf-1419): the model asked with ▾, whose tap opens the badge's dialog with the
  models the provider lists less those taken off (obf-1249, ADR 0081),
  the one asked ticked, a tap picking it, each with an x that takes it
  off this phone's list, and "Other model…" at the end, where a name
  typed and sent is picked; and "Read only" and "May change Notes" side
  by side, the active one filled, the first at first and kept with the
  provider: the second lets Ask change the Notes (obf-1288). A switch whose
  two states mean different things names both, never a bare toggle. On a
  screen too low for its text size (`_low`, obf-1418: Fat fingers or
  Pictograms on a small phone, any phone held sideways) the row ends the
  thread and scrolls with it, and sideways Ask stands beside the field, so
  that the answers and their changes keep room. While a
  question runs none takes a tap, and the model's ▾ is gone. While Ask may
  change Notes with an OpenAI-compatible
  provider, a weak line under the row says that a local model needs a
  context of 8192 tokens. While a
  question runs, a status line under it says "Asking Anthropic…", once
  Notes were read "Asking Anthropic… 3 Notes read", with Stop, which
  puts the question back into the field and ends the question at its
  next round. **Ask's changes stand under the answer that made them** (obf-1418, ADR
  0095), on phone and desktop: how many they are, with Accept, Reject and
  Inspect, also once Ask only reads again. Inspect opens them there as a
  patch, removed lines on red with "−", added ones on green with "+",
  never wrapped, scrolling left and right, each change with its own
  Accept and Reject; more than a few lines are cut until "Show all (N
  more lines)". "Side by side" shows them whole beside each other (see
  "Two versions side by side"). A line under the buttons names what goes along. A
  password and a one-time code are covered, and what lies in a locked
  Area while it is closed is named only by that. Accept and Reject are
  greyed while a question runs, and each is announced. Changes of no
  answer of this chat stand at its end, under "Other changes by Ask that
  wait", and while any wait elsewhere than under the newest answer a line
  above the field says so, with Show, which goes to them. The desktop's
  review page is for the AI port alone. Until Accept nothing of them shows anywhere
  else on the phone: no list, card, alarm, Autofill, sync, send or
  export reads them. A question not answered goes back into the field,
  and its cause and fix stay under it, with Details, until the next is
  asked (#317). **The questions stand as a thread above the field, the
  oldest first** (#315), **each question at the right in a bubble, its
  answer under it at the left**, as chat apps show them (obf-1230): the
  bubble is tinted the accent's container tone (`primaryContainer`, its
  words `onPrimaryContainer`, at least 4.5:1 in light and dark), with
  rounded corners, its bottom right one nearly square, and no outline
  or shadow, so it is no card; its words are at the answers' size and
  grow with Text size as they do (`AskQuestionBubble`). The question
  asked and the last one not answered stand in the same bubble. Each
  question has Edit at the bubble's left, greyed while a question runs,
  which puts it into the field with the cursor at its end to be asked
  again after the whole thread, and under it its answer with "From
  these Notes", "Also read" and a row of Copy text, Keep as Note, Add to
  Note… and Share to an app (#316): Copy text and Share to an app hand
  on the answer alone as Markdown, its links kept, Share with its HTML;
  Add to Note… adds the question and answer, as Keep as Note keeps them,
  to the Note picked as a Section, then "Added to “…”" opens that Note;
  Copy text and Share only for an answer with words, none of them under
  a question not answered. Report answer (obf-1193) ends the row under
  every answer: it opens the mail app with a mail to the developer
  holding the question, the answer, the provider and its model and the
  app's version, nothing else, a long answer cut with "…" and the mail
  saying so; nothing goes before the user sends it, and no mail app
  taking it is announced at the top. The question asked, or
  the last one not answered, ends the thread, which scrolls to it once
  it is asked and once it comes back. Start over in the bar drops
  them; leaving the page and a restart keep them, on this phone only
  (obf-1228). **New chat** in the bar before Start over, shown as Start
  over is, keeps the thread among the earlier chats and leaves an empty
  one; **Chats** between them, shown while there are earlier chats and
  no question runs, opens a page of the earlier chats, the one left
  last first, each named by its first question, and the one tapped
  becomes the thread, the one before going first among the earlier
  chats; at most 50 are kept, on this phone only, as the thread is
  (`askChats`, obf-1232, ADR 0082). **The questions asked are a history, as fish's**
  (obf-1231): the last 100 asked on this phone, kept as a local setting
  (`askHistory`, never synced, never in the log, in no Backup), an
  immediate repeat once, and Start over leaves them. Up of a hardware
  keyboard in the field steps to an older one and Down back, through
  what was typed, the newest step, to an empty field under it; typed
  text does not filter them, and in a question of several lines the
  arrows move the cursor until it is on the first or last line.
  "Earlier questions", a history icon beside the field, greyed while
  none was asked or a question runs, opens a page of them, the newest
  first (a menu would outgrow itself), and the one tapped goes into the
  field. **An address by hand** sits under each
  paired Device of the user's own that hosts on the Sync page, a field with its line of what it is
  for and its error under it once it is left or submitted; one kept
  while Ask is off is still tried by sync.
- **The Dashboard is the start page** (obf-1276, Q1): the app opens on
  it once the first start's pages are done, the lock shows it again,
  and it is the first of the three first pages. Its bar's title is the
  app's brain picture and "Old Brain Fix" (obf-1308), not "Dashboard";
  the picture is silent, the title read as the app's name. On top, under its
  heading "Quick", the **Quick section** (obf-1277, see Capture) has a
  button for each way to capture, so capture needs no scroll on a small
  phone (obf-1299); under it the Favourites (obf-1278, see "The
  Dashboard lists the Favourites"). Under them, under its heading "Go
  to", one button per place (see Design system, Buttons), in this order:
  **Agenda**, with how many Occurrences are due today and neither Done
  nor skipped ("3 due today"); **Areas**, with how many Notes are
  Unsorted ("7 Unsorted"); **People**, with how many Persons there are,
  which opens the People page (obf-1280, see "The People page");
  **Finances**, with how many
  Accounts there are, which opens the Finances page (obf-1283, see "The
  Finances page"); **Logins**, **Tallies**, **Shopping Lists** and
  **Checklists** (obf-1299), each with how many Notes of its Kind are in
  the lists, as many as its search finds, which open the search over
  every Note with their Kind filter typed in, in the app's language (see
  "The Kind filter"), its cards with the usual search and selection; on
  the phone the Areas list's search on a page of its own, as a tag
  tapped opens it, on the desktop All Notes searched. On the phone, while
  a closed locked Area holds Notes its count counts, its tap first asks
  for the fingerprint, face or PIN once ("Show those in locked Areas
  too"), as the Favourites' Unlock does (obf-1295): given, those Areas
  open and the list shows what the count counts, and they stay open
  while the user works from the Dashboard and close as the Favourites'
  do; refused, the search lists the open Areas' Notes only. Without such
  a Note it opens at once; on the phone **Frogs**, which opens the Frog
  view as the Areas list's frog does (obf-1313), the frog staying on
  that bar too; **Grooming**, which asks for the fingerprint or PIN
  first while a locked Area is closed (see "Grooming"); **Imports**, where a folder
  can be picked, which opens the page of the Imports; on the phone
  **Running**, also when nothing runs, which opens the page Running
  (obf-1306); **Settings**, their first page; and **Ask**, while it is
  on. A count of 0 shows nothing, and so do Frogs, Grooming, Imports, Running,
  Settings and Ask, which have no count that says what waits. **Profile** is no button among
  them but the right end of the Dashboard's bar (obf-1307): the Profile
  picture, named "Profile" by its tooltip, which opens the Profile page
  and never goes into ⋮. The counts are read while the
  Dashboard shows, in an isolate of their own beside the app, never
  holding a frame up, again as the log changes and back from a page
  opened over it; until they are in, no count shows. Every Area counts,
  a closed locked one too: a number tells nothing of what its Notes
  hold. Back on the Dashboard the Areas opened meanwhile close, as back
  on the Agenda, but those opened from its Favourites (obf-1295), which
  close when another page shows or the app goes to the background.
- **The People page** (obf-1280), reached from the Dashboard's People:
  on top the band (see Design system, The header band) with a search
  that finds Persons only, by their names, company, emails and phone
  numbers, its ✕, and **All** beside it, an outlined button that empties
  the search and lists every Person again. Under the band a row of
  outlined buttons, an icon before the words, wrapping: **New Person**,
  which asks a name and makes a Person in the Area for people, in none
  while there is none, offering that Area for the first as everywhere,
  then opens it; **Join two Persons** (obf-1281, see "Joining two
  Persons"); **Import contacts** where the phone has contacts; and
  **Import a vCard file** where files can be picked, both as the
  Imports page runs them.
  Under it every Person in the lists of any Area, by name, as compact
  cards that name their place, those of a closed locked Area left out;
  a tap on a card opens the Person, and no view switch. **Select** in its
  bar selects as a Note list does (#273), with the selection's File
  into…, Importance, Export as AXT file…, Send to an app nearby…,
  **Write to phone** where the phone has contacts, and Move to trash;
  no Merge into…, as a Person never merges. Phone: `PersonsScreen` in
  `persons_screen.dart`.
- **Joining two Persons** (obf-1281, ADR 0087): Join two Persons acts
  on the two Persons ticked, the first as the page lists them, by name,
  kept. With not exactly two ticked it starts Select and the
  announcement says to tick two. Two Persons that differ in nothing
  else are joined at once. Otherwise the **Join page** opens: its bar
  titled Join two Persons, a line naming the Person kept and the one
  going to the trash, then for each field both hold differently its
  label, the two values side by side, the kept one's on the left in the
  text's colour and the other's in the weak colour, and choice chips
  **Left**, **Right** and, for the Name and the Description, **Both**,
  Left picked at first; at its end **Join**, filled, the page's one main
  action. Back leaves it joining nothing. After a Join the announcement
  "Persons joined" offers Undo. Phone: `joinPersons` and
  `JoinPersonsScreen` in `join_persons_screen.dart`.
- **The Finances page** (obf-1283), reached from the Dashboard's
  Finances, built like the People page: on top the band with a search
  that finds Accounts only, its ✕, and **All**. Under the band the
  **This month** card while there is an Account: the current month of
  every Account in the lists, whatever the search, per currency, its
  code heading it while there are more than one: **In**, **Out** and
  **Left** (In and Out added), transfers in neither, then "Most spent
  on" and the 3 categories whose sum is most negative, each with its
  sum, neither "Transfer" nor none among them. Under it a row of
  outlined buttons, an icon before the words, wrapping: **Import
  statement**, where files can be picked and while there is an
  Account, into the one Account or, with more, the one picked from a
  list asked first; **Categories** and **Payee rules**, each opening a
  page of its own (they left the Settings); **New Account**, which asks
  a name, then the currency, the region's in the field, makes the
  Account Unsorted once both are given, and opens it. Under it every
  Account in the lists, by name, as compact cards with their balance,
  those of a closed locked Area left out, of the card too; a tap opens
  the Account, and no view switch. The switch **AI reads the bank
  details** (obf-1362) with its line, off at first, the person's own:
  Ask and the AI port see a Transaction's bank details only while it is
  on; on the phone last, under the Accounts, so the small screen shows
  them first; on the desktop under the buttons, as the list scrolls on
  its own. **Select** selects as on the People
  page, without Write to phone; no Merge into…, as an Account never
  merges. An app link to the Settings' old Categories section opens
  Categories. Phone: `FinancesScreen` in `finances_screen.dart`,
  `CategoriesScreen` and `PayeeRulesScreen` in `category_settings.dart`.
- Settings, Backups, Sync and About are reached only through the
  Dashboard: **Settings** has its button there, and **Profile**, the
  picture at the right end of its bar (obf-1307), opens the Profile page: picture, name and short code; Backups and recovery;
  Your Devices; People; Settings of this Device, a second way to the
  Settings; then About Old Brain Fix, an entry of its own beside them,
  never inside the Settings (#325, Q728). No hamburger menu, no ⋮ menu
  for them.
- **A Profile goes as an AXT file or in one exchange nearby**
  (obf-1332, ADR 0088). On the phone's Profile page **Send my Profile**
  hands an AXT file of the Profile, `Ann.axt`, picture included, to the
  app the user picks, and so does **Send yours back**. **Exchange in
  person** (obf-1331), on the Profile page beside Send my Profile and
  under People, opens one page for both sides: the own small QR code,
  which only starts the connection, on top, the camera (**Scan their
  QR**) under it in sight, and that both Devices need the same network.
  Whoever scans first starts it: both Profiles go both ways over the
  local network in one step, pictures included, and nothing is asked on
  either side; a scan ends the own listening first. **Add a person**
  keeps the ways from afar, a QR from a picture and a pasted link; a
  code read from a picture exchanges nothing, as it would verify without
  the person there. The scanner's page then gives way to the person's
  Profile, verified, and the top says whether the own Profile reached
  them; the scanned page gives way to the scanner's Profile, not
  verified. A failure (the other Device not reached, one of
  the user's own Devices, a code that holds no Profile, no card yet) is
  said at the top, why behind the tap, and the page stays for another
  try. An AXT file holding a Profile opens the person's Profile as a
  card file does, never the page of records with Accept and Decline.
  Card files (`.obfcard`), card links and the QR codes of earlier
  versions still open as before.
- The levels run Dashboard, Agenda, Areas list, Area, Topic: **the
  Agenda is the level above the Areas list**, and the Dashboard the one
  above the Agenda. **Swipe left on the Dashboard opens the Agenda, and
  on the Agenda the Areas list**, as the Dashboard's Areas does; swipe right goes
  back from the Areas list to the Agenda and from the Agenda to the
  Dashboard. In the notes browser, **swipe right goes back** one level
  (Topic, Area, Areas list, Agenda) and **swipe left goes forward** into
  the last selected Area or Topic, if there is one. The last selected
  Area and Topic are highlighted.
- **The Dashboard, the Agenda and the Areas list are three pages of one
  `PageView`** (#258, obf-1276), side by side in this order: the
  platform's own drag and fling (`PageScrollPhysics`), counted from the
  touch-down so a quick short flick switches both ways; letting go past
  the middle or with a fling switches, otherwise they spring back. All
  three are built with the first and kept, so a swipe builds none. Back,
  by the system or the arrow in the bar of the Areas list and of the
  Agenda (obf-1311), goes one page back, the Areas list to the Agenda
  and the Agenda to the Dashboard, where it leaves the app; the
  Dashboard's bar has no arrow. On the big screen both arrows stay,
  beside the sidebar's Dashboard and Agenda; the Dashboard's buttons move between them too;
  nothing else does, and the lock goes back to the Dashboard.
  An app link to the Agenda and a tap on the Catch-up Notification show
  the Agenda. An Area, a Topic and their Notes are pages pushed on top,
  as is the Areas list of a tag's search. On iOS a drag that starts at
  the left edge moves no page (Q570). With the system's animations off
  the pages still follow the finger, and letting go lands at once.
- **In an Area, a Topic and All Notes "+" fans out** its kinds (#161),
  and on the Agenda New Reminder, New Routine and New Session
  (obf-1304),
  each an icon with its words, upward from the button as the lock
  screen's fan does. Its Note opens, in an Area or a Topic, the Note editor on a
  new Note filed there, the cursor in its text and the keyboard up, with
  no "Add a part" (obf-1140); in All Notes, the quick note.

### Gestures

- **The green "!" comes with the ink** (obf-1143, obf-1204): the look's
  theme gives every ink its mark, of buttons, menu entries, chips, cards
  and rows, and each "+" and fan entry takes it through TapMarked; it
  marks a tap once it is a tap, not a press that became a scroll, and a
  long press where the ink itself takes it. A switch, a checkbox, a radio, a
  card's selection box and a button of the bar of formats have no ink:
  their change marks the last touch (`markedChange`, `markedTap`), once
  per touch, so a row with a box shows one "!". A tap into a text field,
  a drag and a control that is off show none. Work a tap begins that
  can take longer, Sync, Back up now, an Import, a bundle, an AXT or
  Pack file, Ask, Restore, opening a Legacy, and Read the text or
  Transcribe again, runs through `TapMarks.work` or `TapMarks.track`:
  past half a second its end shows a second "!" where the tap was,
  green, or red in the theme's error colour where it failed. "Show taps"
  in Settings ▸ Look, under Fat fingers, switches all of it off on this
  phone; tests and screenshots start without it.
- **Tap is the primary action.** On a list row it opens the thing; on a
  checkbox it checks. **A tap on a Note card switches that card** between
  its compact and its detailed view, in place (#189); in "merge into…" it
  picks the Note. A tap on a link in its text, a formatted text's or a
  bare `http://` or `https://` address (#222), opens that link instead; a
  long press on it is still the card's. A tap on a row or card never
  opens a menu, nor selects it: a list selects with its boxes (see
  Cards, #273).
- **An app link opens its place without asking** (#261, ADR 0046): a
  Note, an Area or Topic, the Agenda, Unsorted or one of the app's
  pages, as its own menu opens it. A target this Device cannot see is an
  announcement, "Not available here", never an error dialog. A file link
  is the one link that asks first, once, naming the file and the app
  that opens it, and opens only a file of the shared folder.
- **Long-press is the secondary action**: a menu, or the editor when
  there is only one thing to do. A long-press on a Note card opens its
  editor, as Edit in its ⋮ does; nothing else opens it from a card. A
  long-press on the lock screen's "+" opens text capture (#282; see
  Capture). A long-press never changes data by itself.
- **An Area moves while rearranging** (#280, obf-1089): the phone's
  Areas list's top bar has Rearrange, a button, with two Areas or more
  (obf-1315). Until Done, which takes its place, leaving the page or a search, each
  row shows a drag handle in place of its ⋮; a drag that starts anywhere
  on the row, either way, moves the Area, a tap on a row opens nothing,
  a swipe on it does not change the page, and the swipe left does
  nothing; a tag's chip searches and "All tags…" opens the tag tree,
  either ending it. Each move is kept at once. Outside of it a row has no
  handle and a long press moves nothing. A screen reader moves an Area
  with the row's actions, Move up, Move down, Move to the start and Move
  to the end. The search's hits carry no handles.
- **A horizontal swipe only navigates** (see Navigation); it never
  changes data or swipes a row or card away. The exceptions are the
  full-screen table, where a one-finger drag on its cells moves it
  sideways, as its bar does, a table wider than the editor's field
  (#257), which a drag on it moves sideways, a table wider than its room
  on a card or in a text being read (obf-1048), which a drag on its
  cells moves sideways, as its bar does, and a Code text in the Note editor (#213),
  which a one-finger drag moves sideways; on a card a Code text is cut
  off at the edge instead; and an Area row while the Areas list
  rearranges (obf-1089), where a drag moves the row; and the row of tags
  under the Areas list's search while it is wider than the page
  (obf-1074), which a drag on it moves sideways.
- **On the iPhone a pushed page goes back with the edge swipe** (#243,
  Q570), iOS's own, from the left edge; a browser level goes back with
  a swipe right anywhere, as on Android. A page that holds its leaving,
  such as one asking to keep changes, takes no edge swipe. A long-press
  on a Note card gives the iPhone's haptic where Android vibrates.

### Announcements

- **An offer to undo** (#268): what was just deleted on the phone and
  can be restored says so at the top at once ("Moved to the trash",
  "Line deleted", "Entry deleted", "Frog moved to the trash", "“From”
  label removed", "Transcript removed"), and so does a Skip or Tomorrow
  made in the app ("Skipped", "The day after instead", #269), whose undo
  takes the skip back; one made on a notification offers none. A
  selection moved to the Trash is one offer for all of its Notes (#273).
  It ends
  with "Undo"; its
  tap undoes it, and a screen reader hears "Undo" as the tap's hint. It
  shows before what waits, a newer one takes the place of the one
  before, and left alone it goes by itself after 10 seconds, undoing
  nothing. What it deleted stays where it always went: the Trash,
  "Removed entries", "Removed Lines", or "again" under its file; a
  "From …" label has no such place and stays gone.
- **"+" stays whatever filter is on** (obf-1070, C13): in an Area, a
  Topic and All Notes, "Show Notes by…" never hides it. A Note the
  filter hides is made and opened as usual; back in the list the top
  says "Made, hidden by the filter", ending with "Show", whose tap
  clears the filter, as Both apps ▸ Announcements names. It is an offer as the one to undo is: it shows
  before what waits, takes the place of the offer before, a screen
  reader hears "Show" as the tap's hint, and left alone it goes by
  itself after 10 seconds. With "Me" in the filter nothing is said.
- **A restore that brought folders back asks for them once more**
  (obf-1169): before "Backup restored.", one page "Choose the folders
  again" says why, with **Choose the folders** (filled), which opens the
  system's folder picker at the shared folder and then at the Backup
  folder when it is another, and **Later** (outlined); Back is Later.
  A folder chosen is kept, one backed out of or left for later is
  forgotten. "Backup restored." then says, behind the tap, what came
  back: the settings, the locks with their PIN, the folders still
  there and the paired Devices, each only when it did. Google's copy
  brings none of them and has no such page.
- **A restored Backup's speech model is offered** (obf-1098): right
  after the restore, "Transcribe voice Notes on the phone?" offers the
  model the Backup names, with **Download** and its size, or **Pick the
  file again** for a model taken from a file, and **Not now**, which
  drops the offer. A model fetched drops it once it is in use. A model
  in use here already, or a phone where Whisper does not run, gets no
  offer. Still not in place on the next start, the top says "The
  speech model from the Backup is not on this phone yet", ending with
  "Download" or "Pick its file", once; its tap fetches it, and Settings
  offers it after that.

### Capture

- **The Dashboard's Quick section captures** (obf-1277): on top of
  the Dashboard (obf-1299) one plain button per way, Text, Voice, Photo,
  Gallery, Paste and File (File: #267), each the Device has, then
  Editor and Reminder; one tap each, no fan and no "+" on the
  Dashboard. A Note captured there shows on top of the Agenda, which
  the app then shows, as a Note captured on the Agenda did; Reminder
  stays on the Dashboard. The Agenda's "+" (obf-1304) captures nothing:
  it makes Reminders, Routines and Sessions (see Both apps ▸ Agenda).
  **The lock
  screen's "+" fans out** the same ways but Editor and Reminder, each
  an icon with its words, upward from the button; it is not a bottom
  sheet. While the fan is open, "+" reads as close; a second tap on
  it, a tap outside or Back closes the fan. Text opens text capture, Voice starts
  recording at once, Photo opens the camera, Gallery opens the system's
  picture picker and continues as a photo Note, Paste opens text capture
  filled from the clipboard: its text in the field, its picture as the
  Note's photo, both when it holds both, and a line on the screen, no
  announcement, when it holds neither. File opens the system's file
  picker, several files of any kind at once, and continues as text
  capture with them attached as the Note's Attachments; a file larger
  than 256 MB, or one that cannot be read, is not attached and is
  announced, the others are. The clipboard is read only on
  that tap, never on opening or in the background. **A long press on
  the lock screen's "+" opens text capture at once** (#282), as Text in
  the fan does, with no fan; a tap still fans out. On the Dashboard Text
  is one tap, so it has no long press. A screen reader announces the long press with the button ("write
  a Note at once"), and on the iPhone, whose VoiceOver has no long press,
  it is among the button's actions. The text capture
  screen keeps its Photo, Voice, Gallery, Paste and File buttons. Every other
  quick entry point (widget, tile, shortcut, also when the phone's key
  or gesture settings or a button-mapper app start it; no code reads a
  key) opens its capture screen directly, with no fan and no screen in between.
- **Editor follows File in the Quick section** (obf-1141, obf-1277),
  with the editor's pencil: it opens an empty Note in the Note editor,
  the cursor in its text and the keyboard up, with no "Add a part".
  Left by Back it is kept Unsorted with a Nudge in 1 h, as the quick
  note's Open in the editor keeps it, and shows on top of the Agenda as
  a Note captured there does; left with nothing in it, it makes nothing
  and the Dashboard stays. The lock screen's fan has no Editor, as the
  editor shows the Areas.
- **Reminder ends the Quick section** (obf-1277), with the alarm
  clock: it opens the editor of a new Reminder at once, whose Note is
  made from the text typed there, once at the next full hour, with the
  chips In 1 h, Tonight, Tomorrow and In a week (#271), as New Routine
  or Reminder set to Once offers them. The lock screen has none.
- **A Tally's shortcut opens its entry page directly** (#284): "Add to
  home screen" in a Tally's card's ⋮, offered where this Device may add
  entries to it, pins a shortcut named as the Tally (Android's own
  prompt places it; "Private Tally" for one in a locked Area set to
  Masked, the home screen being as public as the lock screen). On the
  iPhone, where no app may place an icon, the entry reads "Add to the
  app icon" and puts the Tally among the actions of the app icon's long
  press, the newest four, said at the top. A tap opens the Tally's
  entry page with no screen in between, over whatever the app showed;
  as the Agenda widget's pick, it opens its locked Area first and,
  behind the App Lock, after the unlock, since the page shows the
  Tally's targets and latest values. Once the page closes, saved or
  not, Android goes back to the home screen with the app kept as it
  was, unless the user left the app between the tap and the page, or
  while it was open; the iPhone, which lets no app leave itself, stays in the app
  where it was. A Tally deleted, in the trash or no longer this
  Device's to add to opens only the app, with "This Tally is no longer
  there." at the top.
- **On the iPhone a share waits for the app** (#241): iOS lets no Share
  extension open its app, so "Old Brain Fix" in the share sheet keeps
  the text, links, pictures, the app's own files or any other file and
  says so on a small card with OK. The next time the app opens or comes back, each share
  opens Capture as on Android, and a Pack, Profile card, Sent Item,
  bundle or AXT file (obf-1146) opens as "Open with" opens it. A share carries no source app on
  the iPhone.
- **On the iPhone iOS's own prompts may come beside Capture** (#243,
  #244): the first Photo asks iOS's camera permission, and Paste may
  show iOS's own "Allow Paste" prompt each time it reads the clipboard.
  Both are iOS's, not the app's, and are allowed beside "Capture never
  asks anything"; the app itself still asks nothing there.
- **A file shared in becomes an Attachment** (#267): any file another
  app shares, other than a picture or a sound file, opens Capture with it
  attached, one Note with the text and pictures shared with it, written
  at once; a file of the app's own types (a bundle, Sent Item, Profile
  card or Pack) and an AXT file (`.axt` or `application/vnd.axt`,
  obf-1146), a Profile's among them (obf-1332), shared to the app open
  as "Open with" opens them.
- **A page printed to the app comes in as a shared PDF does** (#293):
  on Android, Old Brain Fix is a print service with one printer, "Old
  Brain Fix"; a print job opens Capture with its PDF attached, named
  after the job's document, without a source app, as Android names
  none. Where Android keeps the app from coming up by itself, the print
  waits and opens Capture the next time the app opens or comes back.
  Settings ▸ Capture ▸ "Print to Old Brain Fix", in Simple and Advanced,
  says whether Android has the service on and opens Android's print
  settings, where only the user turns it on; the iPhone has no row.
- **Logins fill other apps and web pages through Android's Autofill**
  (obf-1197): Settings ▸ Capture ▸ "Passwords and passkeys" (obf-1215),
  in Simple and Advanced, from Android 10 on and not on the iPhone, says
  what is on, read again whenever the app comes back: "Passwords on" or
  "Passwords off", and from Android 14 "· Passkeys on" or "· Passkeys
  off" after it, then what it does. From Android 14 its one button
  Change in Android opens Android's list of providers, where both are
  turned on and off; before Android 14 Turn on opens Android's screen
  to pick the Autofill service and Turn off stops it. In a form of another app or a browser, a username, password or
  one-time code field offers one row, "Old Brain Fix: unlock to fill",
  which holds no Login. A tap asks for the fingerprint, face or screen
  lock every time; given, the Logins for that app's package, or for the
  page's domain in a known browser, show as rows of name and username,
  locked Areas included, and the one picked fills its username,
  password and current one-time code. Refused, nothing happens; without
  a Login a short Android toast says "No Login for this app"; such a
  toast over another app or the browser, here and for passkeys below,
  is the one kind of announcement not at the top. Nothing is saved from
  other apps.
- **Passkeys live in their Login and serve the browser alone**
  (obf-1198, ADR 0068): the row "Passwords and passkeys" above turns
  them on and off in Android's list of providers (Android's settings
  where that screen is missing) and says whether they are on. A site's sign-in in a browser on Google's list of
  privileged browsers offers one action, "Old Brain Fix: unlock for
  passkeys", which holds no passkey; a tap asks for the fingerprint,
  face or screen lock, then lists the site's passkeys by username and
  Login name, and the one picked signs in without asking again within
  two minutes. Making a passkey offers one place, "Old Brain Fix",
  asks the same, and writes the passkey into the Login of that site and
  username, or a new Login in Unsorted. A native app, or a browser off
  the list, gets the toast "Passkeys from Old Brain Fix work in the
  browser"; an origin that is not `https` on the site is refused
  without one; a Login the phone may not change gets "This Login can't
  be changed on this phone"; without a passkey for the site "No passkey
  for this site". The desktop shows only "Has a passkey".
- **The quick note is the text, the Nudge buttons and Open in the
  editor** (#142, #352, obf-1080): nothing else, in Simple and Advanced
  alike, on every capture path (text, Voice, Photo, Gallery, Paste,
  share, widget, tile, shortcut, also one a phone key or gesture
  starts). What a path brought in, a recording, photos or files, shows
  above the text. **Open in the editor** saves the Note at once,
  Unsorted with the default Nudge, and opens the Note editor on it in
  place of the capture screen; leaving the editor
  returns to where Capture was opened from. It waits while there is
  nothing to save and is not offered behind the App Lock.
- **The quick note takes its recording's Transcript** (obf-1082): with
  a speech model, "Transcribing…" shows under the recording made there,
  over a moving line of its own (3 px, still across the width
  with "remove animations"), until Whisper is done or could not make
  it. The Transcript then goes into the text field, filling an empty
  one or after the text as a new paragraph, the cursor left where it
  was; while the user types it waits until typing rests for 1 s. Under
  the recording it stays, folded under "Transcript" until a tap opens
  it, and it stays the recording's Transcript. A Transcript still
  waiting for the pause is saved with the text by a Nudge button, Back
  or Open in the editor. Left before Whisper is done, the Note is saved
  with the text as it was and the recording gets its Transcript later,
  not the text. A recording shared in is not taken into the text.
- **The Note editor holds what the quick note no longer shows** (#352):
  under This Note its badges the Kind, the place (File into…) and the
  Importance; under Add "+" with Remind me…, in Advanced Frog and
  Session…, Voice, Photo, Gallery, Paste and Attach a file…; under Tidy
  Merge into…, which adds it to another Note, and Add to a Shopping
  List; the format bar rides on the keyboard.
- **The Note editor's actions stand in four named groups** (obf-1073),
  as in the desktop's Note dialog, **on a bar at the page's bottom, not
  in the Note** (obf-1239): above the keyboard and what rides on it (the
  format bar and the bottom row), the groups are **tabs** (obf-1286):
  one row of them, each its icon over its name in the accent, side by
  side across the width; a tap chooses one, on the accent's tint, and
  shows only its buttons under the row, and a tap on the chosen tab
  folds it, leaving only the row; a screen reader hears its name, a
  button and whether it is open. The chosen group's buttons stand
  without a heading of their own, at most a third of the page high and
  moving on their own; the text takes the rest and moves on its own. In
  a room under 320 high while the keyboard is open, as a phone held
  sideways, the bar gives way to the text until the keyboard closes.
  Which tab is chosen is kept on this Device (local setting
  `editorGroupOpen`, the group's name, never synced), all folded at
  first; where only the settings `editorGroupOpen:<group>` of an older
  version are kept, the first of those groups is chosen. A tab this Note
  does not show leaves the row folded. Not chosen, the tips of what a
  group holds point at its tab. **This Note**, the row of badges, and
  on a Plain Note the Kind badge could make a Login, Make a Login…
  (obf-1287); **Add**
  ("+", Voice, Photo, Gallery, Paste, Attach a file…, Add a part,
  Relate to…),
  **Share** (Send to a person, Share to an app, Export as Pack…, Export
  as AXT file…, obf-1145) and
  **Tidy** (Merge into…, Add to a Shopping List, Move to trash, the
  last filled on the error colour, obf-1099). Chosen, a group's compact
  buttons stand side by side, wrapping; a group with nothing this Device
  may do shows no tab. The top bar keeps
  Undo, Redo and Find first, then the calendar, History and Revert all
  changes; none of the groups' actions goes into its ⋮. Voice records on a page of its own
  with the big stop button; Stop, Back and Stop on the notification keep
  the recording on the Note.
- **A pause ends a recording only where the Device says so**
  (obf-1053): Settings ▸ Capture ▸ "End a recording after a pause",
  kept on this Device only, offers Off, the default, which ignores
  pauses, and 2, 3, 5 or 10 s. Set, every voice recording on the phone,
  the quick note's and the editor's page alike, also one the iPhone
  goes on with locked, ends once the microphone stayed quiet that long
  after it heard something, and is kept as Stop keeps it; a recording
  nothing was said into yet goes on. Android ends a recording on
  locking anyway (#368). The row shows only where the phone records.
- **Settings ▸ Quick note** (per Device, ADR 0008) keeps only the switch
  Nudge buttons, on by default. The switches that once added File
  into…, Frog, Session or Tally, Add to a Shopping List, the Importance
  and the format bar to the quick note are hidden (#352); what they
  stored stays and has no effect.
- After saving, the new Note's card shows with the same options, for
  whatever was not done while capturing (merging into another Note
  among them): in its detailed view, a tap switching it to compact. Enriching is never required; a Note left without an
  Area or Topic stays Unsorted.

### Agenda

- **The Agenda's bar on the phone says "Agenda"** (obf-1308), the
  brain picture and "Old Brain Fix" being the Dashboard's, with the
  arrow back to the Dashboard left of it (obf-1311), and **holds
  3** (obf-1185, obf-1276, obf-1304), in this order: All Routines and Reminders, Month calendar
  (obf-1167) and Quiet today, which reads End quiet day while today is
  quiet (obf-1304, see "A quiet day"). Running left it for the Dashboard (obf-1306), as Ask and
  the Profile picture did (obf-1276); the folder, New Reminder, New
  Routine and New Session are not on it (obf-1279, obf-1304): the Areas
  list is the Dashboard's and a swipe away, the others are what the
  Agenda's "+" fans out (see Both apps ▸ Agenda), and New Routine and
  New Session stay on All Routines and Reminders too. The desktop's holds All Routines and
  Reminders alone, Month calendar being in its sidebar and Running in
  its menu bar (see Desktop). When the phone's bar is too narrow for all
  of them, All Routines goes into ⋮ first
  (see The bar). All Routines and Reminders lists every one
  alphabetically by name, also those beyond the week, and a tap opens its
  editor; its bar's **New Routine or Reminder** (obf-1185) opens the
  editor of a new Routine whose Note is the text typed there, its New
  Session (only in Advanced) the editor of a new Session made the same
  way, and its Export writes one calendar file of all of them. **Month
  calendar** (obf-1167) opens a month's grid, its weeks from the First
  day of the week (obf-1376), today in a
  ring, a dot under each day with a Reminder, a Routine due once a week
  or rarer (`Routines.monthMarks`, on the desktop `month_marks`: more
  than 52 Occurrences in the 52 weeks from its start, COUNT and UNTIL
  aside, is more often and left out) or an appointment of the calendars
  the Agenda shows; the arrows beside the month's name go a month back
  and on. The day tapped, today at first, lists under the grid in the
  Agenda's form and order, its boxes checking off as there, a tap
  opening the Note, and "+" at the end of its heading opens the
  editor of a new Reminder on that day, all day. The desktop's is a page
  of the sidebar, without appointments. Its bar holds Calendar where the
  phone has a calendar page, which opens the Calendar
  page: "Read from your calendar" (the appointment running at Capture,
  and the switch that shows the calendar's appointments on the Agenda,
  whose calendars are picked on a page of checkboxes, none at first) and
  "Write to your calendar" (the calendar mirror). It is the only way
  there: Settings have no Calendar row (obf-1285), and an app link to
  `settings/calendar` made before opens the page. Nothing on the Agenda selects rows to share.
- **The Agenda's rows are tight, their targets are not** (#208): on the
  phone every box and ⋮ is 40 by 40 dp, a heading at least 40 high with
  2 above and below it in its card, an entry 40 high, 6 between two
  cards, entries indented 48; an Occurrence's card is 48 high and the
  next starts 54 below it, where 0.3.1 had 56 and 68. The "Eat a frog"
  rows and the appointments' rows are as tight. Not as tight as the
  widget, whose rows lie 4 apart. With Fat fingers every one of these
  measures is 1.3 times (#224).
- **The row a notification tap asked for is marked** (obf-1039): its
  card on the find bar's tint (tertiary container) in a 3 dp ring of
  the tint's strong colour (tertiary), a Missed Occurrence's line in
  the Missed Summary alike with corners of 8, scrolled a fifth down
  from the top or a little lower, so the heading or row above it starts
  whole under the bar and a first row of today keeps the Today heading
  (obf-1137); its day unfolds first where it was folded (obf-1305); one
  mark at a time, gone once the app goes out of sight. See Alarms and
  notifications.
- **A calendar appointment's row is read only**: no checkbox, the
  calendar's colour down its side, the calendar icon and the calendar's
  name. A tap unfolds its place and description and folds them again;
  ⋮ or a long press opens "Copy into a Note", which makes a new Unsorted
  Note of its title, time, place and description and shows its card on
  top. The calendar mirror's own entries never show as appointments.
  Nothing of an appointment is kept or synced.
- **The home-screen Agenda widget shows exactly what the Agenda shows**
  (#153, #194), in the Agenda's order: the Missed Summary with its
  Missed Occurrences, the "x Unsorted" row, which opens the Unsorted
  list, then under "Today" the rows of today and the "Eat a frog"
  section, then the Agenda's coming days, "Tomorrow" and the five days
  after it under their weekday and date, each with its rows and
  appointments, dimmed, an empty one with "Nothing planned". It moves on
  at midnight without the app, showing the days its snapshot still
  holds. It is one list that scrolls when it is taller than the
  widget. **Its groups are the Agenda's** (#209): a Shopping List's and
  a Checklist's name as the heading, without a box, its words where a
  boxed heading's begin, with their open Lines under it and those
  checked today struck, box checked (#276); a Checklist
  Routine's Occurrence with its Lines; a Session's Occurrence with its
  picks; each entry with its box, indented alike in every group so its
  box stands where the heading's words begin, a Line under another
  Line one step further. A Shopping List shown as its count, or Masked,
  and a Masked Checklist are the heading alone, as on the Agenda. A box
  there checks what the same box on the Agenda checks, with the same
  result: an Occurrence, a Line for its Occurrence, a Checklist's Line,
  a Frog, a Missed Occurrence, a Shopping List's Line; unchecking is
  done in the app. **Only today's rows and the Missed Occurrences tick
  there** (#194): a coming day's box, unlike the Agenda's, checks
  nothing and opens the app. **A Session's box only shows Done**, and a tap on it
  does nothing; a pick's box shows whether it has an entry, and a tap
  on the pick, box or words, opens the app at its entry form, its
  locked Area first, once the App Lock is open. Appointments, the lists'
  headings and the other headings have no box; every other tap opens
  the app. Masked rows show as on the Agenda and the lock screen.
  Nothing of an appointment is kept for the widget either.
- **On the iPhone the Agenda widget** (#242) is medium or large and
  differs where WidgetKit decides: it does not scroll, so it shows the
  rows from the top as far as its height allows, never a heading as its
  last row, and "+n" for the rows left out, which opens the app like
  every other tap. With Fat fingers fewer rows fit. A box ticks without
  opening the app and shows checked at once; the app applies it the
  next time it opens or comes back. The appointments show while the app
  has full access to the calendars. Capture there is one small Capture
  widget, its button opening voice, text or photo as chosen when the
  widget is edited (text until then), the same widget on the lock
  screen, and a Control Center control each for voice, text and photo;
  each opens its capture screen directly, as Android's widgets and
  tiles do.
- **A place widget opens one Area, Topic or Note** (obf-1329): a small
  tile with the place's glyph (an emoji near its icon, as no home screen
  has the app's icons; a folder without one, a note for a Note), its
  Area's colour behind it and its name; a tap opens it in the app as its
  app link does, over whatever the app showed, behind the App Lock after
  the unlock, one gone with "Not available here" at the top. The place
  is picked as the widget is placed on Android, in a plain list of the
  Areas, each with its Topics, then the starred Notes, and in the
  widget's settings on the iPhone; neither offers anything of a locked
  Area. **A place in a locked Area shows only a lock and "Locked"**, no
  name, glyph or colour, as a Masked alarm hides its Note, the home
  screen being as public as the lock screen; whether the Area is open
  in the app does not matter. Its tap asks for the fingerprint, face or
  PIN, then opens it. A widget keeps only its place's id and looks it
  up in the app's list each time it shows: a place no longer listed, an
  Area or Topic deleted or a Note no longer starred, shows "Not
  available here", and its tap still opens the Note while it exists.
  Nothing of a locked Area is kept for the widget.

### Cards

- **A Login's card shows its name, its username and its first address**
  (obf-1195, ADR 0064), in the compact and the detailed view, an app's
  address as its package; the detailed view also shows "One-time code"
  over the current code and the seconds it still holds, the next code
  when they run out, as the Login's page does, while it holds one a code
  is computed of (obf-1294); a tap on the code copies it as on its page,
  the time it is cleared in under it, the rest of the card keeping its
  tap and long-press (obf-1296); never its password or a passkey, and no
  Copy button there. A Login without a name shows "Login" there.
- **A photo gets out of the Note** (#149): full screen its ⋮ offers
  Save photo, Copy photo and Share to an app on the phone (obf-1014),
  Save photo putting it into the phone's Pictures in the album "Old
  Brain Fix" (Android 10 and later; before it, Save photo is announced
  as failed with Share to an app as the fix), and only while
  its file is on the phone. Saved and copied say nothing, nor does
  a share sheet left without an app; a failure is announced.
- **An Attachment shows on its card** (#267, ADR 0047): each file a row
  with the icon of its kind (a PDF, a text document, a table, plain text
  or Markdown, any other file), its name, its size and its pages when
  they were counted. A tap opens it, on the card and in the Note
  editor, asking nothing, as the file is the Note's own (unlike a file
  link, #261): **a PDF full screen like a photo** (#286), drawn by the
  system's own renderer (Android's `PdfRenderer`, the iPhone's PDFKit),
  its pages swiped sideways and zoomed with two fingers, however they land (obf-1406), or with a
  double-tap, which zooms to the spot tapped and the next one back to the whole page, a zoomed
  page panning instead of turning, "Page 2 of 12" at the top when it has
  more than one, and its ⋮ opening it in another app;
  back closes it. Only the page shown and the one on either side are
  drawn, as large as they show, the page shown anew when zoomed. A PDF
  the system cannot draw (one locked with a password), an Office file
  and any other file open with the system's app for its type, except
  an Android app (`.apk`, `.apks`, `.apkm`, `.xapk` or
  the media type of one), which asks once first: "… could install an
  app. Open it anyway?", with the person who added it when another
  person did; a file whose bytes have not synced yet, or one no app
  opens, is announced. Its Attachment Text goes into the Note's text (obf-1234), never under the file. **Each row of a
  saved Note has a menu of its own** (obf-1401): a ⋮ at its end, and a long-press on the row, which
  open the same entries where the finger is: Open, as the tap, and Share to an app, which hands
  that one file under its own name to the app picked; a file whose bytes are not here, that cannot
  be written or that no app takes is announced, a share sheet left says nothing. Share to an app
  on the Note itself takes its Attachments along beside its photos and recordings (obf-1402),
  each under its own name, one not on this Device left behind. A file left to a computer and
  not read yet, of a kind with text and with its bytes here, has a third entry, Read text now
  (obf-1403), not in a Legacy space: the phone reads it because it was asked, never by itself;
  the line under the row says "Reading the text…" meanwhile, the text goes into the Note's text
  as any file's, and a file without text or one that cannot be read is announced. Where the Note may be
  changed, Move to another Note… and Make a Note of it end the menu (obf-1404): the first opens
  the Note picker with every Note that takes the file, a whole card picking, and says "Moved to
  “…”" with Open; the second makes a Note in the same Area holding the file and says so with
  Open. The file's text is read again in its new Note; what the old Note's text holds stays. A
  contact file whose bytes are here has Import… before those two (obf-1405), not in a Legacy
  space: it names how many contacts the file holds and asks once, then runs the People import
  with its own announcements; a file without a contact is announced; the Attachment stays.
  A calendar file (`.ics`, `text/calendar`) on a Note not in the trash has the same Import…
  (obf-1407): a page of its own, Import and Cancel above its lazily built list, lists, under "Each becomes a Reminder.", the events that will be
  imported with their date, time and repetition in the app's wording, a time given for a named
  zone marked as not converted, and under "Not imported" the skipped ones with their reason;
  Cancel and Import, no Import with nothing to import; then "N Reminders made."; each event is
  a Note of its own beside the file's Note and related to it. A file held in
  Capture for a Note not saved yet has no menu, and on a Note of one file alone the long-press
  stays the card's, which opens the editor. While a computer is
  to read it (a PDF of more than ten pages or not counted, a larger
  file), "The text follows from the computer." stands there instead. A
  Note of one file alone is that file as its card, its name as the
  title, and goes by the file's name wherever only its words fit, rows
  and alarms included. In the Note editor each file has Read the text again (not for a file left to a computer) and
  "Remove Attachment, keep text", asked once, where this Device may;
  the card's ⋮ ▸ Tidy offers the last too. "Attach a file…" under the
  editor's Add (obf-1073) picks more files.
- **What each group of a card's ⋮ holds on the phone** (obf-1014), each
  opening as a second menu at the ⋮, one thumb's reach from the first:
  **This Note** File into… (compact card), Add to Favourites or Remove
  from Favourites (obf-1208), Show ticks, Hidden from AI,
  Remove "From …", a Tally's Add to home screen, Make it a Tally, Make
  it a Checklist, Make it a Shopping List, Show on the Agenda ▸ (its
  choices in a menu of their own) and Back to a plain Note; **Add**
  Remind me…, in Advanced Frog and Session… (compact card), Add a part
  and a Tally's Add entry; **Share** Send to a person, Share to an app,
  Copy text, Export as Pack…, Export as AXT file… (obf-1145), Add to
  calendar and Share as calendar file; **Tidy** Merge into… (compact card), Add to a Shopping List,
  Uncheck all, Move to trash, which asks nothing and is undone at the
  top (#268), and Remove photo, keep text, Remove recording and Remove
  Attachment, keep text, one per photo, recording or file. A group past seven entries shows six and More…,
  which opens the rest the same way.
- **Hidden from AI** (#267, ADR 0049): a card's ⋮ and an Area's menu in
  the Areas list have the switch "Hidden from AI", the Note editor its
  badge, offered on a Note or Area in no Shared Area and, once marked,
  always to take the mark off; it is read as the menu opens. A shield
  beside the Important marker on a card and on an Area's row shows what
  is hidden, a Note by its own mark or its Area's; the editor's badge
  says "Off, hidden by its Area" when only the Area hides it.
- **Favourites** (obf-1208): a card's ⋮ ▸ This Note, the menu of an
  Area in the Areas list and of a Topic on its Area's page offer "Add to
  Favourites", once starred "Remove from Favourites", read as the menu
  opens; the Note editor has the badge Favourite, a switch. Anyone may
  star, in a Shared Area too, each person for themselves; a Note in the
  trash offers none. A small star beside the Important marker on a card
  shows a starred Note. The Area's menu keeps to seven entries with
  Export ▸, which opens Export as Pack… and Export as AXT file… as a
  second menu at its ⋮.
- The editor opens only through a long press on the card, Edit in its
  ⋮ or the pencil of a detailed card's action row (#281). Only a
  search's card that lists places found opens on a tap, at its first
  place, and a tap on a place opens the Note there (obf-1047).
- In the Note editor a text that is only read, the Note's or a
  Section's, selects with a long press, with Copy and Find in Note in
  the toolbar above the selection (#183, obf-1055; see Text editor).
- **Several Notes are selected with "Select"** (#273, Q655): every Note
  list, Unsorted and its Nudge page, an Area, a Topic, All Notes, the
  search's hits and the Trash, has Select in its bar while it shows a
  card this Device may change, as a long press opens the editor and a
  tap switches the view.
  It puts a box at the top left of every card this Device may change
  (ADR 0013); only the box ticks, a tap and a long press on the card
  still do what they do. While it selects the bar's title says how many
  are ticked ("3 selected") and its buttons are, in this order, Stop
  selecting, Select all, File into…, Merge into…, Importance, Export as
  AXT file… (obf-1145; a single Note names the file, several go under
  the day's name) and Move to trash, in
  the Trash Stop selecting, Select all and Restore. The actions after
  Select all are greyed while none is ticked. Select all ticks every card the list
  shows after its filter and search; once all of them are ticked it
  reads Select none and unticks them, the boxes staying (obf-1206). On
  a narrow bar Select all stays before the actions, which go into ⋮
  first. File into… opens the picker of #272, marking the place when
  all of them sit in one; Merge into… opens the Note picker with every
  Note, the ticked ones included, and a ticked Note picked takes the
  others in, all in one go; Importance opens its three at the button.
  An action ends the selection; Move to trash asks nothing and offers
  one undo for all of them at the top (#268). Back and swipe right drop
  the selection and stay on the page, as do Stop selecting and a search
  emptied; on the Areas list beside the Agenda back leaves for the
  Agenda, and leaving drops it too. The cards a reload no longer shows
  leave the selection.

### Dialogs and pages

- Text and buttons must be readable at the phone's default font size:
  buttons stacked full width or in one row of two, never a cramped row
  of four. A row of three is allowed when every label is a few
  characters long, like "10 min", "30 min", "1 h". The content scrolls if it does not fit; nothing shrinks to
  fit.
- **The control goes below its text.** In every row that holds text and
  a control (switch, button, dropdown), the control sits on its own line
  below the text, always, also when the text is short.
- An editor with several fields is a full-screen page with Save in the
  top bar; secondary state changes are rows at the bottom of the page.
  The Note editor's settings are its badges (see Cards).
- **A custom Heads-up** (obf-1087): "Custom…", last in the Routine
  editor's Add heads-up menu, opens a dialog "Custom heads-up" with a
  typed number ("How long before", "From 1 to 720." under it for hours)
  and the units as choice chips under it, minutes, hours, days and weeks,
  for an all-day schedule days and weeks only; Add stays off until the
  number fits the unit, Cancel adds nothing. One set already is not set
  twice; set, it lists like the others ("45 min before") with its ✕.
- **Something Hidden from AI is not given away** (#267, ADR 0049):
  filing it into a Shared Area (a card, the selection, File into…),
  merging it with a Note of a Shared Area either way (a card, the
  selection, Merge into…; the selection stays when nothing merged),
  sharing an Area that is hidden or holds a hidden Note, Send to a
  person and Export as Pack ask once, naming what is hidden: "… hidden
  from AI. What is hidden from AI is not given to other people. Show it
  to the AI first." with Cancel and "Show to the AI", which takes the
  marks of what is given off and goes on. A Note hidden by its Area's
  mark is only named with the Area, and the question says the mark
  comes off in the Area's menu; one tap never shows the other Notes of
  that Area to the AI. Send and sharing an Area ask before whom.
- **An export of a Login asks whether its secrets go along** (obf-1200,
  ADR 0064): Send to a person, Share to an app, Copy text, Export as
  Pack… and Export as AXT file…, on a Note, a selection, a Topic or an
  Area holding a Login, ask once, after the question Hidden from AI and
  before whom or the Pack's tree: "Include the passwords and one-time
  codes of 3 Logins?" with "Include them" and **No**, filled and
  focused. Without them each Login goes with its name, username and
  addresses. Back or a tap beside it exports nothing. An export without
  a Login asks nothing; the Backup is no export and asks nothing.
- **"Forgot PIN?" stands beside every field that asks for the PIN**
  (obf-1427, ADR 0096): on the lock screen under Unlock and in the PIN
  dialog under the field. Its page takes the Backups' passphrase or the
  recovery key, typed or scanned, then asks for a new PIN. What stays
  locked without either stands under "If you have neither"; while no
  Backups are set up, only that shows. Nothing there deletes anything.
  While no Backups are set up, a warning with "Set up Backups" stands
  under a new PIN's fields and under App Lock in the Settings. With a
  PIN set, setting Backups up, printing or sharing the Recovery Sheet
  or a Legacy Sheet, naming a Legacy Contact, syncing with a code and
  sending a bundle ask for it first. Back after the re-lock time, the
  fields for a PIN, the passphrase and the key are empty, and the New
  PIN dialog and the page with this Device's code are gone.
- **Legacy Contacts have a page of their own** (obf-1201, ADR 0066):
  on the Backups page, right after the Recovery Sheet, and before
  "Take Notes back" while Backups are not set up, a card "Legacy
  Contacts" says how many are named, and "Show Legacy Contacts" opens
  the page. It lists each contact on a card: the person, their Device
  by the name it was paired under or its key's short code, and how its
  copy stands ("Waiting for the next Backup.", "Waiting to meet…",
  "Copy sent: the Backup of <date>."), then their Legacy Sheet with
  "Print or save" and "Share" as the Recovery Sheet has them, and
  Remove, which asks once ("Remove Ben as a Legacy Contact?") with
  Remove in the error colour. "Name a Legacy Contact", the page's one
  filled button, opens a dialog listing the Devices of other people
  that can be named; a tap names one, Cancel names nobody. With none to
  name, the page says only the Devices of people one shares an Area
  with can be named. Without Backups set up, the page says a Legacy
  copy is made with each Backup and "Set up Backups" goes back to the
  Backups page; while the copy made last is for other contacts than
  those named now, it says so, with "Back up now" where this phone
  writes Backups.
- **A Legacy held opens into a space of its own** (obf-1202, ADR 0066):
  under them, while this phone holds a copy for another person or has
  opened one, "Legacies you hold" lists each copy, the person and
  "Backup of <date>", with Open, and each space opened, "Legacy of Ann"
  and "Opened on <date>", with Open and Close. Open on a copy leads to a
  page asking for the key of their Legacy Sheet: typed, or "Scan the
  Legacy Sheet" with the camera app, or "QR code from a picture", both
  opening the copy as soon as the key is read. A key that is none, one
  that does not open the copy on this phone, or a picture without one is
  said under the field; a damaged copy at the top. A copy opened shows
  as its space. The space's page starts with a card "Legacy of Ann:
  nothing here syncs or rings.", then each of its Areas with how many
  Notes, "Show Notes", which lists them as cards to read, a tap showing
  one in full, and "Take over into my Notes", which copies the Area as a
  new Area of one's own, its Routines, Reminders and Frogs left behind,
  and says "3 Notes taken over" at the top; its Unsorted Notes can be
  read. Nothing in the space is changed there; an Area taken over is
  changed in one's own Notes; a recording plays only on its Notes page.
  Close asks once ("Close Legacy of Ann?") with Close in the error
  colour; the copy held then opens again. The space's store is opened by
  its page alone and closed with it: no alarm, widget, sync or calendar
  of the phone ever reads it.
- **Running, a button of the Dashboard (obf-1306; not on the Agenda's
  bar or the Areas list, obf-1312), a tap on the bar's activity icon
  (obf-1326) and a tap on the quick note's moving line open the page
  Running** (obf-1078, C21): the line under "Transcribing…" takes the
  tap a little above and below itself; the page's own icon opens nothing
  more, and while the app is locked neither opens it, as it names Areas
  and folders; it closes when the app locks. A card for each job beside the
  app (a sync with a Device, an Import, the Transcripts, Photo Texts and
  Attachment Texts being read, the speech model's download or copy, an
  Area being deleted, the trash being emptied) says what it does, how far it is when known ("120
  of 340 Notes", "3 of 12"), "Since 14:32", what Abort does where it
  does more or less than stop at once, and an outlined Abort, which
  reads "Stopping…" until the job stops; with none, "Nothing runs in the
  background." An Import stops before its next Note and keeps the Notes
  it made, its page and the page Running say "Stopped: 120 of 340
  imported", and the top says "Import stopped.", what it made behind
  the tap. Deleting an Area stops before its next Note, the Area staying
  with the Notes not moved. A sync round or join, a recording, photo or
  file under way ends first; then the automatic syncs pause (a paired
  Device asking hears 503 and comes back later) until Sync now, or the
  other recordings, photos and files wait, those asked for again and a
  recording something waits for still read; either until Go on on the
  page or the next start. The speech model's fetch is
  cancelled. What Abort stopped stays under "Stopped" while the app
  runs, the paused ones first with Go on, then the newest, at most ten.
  The search index is built within a search, so it is no job here.
- **Empty the trash now**, last on the Trash's bar (in its ⋮ when the
  bar is full) and not while selecting (obf-1095), is greyed while
  nothing in the trash can go and while the trash is being emptied; what
  can go is counted beside the app when the page opens and as the log
  changes, never in a frame. It asks once, "Delete 128 Notes and 4
  Routines for good? They can't come back.", a part that would say 0
  left out, with Cancel and **Delete for good** on the error colour, and
  cannot be undone. It runs beside the app as one batch: the line under
  the bar moves, the page Running lists "Emptying the trash" without
  Abort, a failure is announced at the top, success is not, and the
  Trash reads itself again once the log changed. Notes this Device may
  not change and Frogs stay.
- **A Login's page** (obf-1195, ADR 0064): the kind badge offers Login
  on a Plain Note and Plain Note on a Login. Its fields sit in the card
  of its name, before its description: Addresses, one a line, a web
  address opening on a tap and an app's showing its package beside the
  Android icon; Username; Password, a bar of one width for any password
  until a tap shows it and a second tap covers it, covered again when a
  page opens on top, the page is left or the app goes into the
  background; One-time code (obf-1196), "Not set up" or the current
  code openly in two halves ("123 456"), a ring emptying beside it and
  the seconds it still holds, the next code showing when they run out,
  a tap on the code copying it (obf-1296; it has no Copy button, and a
  screen reader hears "Copy" as its tap),
  or "Set up, but no code can be computed from it" with why under it;
  "Has a passkey" while it holds one. Under each value its text buttons
  with an icon: Copy (username, password), Change
  (addresses, username, password), which opens a dialog with one field
  and Save, the password's hidden until its eye, and Make a password;
  under the one-time code Scan QR code (a photo with the camera app),
  QR code from a picture, Paste link (a dialog with one field for the
  otpauth:// link or the secret alone, what is wrong with it under the
  field and nothing saved) and, while it holds one, Remove, which asks
  first. A scanned QR code that holds no one-time code, or a photo
  without one, says so under the field, no announcement. Copy of the
  password or a tap on the code says under it that the clipboard is cleared in
  30 seconds, and takes it off then if the clipboard still holds it or
  does not say; no announcement. Make a
  password opens a small page: the password, Length (20 at first) with
  − and +, Letters, Digits and Symbols as switches, the last one on
  greyed, "Make another" and "Use this password". The first Login made
  asks "An Area for your passwords?" with Not now and "Make Passwords
  Area", which makes the Area Passwords hidden from AI with the Login in
  it; with a PIN it is locked, left open until the Agenda shows or the
  app locks, and the top says so; without one a dialog says it is not locked and how to lock
  it. The History shows a password's and a one-time code's values
  covered as the Login's page does.
- **Make a Login… asks for a Login's fields among the Note's lines**
  (obf-1287), under This Note of a Plain Note the Kind badge could
  make a Login: a dialog "Make a Login" with a line under its title,
  then Web address, Username and Password, each an editable combo box
  (Design system ▸ Fields) offering every line of the Note as it shows,
  blank lines and repeats left out. Each starts on what the Kind badge
  fills it with, else empty; a line picked puts in the value its label
  fills ("user: ada" gives "ada"), any other line as it is. Create makes
  the Login as the Kind badge does, then with what the fields hold, the
  line the password came from leaving the text (ADR 0064), and
  the first Login asks for the Area for passwords as the badge's does;
  Cancel and Back leave the Note plain.
- **"Met with someone…" sits on the New Tally page from "+"**
  (obf-1203), a button above the page's card, clear of the keyboard: it
  asks only the person's name in a name dialog, Create makes "Met with
  Anna" with one Check field "Met" where the page files, and closes the
  page; Cancel makes nothing and stays on the page. The page from a
  Session's "New Tally" does not offer it. Under each Check field, on
  the Tally's detailed card above its chart and on its compact view
  under its total, "Last: 3 days ago" ("Last: today", "Last:
  yesterday", "Not yet") and "This week 1 · this month 2 · this year
  3", of the entries the card counts. A Person's detailed card shows,
  under its own rows, each Tally related to it by "Met", under the
  Tally's name, as the Tally's own detailed view (obf-1353): "Add
  entry", a chart per field and its entries, the latest five and the
  older folded, its buttons taking their own taps.

### Text editor

- **The Note editor and Amend type in two rows** on the phone and the
  tablet, unless Settings of this Device switch it off, which gives the
  system's text field back.
- The top row is the whole text in the system's text field, so the
  keyboard's suggestions, autocorrect, swipe typing and voice input
  work. A tap puts the cursor where the finger is (#312, Q717); there is
  no magnifier and no dragging the cursor. A long press selects a word
  as usual, its handles drag its ends, with Copy, Paste, Search and
  Delete in the toolbar above the selection.
- The bottom row shows the cursor's line as a text field does: from
  its start, the cursor right after the text before it; a line wider
  than the row scrolls sideways only as far as keeps the cursor in
  view, so ◀ and ▶ move the cursor, not the letters. It sits directly
  above the keyboard, only while the keyboard is open; it is a bar of
  the field, not a sheet, and never takes the keyboard's focus. It
  rides on the keyboard and never sits on the screen's bottom edge, so
  it is no bottom bar. **◀ and ▶ move the cursor one character** (an
  emoji is one); held, they repeat, faster the longer they are held.
- **A long press on the bottom row starts selecting** where the cursor
  is and never moves it. While selecting, ◀ and ▶ show in inverted
  colours and move only the selection's moving end; the toolbar above
  the selection offers Copy, Paste, Find in Note and Delete; typing replaces the selection and ends
  selecting; another long press ends it with the cursor at the moving
  end.
- **A small toolbar floats just above a selection** (obf-1055), in
  place of the system's menu, wherever a Note's words are read or typed:
  the Note editor's fields and Section texts, a Line, a table's cell,
  Amend and a table's own page. It offers Copy, Paste where the field
  may change and the clipboard holds text, Search in the Note editor,
  and Delete where the field may change; no Cut, no Select all. A long
  press on an empty spot of a field shows only Paste, which puts the
  text in there, or nothing with nothing to paste. Search opens the
  Note's find bar with the words selected as they read, their first
  line holding any. The toolbar sits above the selection, below it
  where there is no room, not at the finger. Other selectable texts,
  such as an error report or a code to read out, and Capture keep the
  system's menu; a card selects no text.
- **Undo and Redo lead the Note editor's bar** (obf-1051, C3a): first in
  its order, so they stay on the bar of a phone 360 wide, with Fat
  fingers too, greyed while there is nothing to undo or redo. They go
  step by step through everything changed since the editor opened: the
  text and the Sections' texts, a text History brought back or a
  Transcript or Photo Text taken over, the words a removed photo put into
  the text (obf-1084; the photo stays gone), a table's cells, the Lines (typed,
  added, deleted, checked, moved, in and out, a Shopping List's reappear
  time) and the badges (kind between Plain Note, Checklist and Shopping
  List, Importance, Area and Topic, text format, code language, Show on
  the Agenda, Show ticks, Hidden from AI). Typing is one step until a
  pause of a second, a new word after a space or a line break, or a turn
  from typing to deleting; a format of the bar and a table's row or
  column changed are a step each; a Line's words are one step, stored
  first when Undo is tapped while they are typed. A step goes back through the same
  calls that made it, the earlier value written as a new edit; what can
  no longer go back, such as a Line a sync took away, stays as it is.
  **"Revert all changes"**, on the bar after History, in ⋮ where the
  bar is full, asks once, "Revert all changes?" with
  Cancel and Revert, then takes every step back to the Note as it was
  opened; Redo brings them back one by one. A formatted text does not go
  back to plain, and a Tally or a Session not back to a Plain Note, so
  those changes are no step. The history ends with the editor.
- **The find bar's "Search all Notes"** (obf-1055), between ↓ and ✕,
  opens the search over every Note for its words on top, as a tap on a
  tag does, greyed while it holds none; back returns to the Note with
  its find bar.
- **The Amend box shows only when asked** (obf-1072, C15c): the Note
  editor has no "Add to Note" field or button of its own. An existing
  Note has **Add a part** (`playlist_add`) under Add on the editor's bar
  (obf-1073), for everyone who may Amend it, and so has a card's ⋮ ▸
  Add (obf-1014); it opens the box "Add a part" with its format bar,
  "What's new?" and Add. A Note
  being made, in the editor opened by the quick note's Open in the
  editor or a list's "+", has none; opened again later, it has. Its
  Spotlight is the editor's last tip.
- A screen reader reads both rows and the buttons by name, and the
  character the cursor passes.
- **On the phone a table in the field is its grid**, never its
  Markdown, edited in place (see "In the editor a table is edited as
  its grid"); a grid wider than the field moves sideways with a drag
  on it. For the text around it, it is one block: the cursor and a
  selection never end inside its lines, ◀ and ▶ go into its first or
  last cell, what is typed right before or after it goes on a line of
  its own, and deleting any of it deletes all of it, asking first while
  its cells hold words. While a cell is edited the bottom row is hidden,
  the cell's own field shows its words, and Show as table sits on the
  bar above the keyboard while the cursor is in a table shown as lines.
- **On the phone an image in the field is its photo** (obf-1183, ADR
  0060), never its Markdown, a block of its own as wide as the photo
  and never wider than the field; a photo the Note lacks or whose file
  is not here yet is a framed placeholder with the image's alt text, or
  "Photo not here yet". For the text around it, it is one block as a
  table is: the cursor and a selection never end inside its line, ◀ and
  ▶ pass it, the bottom row shows its sign, what is typed right before
  or after it goes on a line of its own, and deleting any of it deletes
  its line without asking, the photo staying beside the text. A tap or
  long press on it opens Open, Move up, Move down (greyed with nowhere
  to go) and Remove from the text at the finger, each a step of Undo;
  where the text is only read a tap opens the photo full screen. Image,
  last on the format bar and in ⋮ without room, opens at the finger the
  Note's photos beside its text, each by its thumbnail, then Take a
  photo and Pick a photo, which add to the Note as the editor's Photo
  and Gallery do; what is picked goes in at the cursor, on a line of
  its own, and a plain text becomes formatted. A placed photo shows in
  the text and not again under it, its Photo Text and buttons staying
  there; on a card's detailed view and in a text being read it stands
  in the text in the same way, its tap opening it full screen.
- **A table's ⋮ sits at its top right corner** (obf-1050), beside its
  header row on a card, in a text being read and on the editor's grid,
  and full screen above the table beside the bar that moves it sideways,
  Copy staying in the page's bar too. It takes its own tap, never the
  card's, the search card's or the table's, and opens at the finger.
  It offers Copy everywhere, the same as the full screen's; on the
  editor's grid also Move up and Move down, past the block of the text
  above or below, greyed with none there, and Delete table, asking once
  while its cells hold words. A block is a table, a code block, a
  heading, the items of a list one under the other, a quote's lines or
  a paragraph's; blank lines part them and stay where they are. A table
  that would stand right above a paragraph or another table, which would
  read as its rows, gets a blank line between. Each is a step of Undo.
- **A tap on a cell of the header row sorts a table being read** by its
  column (obf-1052), on a card, the search card's included, in a text
  being read and full screen where it is only read: ascending,
  descending, then as written, an arrow in that cell saying which, in the
  view only; the Note's text stays as written and the order is forgotten
  on leaving, a card's first 10 rows being the first in it. The tap is
  the header row's alone, never the card's, the search card's or the
  table's, which the rows under it keep. Full screen where the table is
  edited, a tap on a cell of the header row edits it, the column's letter
  offers under Show sorted ▸ Show sorted ascending, Show sorted
  descending and Show as written, and putting in, moving or deleting a
  row or column shows the rows as written again. On the editor's grid
  the column's letter offers under Sort rows ▸ Sort rows by this column
  and Sort rows by this column, descending, which rewrite the rows in the text, each a step of Undo, none when the
  rows already stand so.
- **A long press on a cell selects cells** (obf-1054), on the grid in
  the Note editor's field (not on the cell being edited, whose field
  selects its words), in a Section's text being read and full screen;
  never on a card, which selects no text. Dragging on without lifting
  the finger selects the rectangle from that cell to the one under it,
  in the rows as they show; a drag that does not start with a long
  press still moves a wide table sideways, and a tap still opens, sorts
  or edits. On lifting, the toolbar above the cells offers Copy, and
  Search with the words of one cell. Copy puts the cells on the
  clipboard as a table of their own, as the table's Copy does, the
  first row its header row, also a single cell. A tap, Copy, a scroll
  of the page or of the rows and the table moving sideways end the
  selection, the tap doing nothing else. A selection that starts
  outside a table runs through its cells as through the rest of the
  text and copies as text.
- **Covered text shows as a block of its words' width** on the phone
  (obf-1190, ADR 0062), on a card, in a text being read, in the
  preview and in the field, never its words; a screen reader reads
  "Covered text, double tap to show". Where it is read, a tap on the
  block shows the words and a second tap on them covers them again; in
  the field the words show while the cursor is in them, a tap putting
  it there, and the bottom row shows dots for covered words the cursor
  is not in. Each is covered again when the cursor leaves it, the field
  loses the focus, a page opens on top or the page is left, and when
  the app goes into the background. Where only a Note's words fit, such
  as an Agenda row, the home screen widget or a title, they read as
  "•••". Cover, last on the format bar and in ⋮ without room, covers
  the selection or the word at the cursor and takes it off in covered
  text; a table's cell has no Cover, and it is greyed on a table's line.

### Checklist and Shopping List Lines

- **In and out** sit on the bar above the keyboard, as the format bar
  does, and put the Line with the cursor under the Line above or back
  at the top.
- **A Checklist, Shopping List or Tally is one card** in the Note
  editor (obf-1071, C14): its name as the heading, then its Lines (of
  a Tally its setup, as before), in the card of the name and in no
  panel of its own, without the kind as a second heading. There is no
  Add Line button and no Add field (obf-1374): Return makes new Lines,
  and a tap under the Lines puts the cursor at the end of the last
  one.
- **Its description shows only after "Add a description"** (obf-1071),
  a small text button under the name where this Device may change the
  text and the description is empty: a tap opens its field, the cursor
  in it; left empty, the button comes back. A description that is there
  shows as before, folded to one line until a tap. A Session keeps its
  description field with its hint.

### The bar

- **One bar on every phone page, on one row where the title fits**
  (obf-1310). The back button, the title (with its picture, where it has
  one) and the buttons sit on one row while the title fits there on one
  line beside the buttons the bar shows, measured at the bar's width; a
  button counts as wide as it is (see below), one with words as wide as
  its words. Only where it does not fit, on a phone, the buttons keep
  their own row and the title goes on the line under them, on two lines
  rather than cut. The title never makes a button go into ⋮. On a wide
  screen the title always sits beside them, and so it does on a page
  with no button at all.
- **An action goes into ⋮ only when the bar is full.** A page lists its
  actions in a fixed order; the bar shows as many as fit at the width it
  has, the rest overflow into ⋮, from the end unless the page names
  those that go first (the Agenda, obf-1185), and ⋮ exists only when it
  holds something. ⋮ is last, only the activity icon after it
  (obf-1326). The Areas list has no ⋮ of its own
  (obf-1315): Rearrange is a button of its bar with two Areas or more
  while nothing is searched, Done in its place while rearranging;
  Running (obf-1306) and the Imports (obf-1314) are the Dashboard's.
  The Agenda has no ⋮ of its own (obf-1172): its 3 fit a phone 360 wide
  (obf-1185, obf-1276, obf-1304), with Fat fingers too. Only a bar too
  narrow for all of them folds into ⋮, All Routines first.
  Nothing adapts to use. Settings, Backups and
  Sync never go into ⋮; they stay on the Dashboard (obf-1276). A page
  gives such an action as a `BarAction`; the bar counts a button 48
  wide, 1.3 times with Fat fingers (#224); while the activity icon
  shows, a bar without 24 px to spare counts one button fewer
  (obf-1326).
- **A page with wide content turns with a button of its bar** (obf-1420):
  the PDF viewer always has it, a Note's page while a text of the Note, of
  a Section or read out of a file holds a table or code. "Turn sideways"
  lays the app on its side whatever way the phone is held, "Turn upright"
  brings it back; it never goes into ⋮. Once the page goes, or while
  another page lies over it, the app lies as the phone's setting has it.
  Other pages have no such button, and neither has a tablet. Phone:
  `PageTurn` in `page_turn.dart`, owned by the page's state.
- A destructive action has no special place: last in the order, on the
  bar when there is room; the offer to undo at the top is the guard, or
  for what goes for good its confirm dialog.
- An action in ⋮ shows its icon and its words, as it does on the bar.
- Labelled buttons (Save) and buttons that open a menu of their own
  never overflow.
- **A list's search bar scrolls with it** (#336, Q749): on the Areas
  list, an Area and a Topic the search field and its chips scroll away
  with the list and come back over it, the list staying still, once it
  is scrolled up a little; half shown, it snaps. While the field has the
  focus or a search it stays; otherwise no edge under the bar cuts the
  list. The bar sits on a band (#351, obf-1041), and the page's top bar
  takes the band's fill, the pattern's (marks') tone (obf-1081), set off from the
  page's ground in the light and the dark look, so top bar and band read
  as one header with one line under the band only; shown over the list,
  and with the list pulled down, the cards go under it. The pages whose
  search bar stands still over what they list, the Settings, File
  into…, Merge into…, Add to Note… and Link to…, set it on the same
  band, their top bar of its fill, with the line under it, so what
  scrolls goes under the line and no edge in the page's colour cuts it
  (obf-1088). Pages without a search bar keep their top bar in the
  ground's colour.

### The big screen

- **From 700 dp wide the phone app takes the desktop's layout**
  (obf-1148), on a tablet, an iPad, and a phone held sideways that wide:
  **the sidebar** on the left, 240 wide, with the Dashboard (obf-1276),
  the Agenda, Unsorted with
  its count as the desktop's, All Notes, Frogs, Areas, under it each
  Area with its Topics, then Tags and the Trash, marking the place
  shown; **the list** beside it, the phone's own pages, each as it is
  on the phone with the room left of the window. Below 700 dp nothing
  of it shows and the phone's layout stands as above. It replaces
  the swipe between the Dashboard, the Agenda and the Areas list: the
  three pages do not swipe, and the sidebar's Dashboard, Agenda and
  Areas move between them.
- **A tap in the sidebar shows its place anew**: the pages over the
  Dashboard, the Agenda or the Areas list close, as the desktop's sidebar shows a
  place. Areas shows the Areas list, with its search, row of tags,
  Rearrange (obf-1315) and "+"; an Area and a Topic open over the Areas list, a Topic over
  its Area, so back leads up the levels as on the phone; Tags opens the
  tag tree, and a tag tapped there the Areas list searching for it. The
  sidebar stays put while the list's pages come and go beside it. Pages
  that are no place (Settings, Capture, the Routine editor and the like)
  cover the window as on the phone.
- **A closed locked Area lists no Topics in the sidebar**, its padlock
  at the end of its row; a tap asks for the PIN first, as its row in the
  Areas list does. While the App Lock is locked the sidebar is hidden
  with the Agenda.
- **A Note opens as a dialog over the list and the sidebar**, as the
  desktop's Note dialog: at most 840 wide, 32 from the window's edges,
  8 from the sides of a window under 700 wide and from the top and
  bottom of one under 600 high, so a phone held sideways keeps room
  over its keyboard.
  Back, its bar's arrow and a tap beside it leave it, keeping what was
  typed. The editor in it is the phone's.
- **Turning the screen across 700 dp keeps the place shown**: the same
  pages stay, the sidebar comes or goes beside them, and a Note open
  stays open with what was typed, as a dialog or as the page it opened
  as.

### Settings

- **Settings is a short page of groups** (obf-1284, Q12, Q21), as
  Android's own Settings are: under the search and the intro line one
  card with a row per group, its icon, its name and its sections' names
  under it, a tap opening the group's page, which has the arrow back and
  no search of its own. The groups and their sections, in this order:
  Look (Look, Units); Agenda and alarms (Agenda, Alarms, Nudges);
  Capture (Capture, Quick note, Typing; Passwords and passkeys stay
  under Capture, being the phone's autofill service); Privacy (Privacy,
  History); Other features (Ask, its switch alone); Help (Tips,
  Complexity, Send feedback). A group with no section on this Device has
  no row. Settings configures the app, not the features: a setting of
  one feature sits on it (obf-1285), Ask's provider behind the Ask
  page's ⚙, Code languages under the text format dialog's Language, the
  Calendar page on the Month calendar's bar, Categories and Payee rules
  on the Finances page (obf-1283). An app link to a
  section opens its group's page over the first page, at the section.
- **Every Settings section is a card with its title on top** (obf-1085,
  C28): on the phone and the desktop each section's rows sit on one
  card under its title, Look, Units and Complexity included; a search
  shows the card with only its matching rows.
- **Date format follows the region by default** (obf-1328, obf-1377),
  in Look, a setting of the person on all of their own Devices. Its
  choices: "As the phone's region: <date>", the default, naming 15
  December 2026 as the region the phone reports writes it, by CLDR's
  short date of the region's likely language: 12/15/2026 where it writes
  the month first (the US), 2026-12-15 where the year first (Canada,
  Sweden, Japan), 15.12.2026 where the day first with dots (Germany,
  Switzerland, Poland), 15/12/2026 where the day first with slashes
  (Britain, France, India; ADR 0094); where the language writes the same
  form its own stays ("2.3.2026" in German in Germany; German in France
  writes 15/12/2026); in any other region, or without one, the
  language's form; then 15.12.2026; 15/12/2026; 2026-12-15; 12/15/2026.
  "As the language", the default before, reads as the region's; a choice
  made stays.
- **The First day of the week sits under Date format** (obf-1376), in
  Look, like it a setting of the person on all of their own Devices.
  Its choices: "As the phone's region: <day>", the default, naming the
  first day of the region the phone reports as CLDR's week data has it
  (Sunday in the US, Saturday in Egypt, Monday in Germany and most
  regions), the language's without a region; Monday; Sunday; Saturday.
  Every week counted starts on it: a Check field's "This week", a
  Routine's Adherence, a Session's weeks and the Month calendar's grid.
- **The phone's Tips card** (obf-1060, C3): the switch "Show tips", on
  by default and kept on this Device, and "Show tips again" under it.
  Off, no screen shows a Spotlight, a new one neither, and none is
  counted as shown; "No more tips" on every tip's card turns it off at
  once. "Show tips again" brings every tip back and turns the switch on.
- **The phone's Imports are actions, not settings** (obf-1096): a
  folder, Google Keep and, where a file can be picked, passwords
  (obf-1199) sit on the page the Dashboard's Imports opens (obf-1314), each
  a row that shows its running Import and opens its page again. Settings has no Import section; a search there for the Imports
  shows the line "The button Imports is on the Dashboard", which opens
  the page of the Imports. The desktop keeps File ▸ Import….
- **The Mailbox is set up beside the Imports and in its Area** (obf-1323,
  ADR 0089): on the phone Mail on the Imports' card, on the desktop Mail…
  in File ▸ Import…, and Mailbox… in the ⋮ of the Area "Mail" open one
  place with the server, the port (993), the
  username and the password, Save, Fetch now and Remove the Mailbox…. The
  password field starts empty and never shows the one kept, only that
  one is; left empty, Save keeps it. Fetch now saves what was typed
  first. Under them, in words, how the last fetch went or why it could
  not run, nothing announced. A fetch on opening the app or in the
  background skips quietly without a Mailbox; while one runs the ring
  turns and the page Running lists it with Abort, never Pause, and no
  second one starts.
- **An Import of a source imported before asks once** (obf-1078):
  after the folder or the Keep export is picked and listed, and before
  any of its files is read, when an earlier Import of the same picked
  location made Notes of any of its paths, the phone asks "Fill in the
  Import of <date> into <Area>?", Fill in and Import as new stacked
  full width, Cancel below, which writes nothing and closes the
  Import's page. Fill in adds only the items whose path that Import
  never made into its Area, and its page and announcement say how many
  went in and how many were imported before; with none missing, "Nothing
  new: 340 already imported", without Open the Area. Import as new, as a
  first Import, makes a new Area with every item. A name alone never
  matches. On the iPhone the pickers hand no stable location yet, so
  the question does not come there and a second Import makes a new Area.
- **An Import of passwords offers its Area for passwords** (obf-1199):
  "Import passwords" picks one file with the system's file picker (the
  first, when several are picked), and each row of a CSV export of
  Chrome, Google Password Manager, Apple Passwords, Firefox, Bitwarden
  or KeePass becomes a Login in the new Area "From <file name>"; the
  picker's copy is deleted once read. The top says "Import finished.",
  behind the tap how many Notes went in and how many rows were skipped
  and why, never a value; a file that is no such export says "This file
  is no password export." and makes no Area. Once it ended, and the App
  Lock no longer stands in front, a dialog asks "Lock this Area and hide
  it from AI?" with Not now and "Lock and hide", which gives the Area
  the key icon, hides it from AI and, with a PIN, locks it, left open
  until the Agenda shows or the app locks, and the top says so; without
  one a dialog says it is not locked and how to lock it.
- **A search field sits at the top of Settings** (#282), under the bar,
  staying there while the page scrolls, on the band of the list pages'
  search bar (obf-1088); nothing focuses it on opening.
  It filters to the settings whose label or detail line holds every
  word typed, in any case, in the app's language, a setting without a
  label of its own by the names of its options; a heading that matches
  finds its section whole. The search stays on the first page and
  searches every group (obf-1284): in place of the groups' rows it
  lists each setting found as a hit, its label (a setting drawn as one
  piece or without a label by its heading or options) and under it
  where it is, "Group ▸ Section", a tap opening the group's page at that
  section; back, the search is still there.
  The intro line goes while a search runs, and a search that finds
  nothing says so in the page ("No setting matches “…”."), not at the
  top. ✕ in the field, or emptying it, shows the groups again. The line
  that leads to the Imports shows among the hits as before.

### Alarms and notifications

- A Nudge is a normal notification with the same snooze choices; tapping
  it opens the Nudge screen with the three oldest Unsorted cards and
  "+x".
- **A tap on an Occurrence's notification, its ring's or its
  Heads-up's, opens the Agenda with that Occurrence marked** (obf-1039,
  Q39–Q41), from whatever page the app showed, the Areas list too,
  within 500 ms, whether the app was running, in the background or not
  started; Capture and the full-screen alarm stay on top of it, nothing
  typed lost. The Agenda scrolls the row into view, a fifth down from
  the top or a little lower so nothing is cut by the bar, and marks it
  on the find bar's tint in a ring of its colour (tertiary) until the
  app goes out of sight or another tap marks another; Done is its box, Snooze and Not today are in its ⋮. One
  today's rows do not hold is marked where the Agenda lists it: in the
  Missed Summary, as far as its card shows, or on a coming day. One the
  Agenda lists nowhere opens the Agenda with "Already done" or
  "Skipped" at the top when it was Done or skipped meanwhile, and with
  nothing said otherwise. A Masked row is marked as it shows, asking
  for no PIN. Behind the App Lock it is marked after the unlock. A
  Routine or Note gone or in the trash shows the Agenda alone.
- **Every notification tap goes into a trace of its own** (obf-1039):
  the kind ("occurrence", "headsUp", "ring", "nudge", "changes",
  "catchUp"), the Routine's id and the Occurrence's key where it has
  them, whether the app was running, in the background or started by it
  ("unknown" on the iPhone), when, and where the app took it; never a
  Note's text. It keeps the last 10 taps in a file beside the crash
  report, and Send feedback sends it along under "The last notification
  taps", ticked at first while there are any, greyed while there are
  none, as the desktop's clicks.
- **On Android an Occurrence's notification has three buttons** (#269,
  Q650): Done · Snooze · Not today, as Android shows no more. Snooze
  replaces them in place with 10 min, 30 min and 1 h, and Not today with
  Skip and Tomorrow, under "Skip it, or tomorrow at the same time?";
  Tomorrow only for an Occurrence of today or later.
- An Occurrence from a locked Area whose Area is set to Masked never
  shows its title in a notification or on the Agenda, and stays
  checkable.
- **On the iPhone** (#238) the alarm laws differ where iOS decides:
  - There is no full-screen alarm page. An escalated Occurrence rings
    as an AlarmKit alarm, through silent mode and Focus, and AlarmKit's
    own alarm screen replaces the page: its Stop answers Done, and its
    one Snooze waits 10 min, as there is room for one only. Without the
    Alarms permission it comes as a time-sensitive notification.
  - An Occurrence's notification is time-sensitive, in the Quiet Hours
    a normal one without sound (obf-1045), and offers Done, the
    three snoozes ("Snooze 10 min", "Snooze 30 min", "Snooze 1 h"),
    Skip and Tomorrow at once, not Snooze and Not today and then their
    choices (#269); a Re-nag after midnight of an earlier day's
    Occurrence offers no Tomorrow. Each Re-nag is a notification of its
    own in the Occurrence's group.
  - The setup asks for Notifications and Alarms only; exact and
    full-screen alarms do not exist there.
  - iOS rings only what was handed to it beforehand, at most 64 rings
    ahead; every plan, tap and answer hands over the next 64. There is
    no Catch-up Notification; the Missed Summary shows what was Missed
    when the app opens.

## Desktop

### The window

- The desktop window is a classic desktop window (#145): **the menu
  bar** on top (File, Edit, View, AI, Sync, Help); **the
  sidebar** on the left with the Dashboard (obf-1276), where the window
  opens, the Agenda, the
  Month calendar (obf-1167),
  Unsorted, All Notes, Frogs, the
  Areas with their Topics and the Trash, marking the place shown (the
  tag tree opens from All Notes, obf-1074); **the list** in
  the middle. **A Note opens as a dialog over the window** (#146), one at
  a time, over the list and the sidebar but not the menu bar, which
  stays at hand for it; closing it keeps what was typed: its cross, Esc,
  Alt+Left, the mouse's back button and a click beside it. The Routine
  editor, a Tally's pages and the New Tally page open as dialogs over
  the dialog or the list they were opened from. **A click beside one of
  these dialogs saves as leaving does** (#275): it, Esc, Alt+Left and
  the mouse's back button save the Routine editor, a Tally entry, the
  New Tally page and the Session pages once something changed, and ask
  "Discard changes?" only about a change that can't be saved; Cancel
  leaves without saving.
- **"Met with someone…" sits on the New Tally page from "+"**
  (obf-1203), a text button under Save and Cancel while no field is
  typed: a click turns the page into one that asks only the person's
  name, titled "Who did you meet?", without a field row; a name already
  typed stays as the person's, and "New Tally" in the button's place
  turns the page back, the name kept. Save, or leaving as Save does, makes "Met
  with Anna" with one Check field "Met" where the page files; Cancel
  makes nothing. The page from a Session's "New Tally" does not offer
  it. Under each Check field, on the detailed card above its chart, on
  the compact card under its total and under the field's row in the
  Note dialog's setup, "Last: 3 days ago" ("Last: today", "Last:
  yesterday", "Not yet") and "This week 1 · this month 2 · this year
  3", of the entries the card counts. A Person's detailed card shows,
  under its own rows, each Tally related to it by "Met", under the
  Tally's name, as the Tally's own detailed card (obf-1353): "Add
  entry", a chart per field and its entries, the latest five and the
  older folded, its buttons taking their own clicks.
- **A Note can open in a window of its own** (#287): "Open in its own
  window" beside the Note dialog's cross and in a card's ⋮ and
  right-click menu opens it beside the main window, which stays usable,
  for reading and editing as the dialog does. Several can be open, one
  window per Note: opening it again brings its window forward, and the
  Note dialog does not open a Note that has one. What is typed there is
  kept as in the dialog; its cross saves as closing the dialog does, and
  the Undo slot is the main window's, while its bar has the dialog's
  Undo, Redo and ⋮ for its own Note's steps (obf-1051). A Note going to the trash, deleted
  or merged, here or on another Device, closes its window. The Note
  windows close, saved, as the main window closes or hides into the
  tray. **Each has "Keep on top" above the Note**, off as it opens and
  kept while it is open: the window stays above all others. On Wayland,
  which lets no app ask for that, it is greyed with the reason under
  it. The last Note window closed gives the next one its size, a setting
  of the Device (ADR 0008), never a maximized one's. **A Note window is
  maximized as the system's windows are** (#322), by its title bar.
- **A Note window has a reading view** (#322, obf-1015, Q725): "Reading
  view" at the end of the window's bar, and F9, which also works while
  typing, show the Note to read: its text as it reads (a Note of a kind
  its name as a heading over its description, a Checklist's or Shopping
  List's Lines under them, the struck ones last), its photos, and each
  Section's text under a tear line with its photos. It has no badge,
  field, button, capture line or Keep on top, but Back, Next and Whole
  Note under a long Note's text (obf-1240); the button stays, pressed,
  as the way back. Recordings, files, Transcripts, Photo Texts, the Due
  lines and a Tally's or Session's content stay in the Note to edit. Boxes
  and Lines tick as on a card; tags, links, tables and photos open as
  there. What was typed is saved as it opens. It lies on one card
  (`embossed`) that runs from the window's left border to its right
  (obf-1176), so the window's size sets how wide the text reads; a table
  takes the card's width. The editor's text lies on a card too. The wheel, Page Up
  and Page Down, Home and End scroll it, and Space and Shift+Space, Up and
  Down while no widget has the keyboard (a Line ticked by keyboard keeps
  Space for itself). Esc, Alt+Left, the mouse's back button, F9 and the
  button lead back, after closing a menu, photo, table or dialog that lies
  over it. It opens off in every new window and stays as switched while
  the window is open; nothing is stored, so the AI port has nothing to
  read or set. Its texts select and copy as a text only read in the
  Note dialog does (obf-1175).
- **A Markdown file opens in a viewer of its own** (obf-1056, Q1–Q7):
  from the command line (`oldbrainfix notes.md more.md`, several at
  once, into the running app, no second app), from "Open with" for `.md`
  and `.markdown` files on Linux, Windows and macOS, offered but never
  made their default, and from File ▸ Open ▸ Markdown file…. A second
  start hands its files, like a capture and `oldbrainfix open`, to the
  running app over a local socket on Linux and macOS and over a named
  pipe on Windows that only the user may open, a pipe run by another
  user being handed nothing; the Finder hands them over as the open
  documents Apple Event (Q12). It is a window beside the main one, one per file, drawn as the reading view
  draws a Note, though in a column in the middle at most 35 sizes of its
  text wide (about 70 characters, `md_view::measure`): all of CommonMark with GitHub's tables (as obf-1048 draws
  them), task lists, strike-through and footnotes, six heading levels,
  the front matter as a small table of properties at the top, Obsidian's
  callouts and highlights. Nothing goes into the store or syncs, so the
  AI port has nothing to read or set; it shows the file again as it
  changes on disk. `[[Name]]`, `[[Name|label]]` and `[[Name#Heading]]`
  open Name.md in the same window at that heading, found in the nearest
  folder above holding `.obsidian`, else the file's own, and their
  folders; a name not found is dimmed, and nothing outside that folder is
  read. Back and forward (the arrows at the top, Alt+Left and Alt+Right,
  the mouse's back and forward buttons) go through the files it showed.
  It has the find bar (Ctrl+F), selection with the right-click's Copy and
  Find, Ctrl+Plus and Ctrl+Minus for the text size, and in ⋮ Find,
  Open in another app and Import as Note…, which also stands in its
  bar: it imports by the Import rules and, when the file links to others,
  asks first "Also import the N files it links to?"; imported together,
  their links become App links to each other's Notes, their pictures
  photos. While an Import runs, the bar says so in its place. What the
  Import made is announced at the top of the main window. The viewer
  asks for no folder; its links are found where the file lies
  (obf-1151).
- **Unsorted says how many Notes it holds in the sidebar** ("Unsorted
  7", #279), as the one list that asks to be emptied; no other row of
  the sidebar shows a count, and an empty Unsorted shows none. The
  Dashboard's buttons have their counts (obf-1276). **An Area with Topics
  folds and unfolds them with the chevron at the end of its row**
  (#279), a click on it selecting nothing; this Device keeps each fold
  (ADR 0008), as lists keep theirs, Areas starting unfolded. A folded
  Area still shows the Topic shown under it, marked.
- **The Dashboard is the sidebar's first row** (obf-1276), a
  `widgets_outlined` icon and "Dashboard", and the place the window
  opens on: its heading, the Quick section and the Favourites (below),
  then "Go to" and the buttons of the phone's Dashboard, in the phone's
  order (see Phone ▸ Navigation, "The Dashboard is the start page";
  obf-1299), drawn in columns as wide as the list allows. Agenda shows the Agenda; Areas
  shows All Notes, the desktop's Areas being its sidebar; People the
  People page (obf-1280): the list's band, its search finding Persons
  only, with **All** in place of the person filter, then New Person and
  Import a vCard file in the band's framed look, then every Person as a
  compact card, by name, without the view switch; two or more selected
  add **Export people as vCard** to the selection bar, the desktop's way
  to a phone (`Selection::People`, `people_actions` in `app.rs`); no
  sidebar row leads there. **Join two Persons** (obf-1281) stands after
  New Person and joins the two cards selected, as the phone's: with not
  exactly two the notice says to select two with Ctrl+click; the Join
  page is a dialog with the phone's parts, Cancel and the filled Join,
  which Ctrl+Enter also runs; Ctrl+Z undoes the Join
  (`join_persons.rs`, `Undo::Join`); Finances the Finances page (obf-1283, see
  Phone ▸ Navigation, "The Finances page"): the band with **All**, the
  This month card, Import statement, Categories, Payee rules and New
  Account in the band's framed look, Categories and Payee rules each
  opening its own Page dialog, then every Account as a compact card
  with its balance, by name (`Selection::Finances`, `finances_top` in
  `app.rs`); Grooming shows Grooming; Imports opens File ▸
  Import…'s dialog; Settings and Profile open their dialogs (Profile
  a button here, the phone's at the right end of its bar, obf-1307); Ask, while
  the AI is on, opens the Ask panel. Over them, on top under the
  heading, under "Quick", the Quick section (obf-1277) in the same
  columns: **Text** opens the quick
  note dialog; **File** the system's file dialog, whose files wait in
  the quick note as dropped ones do; **Editor** the Note dialog on an
  empty Unsorted Note, as Unsorted's "Editor" does; **Reminder** the
  editor of a new Reminder. The phone's Voice, Photo, Gallery and Paste
  have no button here: a recording and a paste go onto a Note in its
  dialog, a picture comes from a file, and there is no camera (see
  "What the desktop does not have"). The Agenda has no "+". After a
  capture the window stays where it was, as after the quick note. Under
  the Quick section the Favourites (obf-1278, see "The Dashboard lists
  the Favourites"), and under them, under the starred Notes' cards too,
  "Go to" and its buttons (obf-1299). Its counts are those of the phone,
  read on a thread of their own with the Agenda's opener while it
  shows, once for each mark of the log, the window's first frame waiting
  for none.
- **The Dashboard lists the Favourites** (obf-1208, obf-1278): under
  the Quick section, under the heading "Favourites", what the user
  starred in the groups Areas, Topics and Notes, a group with none left
  out. An Area's and a Topic's row are drawn as in the sidebar, a Topic
  named with its Area ("Household / Repairs"); a click shows the place,
  a right-click offers Remove from Favourites. The Notes are compact
  cards, newest capture first, with their menu and the selection by
  click, no view button; no band, so no search, no person filter, no
  "+" and no selection bar, and the list's keys (Up, Down, Ctrl+A,
  Delete, 1 to 3) rest there. With nothing starred it says "Star Areas,
  Topics and Notes to find them here." It reads only what is starred,
  read again as a star changes; a Note in the trash or merged is left
  out, its star kept. The desktop has no Area Locks, so nothing else is
  left out. View ▸ Go to ▸ Favourites still shows them as a place of
  their own, under the arrows and the path, the Notes there as in every
  list with the view button. The sidebar has no row of Favourites and
  none of Grooming (obf-1278).
- **Grooming** (obf-1209, ADR 0067), shown by its button on the
  Dashboard (obf-1276), a broom (`cleaning_services_outlined`, as the
  phone's) and "Grooming", no count. It searches only once it shows: on a thread of its own with
  the Import's connection to the database, the window usable meanwhile,
  under its heading a spinner and "Searching…"; leaving the place stops
  the search and forgets what it found, and coming back searches anew.
  Each group is a card: what Do it does ("Keep the one in Household and
  move 1 to the Trash", "Move 3 empty Notes to the Trash", "From Notes:
  120 Notes since 3 Nov. Do it opens the Area to file them.", and for
  older versions and Notes of one subject (obf-1210) what is merged and
  why in brackets: "Merge 1 older version into the newest one (one is
  named as a copy of another)" or "(one holds at least 80 % of the lines
  of another)", "Merge 2 Notes about the same subject into the newest
  one (same title)", "(same tags)" or "(many rare words in common)"; a
  Login is never merged (obf-1216); the desktop has no Area
  Locks, so the one kept is the newest),
  its Notes as rows (the Area's icon in its colour, the first line,
  "Empty Note" for one without any, and under it the place, the day
  captured and "Kept" on the one a group of duplicates keeps or a merge
  takes the others into; a click opens the Note dialog), then Later
  (text with icon) and Do it (outlined). Later hides the group until the
  place shows again. Do it on duplicates or junk moves the Notes to the
  Trash and says at the top how many ("2 Notes moved to the Trash.",
  "Nothing was moved: these Notes changed since the search."); on older
  versions or one subject it merges them into the one kept as Merge
  into… does, each becoming a Section of it, and says so at the top ("2
  Notes merged into “Garden plan”.", "Nothing was merged: these Notes
  changed since the search."); Ctrl+Z brings them back or undoes the
  Merge and takes that line away; on an import Area it shows the Area
  and moves nothing. Two Areas, or two Topics of one Area, of one name
  (obf-1221, ADR 0067) come last, as on the phone: "Two Areas named
  Garden", what the first and the second each hold, Do it (merges the
  second into the first, no notice, no Undo), Turn round (never when
  the first is the app's own Area) and Rename the second; two that may
  not be merged say so and offer only Rename. Persons that are one
  (obf-1282), Same Person ticked at the top, say what Do it does ("Join
  the second Person into the first: same name, and a phone number or
  email address in common or none at all") over the Persons as rows, the
  one kept first; Do it opens the Join dialog (obf-1281), joining at once
  where no field differs, Ctrl+Z undoing it, and after each Join the
  group shows the rest, gone once one is left; Cancel leaves it as it
  was. With
  nothing found the place says "Nothing to tidy up."; with the rest put
  off by Later, "Nothing else for now. What you put off with Later shows
  again when you next open Grooming."; a search that broke off says so,
  never that nothing was found. Not in a Legacy space's window.
- **Tags under All Notes' search** (obf-1074): the desktop's Areas
  list is its sidebar, which has no search; All Notes' search, over
  every Note as the Areas list's on the phone, has the row of tags. While
  its field is empty, one row right under it in the band shows the most
  used tags as on the phone (see Phone ▸ Navigation, "Tags under the
  Areas list's search"), at most twelve, and ends in "All tags…", there
  also without a tag; a click on a tag searches All Notes for it, and
  each reads "Search for" its tag to a screen reader. A row wider than
  the band leaves out the least used tags, never "All tags…". Its tags
  are read on a thread of their own while All Notes shows, once for each
  change, never per frame. The sidebar lists no tags.
- **"All tags…" opens the tag tree in the list** (#267): every
  tag by its levels as on the phone (see Phone ▸ Navigation, "The tag
  tree"), each level's arrow unfolding the levels below, kept while the
  app runs; a click on a tag shows All Notes searching for it. Typing
  `#` into a list's search (not the Trash's) shows the tags starting
  with what is typed as buttons under the field, at most twelve, the one
  typed exactly left out; a click fills it in. The desktop has no Area
  Locks, so nothing is left out. **An Area Hidden from AI has a shield
  at the end of its row**, before the chevron, and so has each card
  hidden in its top row, beside the view button; both name it to a screen reader
  and in a tooltip.
- **The window keeps its geometry on each computer** (#278): its size
  and position, whether it is maximized, the sidebar's width and the
  Note dialog's size are settings of the Device (ADR 0008) and come
  back at the next start; a position on no monitor any more opens the
  window centred. The Note dialog is resized by its edges and corners,
  staying centred.
- **On the desktop nothing floats over a list** (#158); every list ends
  with the same room after its last card, so that card scrolls fully
  into view.
- **On the desktop "+" sits at the end of the list's heading** (#146, #161),
  in a list of Notes last in its band's second row (obf-1064) as "+ New Note" in a button's frame (obf-1067), and opens a menu of the same kinds, Note first, each with its icon and
  words. The Agenda has none since obf-1277; Unsorted's "+ New Note" opens a small menu
  (obf-1141): "Quick note" first, which opens the quick note, then
  "Editor" with the editor's pencil, which opens the Note dialog on an
  empty Unsorted Note nudged in 1 h, as the quick note's Open in the
  editor keeps it, its text taking the keyboard, without "Add a part";
  left empty, the Note is not kept.
  An Area's or a Topic's "Note" opens the Note dialog on a new Note
  filed there, its text taking the keyboard, without "Add a part"; left
  empty, the Note is not kept (obf-1140). The
  pages open as dialogs over the window; the desktop's Session page is
  the Routine editor's, its name first, the count, rule and schedule as
  its panels.
- **Back and forward go through the places the list showed**, as a
  browser does: the arrows at the top of the list, Alt+Left and
  Alt+Right, and the mouse's back and forward buttons; the keys rest
  while text is being typed. Showing a new place forgets what lay
  ahead. **Back and forward show each place as it was left** (#278):
  its search, its person filter and how far its list was scrolled; a
  place shown anew starts with none and at the top. Over a dialog, back leads to the dialog it was opened from, or
  closes it; over a photo or table full screen, it closes that. They
  take the place of the phone's swipes.
- **The path beside the arrows leads up the levels**, such as "Areas ›
  Household › Repairs"; a click on a level shows it, "Areas" leading to
  All Notes.
- **A list of Notes has one header band** (obf-1064, C7, as the phone's
  band, obf-1041): All Notes, Unsorted, an Area, a Topic and the Trash
  start with one band on the search band's fill with its line under it
  (`theme::search_band`), the cards scrolling under the line. Its first
  row holds back, forward and the path, the place shown last and large
  as the list's title; its second the search field, then the view
  switch, "Show Notes by…" and "+", in an Area or a Topic ⋮ last
  (obf-1065, C8, see Menu bar and keys), all at one height, the Trash's
  the field and "Empty the trash now" (obf-1095). The view switch and "+" are icon and word in the frame
  "Show Notes by…" has, "View" and "New Note" (obf-1067); to a screen
  reader and in its tooltip the switch says what a click does, and
  "+" with a menu says "Add here". The search field is as tall as those buttons, its text
  a card's text's size, the magnifier inside it at its left and ✕ to
  clear it inside at its right while something is typed (obf-1063).
  A person the filter keeps is a chip with ✕ in the second row, after
  "Show Notes by…", a click taking them out; there is no row
  "Only Notes by". Too narrow for them beside the field, the buttons go
  to the line under it. The band, its words, icons and heights, grows
  with Text size (`BandSizes` in `app.rs`); for the band this replaces
  Both apps ▸ Look, "The text has a size of its own", where bars and
  headings keep their size. The other places keep their arrows and
  path over their own heading.
- **"Empty the trash now" asks once with the counts** (obf-1095): it is
  greyed while nothing in the trash can be deleted, counted beside the
  window whenever the log changed while the Trash shows, and while the
  trash is being emptied. Its question names what goes, "Delete 128
  Notes and 4 Routines for good?", a count of none left out, with
  "They can't come back.", Cancel and **Delete for good** on the error
  colour. The trash is then emptied beside the window, the line under
  the menu bar and the page Running showing it; the Trash shows what
  is left once it is done, and a failure is announced at the top.
- **"New Note" stays whatever filter is on** (obf-1070, C13): in All
  Notes, Unsorted, an Area and a Topic, "Show Notes by…" never hides
  it. A Note the filter hides is made and opened as usual: the quick
  note saves it, a Checklist or Shopping List opens in the Note dialog.
  Back in the main window's list, not over a dialog, the top says
  "Made, hidden by the filter" with the button "Show"; a click on it or
  on the words clears the list's person filter. It shows before every
  other announcement and goes by itself 10 seconds after it first
  showed, or once the list shows another place or its filter changes.
  With "Me" in the filter nothing is said, nor for a Note the quick
  note's choices filed elsewhere, which this list would not show.
- **"Backup restored." says what came back** (obf-1169): behind the
  click, the settings, the folders and the paired Devices, each only
  when it did; the desktop needs no folder step, its folders are paths.
- **A restored Backup's speech model is offered at the top** (obf-1098):
  once "Backup restored." is clicked away, in the main window, the top
  says the speech model used before is not on this computer yet, with
  **Download**, or **Use a file of my own** for a model taken from a
  file, and **Not now**. A click on the words or the first button
  fetches it; the line hides while the model is fetched and goes once
  that model is in use, so a failed download offers it again. The file
  dialog left without a file keeps it; Not now drops it for good. A
  model the Backup names that is in use here already is not offered.
- **The Agenda's bar on the desktop holds All Routines and Reminders**
  (draft, #196; obf-1279) at its right, beside the heading: no
  Calendar, no Profile picture, no New Routine and no New Session; the
  sidebar and the menu bar lead to the rest. Under the bar stands the
  Agenda's row of buttons (see Both apps ▸ Agenda): New Reminder, New
  Routine, New Session (only in Advanced, #246) and Quiet today, in
  the framed look of a list band's buttons, wrapping inside the window
  where it is narrow, as with Bigger text and icons in the smallest
  window.
- **Quiet today is the last of the desktop Agenda's buttons, no ⋮**
  (obf-1066, obf-1279), in place of Both apps' ⋮ for it: its bell and
  words. While today is quiet it reads **End quiet day** in the same
  place, its left edge and the buttons before it where they were, and
  ends it as End on the line "Quiet day until midnight" does; the line
  stays on top.

### Menu bar and keys

- **The menu bar holds what belongs to the window** (obf-1065, C8):
  File, Edit, View, AI, Sync and Help. It has no Area and no Note menu;
  an Area's or a Topic's actions are in the ⋮ of its list's band, a
  Note's in its card's ⋮ and right-click and in the Note dialog (its
  badges, its buttons and its bar's ⋮, which holds History). Its menus
  keep to seven entries (#321, obf-1014): **File** holds New Note
  (Ctrl+N; the quick note, while an Area or a Topic is shown the Note
  dialog on a new Note filed there, obf-1140), Quick note, Import…, Open ▸ (Markdown file…, Pack…, AXT file…
  (obf-1146), A Backup…), Export as vault… and Quit; **Edit** Undo, Cut, Copy, Paste,
  Find in Note (Ctrl+F) where it opens the Note's find bar, else Search,
  and Settings…; **View** Go to ▸ (Dashboard, Favourites, Agenda, Unsorted, All Notes, Frogs,
  All Routines and Reminders, the one shown marked), Running, Detailed
  views, Compact views, Theme ▸ and Text size ▸. Attach a file… and
  Save as Markdown… are the Note dialog's, under Add and Share. The
  tray's menu has Open Old Brain Fix, Quick note, which opens the
  capture popup, and Quit.
- **Every menu entry acts on what it names and closes its menu**, also
  when picked by keyboard or screen reader. The keys (Ctrl+N, Ctrl+F,
  Ctrl+M for File into…, Ctrl+Shift+M for Merge into…, Ctrl+,; Cmd on
  macOS) stand beside the menu bar's entries where it has them and work
  without any entry, while typing, over the Note dialog too, not while
  another dialog is open; Ctrl+M and Ctrl+Shift+M act on the Note in the
  Note dialog, else on the cards selected in the list (#148, #273), and
  Delete and 1 to 3 on the cards selected (#274). Ctrl+F searches the list shown where it has a search field
  (All Notes, Unsorted, an Area, a Topic, the Trash, whose search also
  finds its Routines, Reminders and Frogs by their Note), else All
  Notes'; over the Note dialog and in a Note's own window it opens the
  Note's find bar (obf-1047), and Ctrl+H (Cmd+Option+F on macOS) opens it
  with its replace row where the Note is edited (obf-1180); over the
  Settings dialog it searches the Settings (#282). Ctrl+J opens Ask…
  while the AI is on (obf-1188), and in the editor of a Note's text
  Ctrl+K is the format bar's Link, as Ctrl+B, Ctrl+I and Ctrl+U are
  its bold, italic and underline. On the desktop the menu bar leads to Settings, Backups and
  Sync, as the Dashboard's Settings and Profile do (obf-1276), and only
  Help ▸ About Old Brain Fix to About, which the Settings do not show (#325, Q728).
- **View ▸ Text size** (#326, obf-1019): Normal, Larger and Largest,
  then Larger text (Ctrl+Plus, Ctrl+= too) and Smaller text
  (Ctrl+Minus), each greyed at its end; the keys work as the menu bar's
  others do, and egui's own zoom keys are off (Both apps ▸ Look).
- **View ▸ Running and a click on the activity icon at the right end of
  the menu bar open the page Running** (obf-1078, C21, obf-1326): never greyed, a Page dialog as the
  Settings, listing each job beside the window (a sync with a Device, an
  Import, the Transcripts, Photo Texts and Attachment Texts being read,
  the speech model's download, an Area being deleted, the trash being
  emptied, a Pack being
  opened, an AXT file being read (obf-1146), the Agenda's first read) with what it does, how far it is when
  known ("120 of 340 Notes"), "Since 14:32", and Abort, which stops it at
  its next safe point and reads "Stopping…" until then; with none, "Nothing
  runs in the background." An Import stops before its next Note and keeps
  the Notes it made; the page says "Stopped: 120 of 340 imported" and the
  top "Import stopped.", what it made behind the click. Deleting an Area
  stops before its next Note, the Area staying with the Notes not moved.
  A sync round or answer, a Transcript or a Photo Text under way is not
  cut and ends first; then the automatic syncs pause (a paired Device
  asking is told to come back later) until Sync now, or the other
  recordings, photos and files wait, until Go on on the page or the next
  start. The Agenda's first read has no Abort, nor has emptying the
  trash, which deletes all of it at once or nothing. What Abort stopped stays
  listed under "Stopped" while the app runs, the newest first, at most
  ten. The line takes the click a little above and below itself, never on
  the menus.
- **Attach a file…** (#267) picks files of any kind and does with them
  what a drop does (see Capture): under Add in the Note dialog onto its
  Note, in a card's Add ▸ onto the card's Note (obf-1014).
- **An Area's menu is the same in the sidebar and the band** (#279,
  obf-1065, obf-1014): a right-click on an Area in the sidebar and the
  ⋮ last in its list band's second row ("More for this Area" to a
  screen reader) offer New Topic (in Advanced), **Name, colour and
  icon…** (F2), **Share with people…**, Add to Favourites (Remove from
  Favourites once starred, obf-1208), More… ▸ (Move up with Alt+Up,
  Move down with Alt+Down, Export as Pack… and Export as AXT file…,
  obf-1145), the switch Hidden from AI
  (#267) and Delete, seven entries. The right-click leaves out what this
  Device may not do there, the band's ⋮ greys it, and greys all of it
  while a dialog lies over the list, the Note dialog included, so that
  none acts on a place behind it; its keys rest there too. A Topic's
  right-click and band ⋮ ("More for this Topic") offer Rename (F2),
  Export as Pack…, Export as AXT file… (obf-1145), Add to Favourites
  and Delete. F2 rests in a text field and while a menu
  is open. Name, colour and icon… is one dialog: the name, the colours
  and the icons, each marked as it is picked, kept with Save or Enter
  and dropped with Cancel. Share with people… is offered to whoever
  manages the Area and to everyone in a Shared Area: it lists the
  Area's people with their roles first, where it is shared, a Manager
  changing them and taking them out there, then for who manages it the
  role, Show code and "Someone not nearby"; a Member sees the people
  and Close. Move up and Move down move the Area shown one place in the
  person's own order (#280), for whoever is in it, greyed or left out at
  the ends; they rest while a text field has the keyboard, so in a
  Checklist's Line they move the Line instead (#283).
- **The sidebar's Areas are dragged by their rows** (#280, Q676): a
  line shows the gap the Area goes into; let go where it stands or
  away from the Areas, it stays and nothing is written. A card dropped
  on an Area's row files there instead.
- **The AI menu leads to every AI setting** (#279, #335): its main
  switch "AI (experimental)" (#334) comes first, off by default and
  also at the top of the AI settings; only while it is on are there
  Ask… (Ctrl+J, #267, obf-1188), the Ask panel and its provider's card.
  The AI port works either way. Ask… shows the Ask panel, AI settings…
  opens the page with every AI setting, and Review the AI Task shows the
  review of the AI Task, never greyed (obf-1077): with no change yet it
  says "No changes yet", and while the port is open "Close the port"
  stands beside Accept all and Reject all, which close it first
  (obf-1168), under the changes so far. Beside them, only while the port
  is open, "Keep the port open for the next task" (obf-1212), kept on
  this Device: ticked, Accept all and Reject all end the task and the
  next one starts on the open port with the same token, what the client
  asks from then on going into it.
- **The AI settings are one page** (#335, Q748): a Page dialog like
  the Settings, with "AI (experimental)" on top, under it the
  provider's card only while it is on, then the AI port's card with its
  token's client config to copy. The Settings keep one row "AI…" in
  its place, which opens the page with the arrow back to the Settings;
  the Settings' search finds the row by the words of the switch and the
  AI port, not by the provider's (obf-1285), which the Ask panel's ⚙
  leads to. The announcement of the open AI port opens the page at the
  port's card. The standing line at the top says "AI port open" or "AI
  Task waits for review", no word of a pause: sync goes on (obf-1076),
  the drafts sent nowhere until Accept. On every page and dialog it
  offers "Review (3 changes)" while the AI Task holds changes, which
  closes the dialogs over the list and opens the review, and with
  none yet "Close the port" (obf-1075, C18); the count is the one
  value an announcement holds, replacing "Values never go into an
  announcement" for this line. A Note window shows the line alone.
  The review marks each change a
  later edit synced in touches: one of the user's other Devices' as
  staying, another person's, in the warning colour, as written over by
  Accept.
- **The Ask panel is a place in the list** (#267, ADR 0051), reached
  by Ask… and Ctrl+J (obf-1188), which also work while typing and over the Note
  dialog and put the cursor into its question field, whose text and
  hint are content, as big as the answers, 16 grown by Text size
  (`theme::CONTENT`, obf-1229). At the right of its heading **⚙**
  ("Ask panel settings", obf-1285) opens the AI settings at the
  provider's card, always shown. Under its heading
  a line names the provider and the model and says that only what the
  model finds and reads is sent, never what is Hidden from AI; while
  the provider cannot be asked, a line under the question field says
  what is missing in the error colour with "AI settings…", which opens
  the AI settings at the provider's card, and Ask cannot be pressed
  (#317). Enter or Ask (Ctrl+Enter) asks; while it waits, a status line
  under the question says whom it asks and how many Notes were read,
  and Stop puts the question back into the field. **The questions stand
  as a thread above the field, the oldest first** (#315), **each
  question at the right in a bubble, its answer under it at the left**,
  as on the phone (obf-1230): the bubble is tinted the accent's
  container tone, the phone's `primaryContainer` with its words in
  `onPrimaryContainer` (`theme::question_bubble`, at least 4.5:1 in light
  and dark), corners of 16 with the bottom right one 4, its words 12 by
  8 from its edges, no outline or shadow, so it is no card in the card;
  its words are content, as big as the answers. The question asked and
  the last one not answered stand in the same bubble, 48 left free at
  its left. Each question has Edit at the bubble's left, greyed while a
  question runs, which puts it into the field with
  the cursor at its end to be asked again after the whole thread, then
  its answer as a formatted text whose links open their Notes, "From
  these Notes" and "Also read" with each Note's title as a link, and a
  row of Copy text, Keep as Note, then "Kept as a Note" opening it,
  Add to Note… and Save as Markdown…, the desktop's Share to an app
  (#316): Copy text and Save as Markdown… hand on the answer alone as
  Markdown with HTML beside, the file named after the question; Add to
  Note… adds the question and answer, as Keep as Note keeps them, to the
  Note picked as a Section, then "Added to “…”" opens that Note; Copy
  and Save only for an answer with words, none of them under a question
  not answered. Last in the row, Report answer (obf-1193) opens the mail
  app through a `mailto:` link with a mail to the developer's address,
  as Report and Send feedback have it, the question, the answer, the provider and the model
  it was asked of and the app's version, nothing else, the answer cut
  with "…" and a line saying so where the link would be longer than
  1800 characters; nothing goes anywhere until the user sends it. The
  question asked,
  or the last one not answered, ends the thread, which scrolls to it
  once it is asked and once it comes back. **The questions asked are a
  history, as fish's** (obf-1231), as on the phone: the last 100 asked
  on this computer, kept as a local setting (`askHistory`, never
  synced, never in the log, in no Backup), recorded when sent, an
  immediate repeat once, and Start over leaves them. Up in the field,
  which has one line, steps to an older one and Down back, through
  what was typed, the newest step, to an empty field under it, the
  cursor at the end; typed text does not filter them. A question not answered goes back into the field, and
  its cause and fix stay under it until the next is asked, "Details…"
  opening them with the provider's message and Report (#317). A Note
  opens in the Note dialog over the panel, which stays. A follow-up is
  asked after the earlier answers; they stay on this computer through
  showing another place, a link followed from an answer and a restart,
  as a local setting (`askThread`, never synced, never in the log, in
  no Backup), a Note Hidden from AI since left out, until Start over
  drops them (obf-1228); a question still asked or not answered is not
  kept. Before Start over, New chat, shown as Start over is, keeps the
  thread among the earlier chats and leaves an empty one, and Chats
  after it, shown while there are earlier chats and no question runs,
  is a menu of the earlier chats, the one left last first, each
  named by its first question; the one clicked becomes the thread, the
  one before going first among them; at most 50 are kept, on this
  computer only, as the thread is (`askChats`, obf-1232, ADR 0082). While an AI Task waits, a line says that its
  changes wait for review and stay on this computer until decided,
  beside Review. The provider's
  card in the AI settings sits before the AI port's: the protocol as
  radio buttons, the base URL only for an OpenAI-compatible provider
  with its error under it, the model, the API key hidden as typed, and
  that the key stays on this computer; for an OpenAI-compatible provider
  then "Let the model think", off by default, with its line; last, for
  either protocol, "Models tried with Ask", each model with its size on
  disk, the memory it needs, how it did and its licence, as text without
  links (#318).
- **Edit ▸ Undo and Ctrl+Z take back the last delete, check-off,
  Skip or Tomorrow made in the app (#269), filing or Merge** (#268), the
  desktop's offer to undo, with no announcement: Edit ▸ Undo is first in its menu and greyed while
  nothing waits; Ctrl+Z works over the list and the Note dialog but not
  in a text field, where it undoes the typing. Only the last one waits;
  cards selected and moved to the trash or merged together come back
  with one (#273). Over the Note dialog and in a Note's own window they
  take back the Note's last step instead (obf-1051), unless the window's
  undo came after it, and Ctrl+Shift+Z and Ctrl+Y outside a text field
  are its Redo.
- **The keys work the card lists** (#274, Q657): over a Note list's
  cards, with no dialog, menu or Note dialog on top and no field or
  other widget holding the keyboard, Up and Down select the next card
  alone (with nothing selected Down the first, Up the last), Shift+Up
  and Shift+Down run the selection on from where it started, Ctrl+A
  selects every card (in a field it is the field's; the selection
  bar's Select all works there too, obf-1205), Enter opens the Note of the card reached last,
  Delete moves the cards selected to the Trash asking nothing (Ctrl+Z
  undoes it), and 1, 2 and 3 make them Important, Normal or
  Unimportant; in the Trash Delete and the digits do nothing. Down in
  the search field goes to the first card found. The card reached
  scrolls into view; after an action, which ends the selection, Up and
  Down go on from it while it still shows, else from the top. Sorting Unsorted is Down once, then Ctrl+M,
  type, Enter for each Note, the first card left selected after each
  (#313).
- **Keys finish what is typed** (draft, #196, #277): Ctrl+Enter (Cmd on
  macOS) saves the quick note's Note and the text being edited in the
  Note dialog, while Enter alone starts a new line; in the capture popup
  Enter saves and Shift+Enter starts a new line (Q664). Ctrl+Enter runs
  the main action of the dialog on top, the button on the accent (Save,
  Create, Send, the Routine editor's, a Session's and a Tally's pages
  included), and only while it may be pressed; Merge into… merges into
  the first Note found once something is typed, File into… takes its
  first row as Enter does; a question whose answer deletes or discards,
  or opens a file that could run a program (#267), keeps Ctrl+Enter
  from it (Q665). The first field of a dialog takes the
  keyboard as it opens, where it has one (the Routine editor's text, else
  its When line, a Tally's pages, Send feedback, a person's name for me);
  the Page dialogs of sections (Settings, AI settings, Profile, People,
  Backups, Sync, Pair) open without it. Alt+Left rests in that field as in any; Esc and
  the mouse's back button leave. In the quick note and the
  popup Ctrl+1, Ctrl+2 and Ctrl+3 save with the Nudge buttons' 10 min,
  30 min and 1 h while those show, named in the hint under them; the
  list's 1 to 3 take no Ctrl and rest while a dialog is open. Enter in
  a one-line field of a dialog takes it; Ctrl+B, Ctrl+I and Ctrl+U make
  bold, italic and underlined while the Note's text is edited
  (obf-1181), and Ctrl+K opens Link there (obf-1188).
- **Esc closes what lies on top** (draft, #196): a menu, a photo or
  table full screen, a Note's find bar (obf-1047), the top dialog, the quick note keeping what was
  typed, a Note window's reading view (#322), and over the list without a
  dialog the cards selected.
- **The keyboard stays in the dialog on top** (draft, #196): while the
  Note dialog is open, Tab never walks onto the list or the sidebar
  beneath it, as the pointer does not.
- **Every button works from the keyboard** (obf-1303): Tab and
  Shift+Tab walk the buttons of the screen on top, the one holding the
  focus wearing the 2 px ring, and Enter or Space press it. In a modal
  dialog Enter, while nothing has the keyboard, runs its main action
  (`theme::main_action`, never a destructive button), and Esc is Cancel.
  Every button also has Alt and a letter: while Alt alone is held, the
  letter is underlined in its words, and a button that shows only an
  icon shows it as a small badge on the icon; Alt and the letter press
  it, as Enter on it does. The letters come from a desktop-only table
  per language (`alt_keys::EN` and `alt_keys::DE`, keyed by the
  string's key) first; a button the table does not name takes the first
  letter of its words still free, else any. No two buttons of one screen
  (the dialog on top, else the window) share a letter; past 26 the rest
  have none. The shared helpers give the letters (`design::row_button`,
  `design::text_button`, the tab buttons, the chips, `theme::primary`,
  `theme::main_action`, `theme::destructive`, `app::sized_icon_button`,
  `design::framed_icon_button`, the band's buttons and the Dashboard's);
  egui's own buttons, radio buttons, links and menu entries take theirs
  through `alt_keys::button`, `add`, `add_enabled`, `radio`,
  `radio_value` and the `mark*` functions, and a button of a picture or
  of covered text through `alt_keys::badged`. The cards, the rows of a
  list and the per-card buttons are content, not buttons, and have none.
  Only Alt alone counts: AltGr, Ctrl+Alt on a German keyboard, types its
  character, and while a text field has the keyboard the letters rest.

### Mouse

- **A click is the primary action** (draft, #196): on a sidebar row, an
  Agenda row, a Frog or a Tally entry it opens the thing, on a box it
  opens the box's menu, and it never opens any other menu; there is no
  long press. On a Note card it selects (see Cards and selection).
- **A right-click is the desktop's long press** (draft, #196): it opens
  the same menu as ⋮ where there is one, on a Note card, an Occurrence
  row and a Checklist Line's words, and the thing's menu on an Area, a
  Topic, a Frog, a Tally entry, a table and a photo, and in a text field
  the field's menu (#253, see Text editor and Lines). Like the long
  press, it never changes data by itself.
- **Hover only shows** (draft, #196): what a click opens turns the
  pointer into a hand, an icon-only button gets its rounded background
  under the pointer and names itself in a tooltip; nothing opens and
  nothing changes on hover alone.

### Dialogs

- **The Settings, the AI settings, About and everything under Sync
  (Sync, Pair a Device, People, Profile, Backups) open as dialogs over
  the window**, never as
  views replacing the list, and no button on the main window leads to
  them. A dialog opened from another has a way back to it; the cross,
  Esc and a click beside it close it. While a dialog is open,
  announcements show at its top.
- **A dialog is as big as its content needs** (obf-1302), never a
  fixed width: its content fills it, and it takes the window's
  proportions, a wide window making it wider and lower, so a question
  of two sentences stays small and a long list of choices grows wide
  before it grows tall. Its width is found in a measuring pass (egui's
  sizing pass) as it opens, as what it asks changes and as the window
  is resized; its height follows its content. It takes at most 90 % of
  the window either way; beyond that its content scrolls inside it and
  its row of buttons stays visible at its bottom. The small dialogs
  take it from `dialog_box::show` and draw their row of buttons with
  `dialog_box::buttons`; the page dialogs (Settings, the editors, the
  New Tally page, the quick note) keep their own sizes within the same
  90 %, and the photo viewer and a table's view fill the window.
- **The phone's pages are dialogs on the desktop** (draft, #196): an
  editor with several fields, the Settings and Sync's pages open as
  dialogs over the window, with no top bar and no Save in one, in place
  of the phone's full-screen page with Save in its top bar; the phone's
  bar and its ⋮ overflow (see Phone, The bar) do not apply.
- **The control may stand beside its text** (draft, #196): unlike the
  phone, an on-or-off setting is a square checkbox (`theme::checkbox`)
  with its words beside the box, its detail in a small weak line under
  it, in place of the phone's switch on its own line. A short single
  choice is a wrapping row of choice chips (`app::chip_row`, the weekday
  chips' look, `design::Chip`), a radio group of radio buttons to a screen reader, Tab
  and the arrows moving between them, Space or Enter picking one; a
  long one is a column of radio buttons (`app::radio_column`), as in
  Both apps (#226); the Sync dialog's "Bundle for",
  a dropdown beside its words (`sync_view.rs`), does not follow that
  yet.
- **The question Hidden from AI is a dialog** (#267), asked as on the
  phone (Phone ▸ Dialogs and pages, "Something Hidden from AI is not
  given away"): before the Send dialog
  and the Share dialog open (Share with people… on an Area shared
  already opens with its people, the invite asking instead,
  obf-1014), and when File into…, a drag onto an Area,
  Merge into… or Export as Pack… is refused, with Cancel and "Show to
  the AI" on the accent, which takes the marks off and does again what
  was asked; a Note hidden by another Area's mark only names that Area,
  with Close, and its mark comes off in the Area's menu. A Merge refused
  keeps the cards selected, and nothing waits for Ctrl+Z.
- **An export of a Login asks whether its secrets go along on the
  desktop too** (obf-1200), as on the phone: Copy text, Save as
  Markdown…, Export as Pack…, Export as AXT file…, Send to a person and
  File ▸ Export as vault… ask once in a dialog over the window before
  the save dialog, the Pack's tree or whom, "Include them" a text button
  and **No** on the accent holding the keyboard, so Enter picks it; Esc
  and a click beside it export nothing.
- **A Pack's tree is a dialog on the desktop** (#165): "Tick all" and
  "Untick all" stand over the tree under its size, in place of the
  phone's bar; every box, "Add my Profile" and "Claim as mine" too,
  stands beside its words; Save… saves the file where the user says, in
  place of Share…; "Add … to People" takes the person in and keeps the
  dialog open.
- **An AXT file opened is a dialog on the desktop** (obf-1146): File ▸
  Open ▸ AXT file…, a drop on the window, `oldbrainfix records.axt` on
  the command line and "Open with" open it, a later start handing it to
  the running app; it is known by its content (Avro's header) or by its
  ending `.axt`, and a drop of one opens it rather than attaching it.
  While it is read beside the window the activity icon at the right end
  of the menu bar is named "Opening the AXT file…" and Running lists it with Abort. The dialog
  holds what the phone's page holds; under "Take them into" the places
  are a column of radio buttons, Unsorted first and picked, then each
  Area and its Topics ("Health / Running"), and Cancel takes nothing. A
  refused "Take it" keeps the dialog and its ticks. A later file of the
  same sender (obf-1147) lists its updates and deletions among the
  records to take, ticked, each with the Note it changes under it
  ("Updates “Dentist”", "Moves “Dentist” to the trash"); one whose Note
  the user changed since is greyed and unticked with "Kept your
  change"; one that may not change its Note, and one the Note has
  already, stand greyed under "Not taken" with why ("May not change
  “Dentist”", "“Dentist” has this already"), so the same file opened
  again takes nothing. "Take it" passes the ticked changes along, says
  "n records taken" when changes were among them, and "Nothing
  changed: these records were taken before." when it made and changed
  nothing; refused, the top says that this Device may not put them
  there or may not change a Note they update. The app is offered
  for `.axt` (`application/vnd.axt`) under "Open with", never as its
  default: on Linux the launcher's MimeType with a mime type of its own
  (`io.github.paxel.oldbrainfix.xml`, by the ending only), on macOS the
  bundle's document types, on Windows the ending's OpenWithList.
- **Export as AXT file… saves where the user says on the desktop**
  (obf-1145): in place of the phone's share sheet the system's save
  dialog asks, the file proposed under the Note's, the Topic's or the
  Area's name as the phone names it (`Buy milk.axt`), several cards
  selected under the day's (`oldbrainfix-notes-2026-11-25.axt`), and it
  is written beside the window. Backing out writes nothing and says
  nothing; a failure says "The AXT file was not saved." at the top, why
  behind the click; with no Note there the top says so and nothing is
  asked. It asks nothing about Hidden from AI, as Copy text and Save as
  Markdown… do not.
- **A custom Heads-up is a small dialog over the Routine editor**
  (obf-1087): "Custom heads-up" with "How long before" over a number
  field, "From 1 to 720." small under it for hours, the units as a
  `chip_row` under that, starting at minutes, at days on an all-day
  schedule; Cancel and Add, Add greyed until the number fits the unit,
  Enter in the field adding as Add does. Esc and a click beside it
  close it and add nothing, the editor staying open under it; back
  does nothing while it shows.
- **An Import of a source imported before asks once** (obf-1078): after
  File ▸ Import… picks a folder or a Google Keep export, or the
  Markdown viewer's Import as Note… is asked, the Import lists the
  items' paths beside the window, and when an earlier Import of the same
  folder, zip or file made Notes of any of them, the main window asks
  "Fill in the Import of <day> into <Area>?" (coming forward for the
  viewer) with Cancel, "Import as new" and "Fill in" on the accent.
  Fill in puts only the items never made into that Area, and "Import
  finished." says behind the click how many went in and how many were
  imported before; with none missing the top says "Nothing new to
  import.", behind the click "Nothing new: 340 already imported.", and
  no Area is made. Import as new makes a new Area with every item, as
  a first Import does. Cancel, Esc and a click beside it import
  nothing and say nothing; another dialog in its place puts the
  question off until it closes. A first Import asks nothing.
- **An Import of passwords offers to hide its Area from AI**
  (obf-1199): File ▸ Import… ▸ "Passwords (CSV)…" picks a `.csv` file
  with the system's dialog, and each row of a CSV export of Chrome,
  Google Password Manager, Apple Passwords, Firefox, Bitwarden or
  KeePass becomes a Login in the new Area "From <file name>". The top
  says "Import finished.", behind the click how many Notes went in and
  how many rows were skipped and why, never a value; a file that is no
  such export says "This file is no password export." and makes no
  Area. Once it ended, unless another dialog shows, a dialog asks "Hide
  the imported passwords from AI?" with Not now and "Hide from AI" on
  the accent, which gives the Area the key icon and hides it from AI;
  Esc and a click beside it leave it as it is. The desktop locks no
  Area.
- **Legacy Contacts are a card of the Backups dialog** (obf-1201, ADR
  0066): under the Backups card and over "Take Notes back", "Legacy
  Contacts" lists each contact, the person and the name their Device
  was paired under ("Ben · Ben's phone"), its key's short code without
  one,
  with how its copy stands under it ("No copy yet: the next Backup
  makes one", "Waiting to meet their Device", "Copy of <date> handed
  over") and the buttons "Save the Legacy Sheet" and Remove, which
  asks once ("Remove Ben · Ben's phone as a Legacy Contact?") with
  Cancel and Remove in the error colour. "Name a Legacy Contact…" opens
  a dialog with the Devices of other people that can be named as a
  column of radio buttons, the first picked, Cancel and Name on the
  accent; Name names it and asks at once where to save its Legacy Sheet,
  as setting up Backups saves the Recovery Sheet, and "The Legacy Sheet
  is saved." shows at the top. With none to name, the dialog says only
  the Devices of people one shares an Area with can be named, with
  Close. Without Backups set up the card says a Legacy copy is made with
  each Backup and to set up Backups above first, and offers no naming;
  while the copy made last is for other contacts than those named now,
  it says the next Backup brings it up to date, with "Back up now" when
  this computer has a folder for Backups, else asks for one. What this
  computer holds as someone's Legacy Contact is the next card.
- **A Legacy held opens into a window of its own** (obf-1202, ADR
  0066): under "Legacy Contacts", while this computer holds a copy for
  another person or has opened one, a card "Legacies you hold" lists
  each copy, the person and "Backup of <date>", with "Open…", and each
  space opened, "Legacy of Ann" and "Opened on <date>", with Open and
  "Close…". "Open…" asks "Open the Legacy of Ann" with the field
  "Legacy key" (typed or pasted; the desktop scans nothing), Cancel and
  Open on the accent, Enter opening as Open does. The copy opens on a
  thread with a connection of its own, a spinner and "Opening…" beside
  Open meanwhile; a key that does not open it says so under the field
  in the error colour, what was typed kept; another failure is
  announced at the top. Once open, the dialog closes and the space
  shows in a window of its own beside the main window: an App over the
  space's store, the main window's look, at All Notes, its Notes read
  and changed as in the main window. Under its menu bar a band in the
  marks' tone says "Legacy of Ann: nothing here syncs or rings." with
  "Take “Accounts” over into my Notes" for the Area shown (a Topic
  shown counts as its Area), else "Pick one of its Areas on the left to
  take it over into your Notes."; taking over copies the Area as a new
  Area of the user's own, its Routines, Reminders and Frogs left in the
  space, and says "The Area “Accounts” is now in your Notes." at the
  top of the space's window. That window starts no sync host, invites
  nobody, asks no AI, opens no Note or Markdown windows of its own (its
  Notes open in its dialog), and nothing of it reaches the alarms,
  which plan from the user's own store alone; its File ▸ Quick note
  opens the quick note for the user's own Notes, its File ▸ Quit and
  its cross close only it, what was typed saved into the space, which
  stays open. Open on the card shows it again or brings it forward. "Close…"
  asks once ("Close Legacy of Ann?": what was changed in it is lost
  unless its Area was taken over; the copy stays and opens again) with
  Cancel and Close in the error colour; Close shuts its window and
  deletes the space.
- **A search field over what it lists sits on a band** (obf-1088, as
  the phone's): the Settings', File into…'s, Merge into…'s, Add to
  Note…'s and Link to…'s field, and the main window's over a list of
  Notes (there the whole header band, see The window), stand on a band of the marks' tone across the width with a
  separator's line along its bottom (`theme::search_band`), and the
  list starts right at the line, so what scrolls goes under the line
  and no edge in the page's or the dialog's colour cuts it.
- **An Account's Transactions search sits on a band** (obf-1387), in
  the Note dialog as on the phone's Account page: under the Transactions
  heading while it has any, across the card, scrolling with the Note,
  the Transactions 4 under its line; Ctrl+F stays the Note's find bar.
  **All** stands beside the field (obf-1392), as on the phone, whatever
  is typed: it empties the search and lists every Transaction again, the
  older folded as before.
- **The Note dialog's buttons stand in four named groups** (obf-1073,
  C16), as in the phone's Note editor, in a Note's own window too, the
  same in both, **on a bar along the bottom, not in the Note**
  (obf-1239, obf-1300): the groups are **tabs** as on the phone
  (obf-1286), one row of them side by side across the width, each its
  icon over its name in the accent, a tab button (`design::tab_button`,
  on the accent's tint while chosen), its name cut short with "…" where
  the dialog is narrow; a click chooses one and shows only its buttons
  above the row, one group at a time, and a click on the chosen tab
  folds it, leaving only the row; a screen reader hears its name, a
  button and whether it is open. The chosen group's buttons are at most
  a third of the dialog or window high and move on their own; the text
  takes the rest and moves on its own. **Save is a fifth button at the
  row's right end** (obf-1300), the disk over "Save", filled in the
  accent (`design::filled_tab_button`) so it does not read as a tab, a
  plain button to a screen reader; it shows only while something typed
  into the Note's text, its name or a Section's is not saved, and goes
  once saved. Each of the five has a fifth of the row, so a tab stays
  where it is as Save comes and goes. There is no autosave: Save stays
  until clicked or the Note is left (which saves), Ctrl+S (Cmd+S on
  macOS) and Ctrl+Enter in the field save too, and the Crash copy stays
  the net. The text's own card has no Save.
  Which tab is chosen is kept on this Device (local setting
  `editorGroupOpen`, as the phone names it, never synced), all folded
  at first, an older version's `editorGroupOpen:<group>` read as on the
  phone. Not chosen, the tips of what a group holds point at its tab.
  **This Note**, the badges of the Note (Kind, Importance,
  Area and Topic, Captured, Show on the Agenda, Hidden from AI and the
  others a Note has), with Make it a Tally in Advanced and, on a plain
  Note the Kind badge could make a Login, Make a Login… (obf-1287);
  **Add** ("+"
  with Remind me…, Frog and Session…, Voice, Paste, Attach a file…, Add
  a part, Relate to…), **Share** (Send to a person, Copy text, Save as Markdown…,
  Export as Pack…, Export as AXT file…, obf-1145) and
  **Tidy** (Merge into…, Add to a Shopping List, Move to trash in the
  error colour). Chosen, a group's compact buttons stand side by side,
  wrapping. A group with nothing this Device may do shows no tab, and
  a Note in the trash shows This Note and Restore only. While a
  recording runs, its time and the big stop button stand over the
  tabs, at the bar's top. The desktop takes no photo, so Add has no Photo.
- **A Login shows its fields under its name and description**
  (obf-1195, ADR 0064), in the Note dialog and a Note's own window, as
  a list's Lines do: Addresses (a field, one a line, and under it each
  web address or domain a link the browser opens, an Android app as
  "App:" and its package), Username with Copy username, Password with
  Show password, Copy password and Make a password, One-time code
  (obf-1196) and, only where it has one, Passkey ("Saved"). The
  one-time code shows openly, 6 digits as "123 456" and 8 as
  "1234 5678", with "12 s left" beside it, a click on the code copying
  it (obf-1296: no Copy button, the pointing hand and the tip "Copy
  one-time code" over it, its digits its name to a screen reader), the
  seconds counting down and the next code showing when they run out;
  under it Replace code and Remove code, which asks "Remove the
  one-time code?" with Cancel and Remove in the error colour. Without
  one, or after Replace code, a field takes the otpauth:// link pasted
  or the secret typed (the desktop has no camera) with Save code, Enter
  too, and Cancel after Replace code; what gives no code is not saved
  and says why under the field in the error colour until it is typed
  into again. A secret alone is kept as a link under the Login's name.
  A value kept that gives no code says why in its place. Read only, the
  code shows, copied by a click, or "None".
  The password is covered: its field masks every character, also to a
  screen reader, and takes no Copy; the eye shows it until it is
  clicked again, the Login is not drawn for a frame or its window does
  not have the keyboard, as covered text. Make a password opens a
  popover with Length (20, 4 to 128) and the switches Letters, Digits
  and Symbols; Generate puts a new password into the field and keeps
  it. A field is written when it is left, Generate is clicked or the
  Note is, never a key at a time; read only, the fields are words and
  the password dots. Copy password and a click on the code put the
  password or the code of now, its digits alone, on the clipboard and,
  30 seconds later, empty it if it still holds them, so what was copied
  since stays; Copy says nothing. The kind badge
  makes a plain Note a Login, its lines starting with "user:",
  "pass:" or a web address filling the fields, and a Login a plain
  Note again; there is no Make it a Tally on a Login. Make a Login…
  under This Note opens the phone's dialog "Make a Login" (Phone ▸
  Dialogs and pages, obf-1287), each field's list opening by the ▾
  beside it, Cancel, Esc and a click beside it leaving the Note plain.
  After the first
  Login is made, a dialog asks "Keep your passwords in an Area of
  their own, hidden from AI?" with Not now and Make Passwords Area,
  which makes the Area Passwords with the icon `key`, Hidden from AI,
  and files the Login into it; the desktop locks no Area. A Note's
  History names a Login's field changed and shows the password and
  the one-time code before and after it as dots, each shown by a
  click, never selected with the rest.

### Cards and selection

- In the Note lists a click selects the card; **the view button beside
  ⋮ and Edit at the card's top right switches the card** between its
  compact and its detailed view, as a tap does on the phone (#189), and
  the View menu's Compact views and Detailed views are the list's
  switch. Ctrl-click (Cmd on macOS) adds a card to the selection or takes
  it away, Shift-click selects the run from the card clicked last in the
  list's order (#148). The selected cards carry a check mark and a
  thicker outline, and say so to a screen reader; Esc and showing
  another place drop the selection. Up, Down, Shift and Ctrl+A select
  from the keyboard (#274, see Menu bar and keys), and two or more
  selected show the selection bar (obf-1205, below). A double-click, Edit
  or Enter opens the Note dialog.
- **A card's menu has the Note dialog's groups** (obf-1014): the ⋮
  and the right-click are one menu in both views, **Edit**, Open in its
  own window, Add to Favourites (Remove from Favourites once starred,
  obf-1208; for that card alone, not in the Trash), then **This Note ▸** (File into…, Importance ▸ Important,
  Normal or Unimportant, Kind ▸ with Make it a Checklist, Make it a
  Shopping List, Make it a Login (obf-1195) and Back to a plain Note, a
  list's Show on the Agenda ▸,
  Remove “From …”, Show ticks and Hidden from AI), **Add ▸** (Remind me…,
  in Advanced Frog while the Note has no open Frog and Session… on a
  plain Note, Attach a file… and Add a part, which opens the Note dialog
  with its Amend box), **Share ▸** (Send to a person, Copy text, Save as
  Markdown…, Export as Pack…, Export as AXT file…, obf-1145) and **Tidy ▸** (Merge into…, a Checklist's
  Uncheck all, Move to trash in the error colour), each entry only where
  this Device may do it and a group without one left out. Voice, Paste
  and Add to a Shopping List act on the Note open and stay in the
  dialog.
- **A Login's card shows its name, its username and its first
  address** (obf-1195), in both views, small under the name and
  description as a list's Lines are; the detailed view also shows "One-time
  code" with the current code and the seconds it still holds, the next
  code when they run out, while it holds one a code is computed of
  (obf-1294); a click on the code copies it as on its page, neither
  selecting nor opening the card (obf-1296); never its password or a
  passkey, and no Copy button there.
- **A selection is acted on from a card's right-click** (#273, Q656):
  File into…, Importance ▸, Merge into… (on an Unsorted Note's card
  picked as a capture picks its Note, #308) and Move to trash, each only
  on a card this Device may change, and Share ▸ Export as AXT file…,
  which writes the cards selected into one file (obf-1145); a card in the Trash has no ⋮, and
  its right-click offers Restore alone. Remind me…, Frog and Session…
  (#281) are only for who may set them up (ADR 0013) and for that card
  alone, selected or not. On a selected card each acts on all
  the cards selected, on another on that card alone, as File into…
  does, and Ctrl+M, Ctrl+Shift+M, Delete and 1 to 3 do the same while
  no Note is open (see Menu bar and keys). While two or more are
  selected, a selected card's entries say how many they act on, those
  this Device may change, for File into…, whose dialog names them all,
  and Export as AXT file… all of them ("File 3 Notes into…", "Importance of 3
  Notes", "Merge 3 Notes into…", "Export 3 Notes as AXT file…", "Move 3
  Notes to trash", in the Trash "Restore 3 Notes", obf-1205). Merge into… opens the Note picker with every Note,
  the selected ones included, and a selected Note picked takes the
  others in, all in one go, the list staying shown; Move to trash asks
  nothing. A Note this Device may not change stays as it is, without an
  announcement. An action ends the selection; Ctrl+Z takes back the
  trash or the Merge of all of them at once.
- **Two or more cards selected show the selection bar** (obf-1205, Q51,
  Q52): the last row of the list's band, under the search and the tags,
  so no second band stands under it. It says how many are selected ("3
  selected") and has, in this order, Select all, Stop selecting, File
  into…, Merge into…, Importance (Important, Normal or Unimportant at
  the button), Export as AXT file… and Move to trash, filled on the
  error colour; in the Trash Select all, Stop selecting and Restore,
  filled on the accent. Each does what the right-click on a selected
  card does to all of them, File into…, Merge into…, Importance, Move to
  trash and Restore only where this Device may change one of them; Move
  to trash asks nothing and Ctrl+Z takes it back. Select all selects
  every card the list shows after its search and filter, as Ctrl+A,
  but also while a field has the keyboard, where Ctrl+A stays the
  field's; Stop selecting drops the selection, as Esc. Its buttons wrap
  onto a second line where the list is narrow, and are greyed while a
  dialog lies over the list, the Note dialog included. One card
  selected shows no bar.
- **In the Note dialog a text that is only read selects with the
  mouse** and copies with Ctrl+C (Cmd on macOS): another person's text,
  the Note's in the trash, a Section's (#183), a Transcript, a Photo
  Text and the History (#255). A drag selects, over its lines and
  formats, which it keeps; a click on a link, a box, a tag or a table in
  it still does what it does. A right-click on it opens Copy, greyed
  while nothing is selected, and Select all, which selects that whole
  text; the right-click and the menu keep the selection. On a card in
  the list a drag over the words of the Note's or a Section's text
  selects them as well (obf-1217), in the compact and the detailed
  view, and Ctrl+C copies them; a click on them still selects the card
  and a double-click opens it, and the card's right-click stays its
  menu.
  The Note's or a Section's own text as it reads before it is edited
  selects the same way (obf-1175), in the dialog and in a Note's own
  window: a drag selects, a click without one still edits it, and its
  right-click has the same menu; its tables' cells are not selected by
  a drag there (obf-1054). Ctrl+C and Copy of words of a formatted text,
  there, in a text only read and in the reading view, put the words as
  they show on the clipboard with the formatted text as HTML beside
  them, the boxes as glyphs: an app that takes formatted text (a word
  processor, a chat, a mail) keeps bold, italic, struck-through, code,
  headings, quotes, lists, tables and links; a plain field takes the
  words. A table's rows go whole into the HTML, a code block's lines as
  far as selected. Words of a plain text, a Code text, a Transcript, a
  Photo Text, the History and the Markdown viewer copy as words alone. A Section this Device may edit has its
  own field and format bar there. "Copy text" in a card's menu and
  the dialog puts on the clipboard the Note and
  its Sections as they show, a list's Lines as a Markdown task list
  (#323), with HTML beside it, the boxes as glyphs.
- **Cards move into an Area or Topic together** (#148): dragged onto it
  in the sidebar, which outlines the row under the pointer, by a drag
  that starts anywhere on the card but the words of its text, such as
  its edge or the line naming its place (obf-1217), or with
  File into… from the card's right-click or Ctrl+M,
  whose dialog names how many go. A selected card takes the selection
  along; one outside it goes alone. A card this Device may not move
  stays where it is; the announcement says so without numbers, its
  details how many moved and how many stayed.
- **An Attachment shows on its card and in the Note dialog** (#267,
  ADR 0047), as on the phone (Phone ▸ Cards): a row with the icon of its
  kind, its name, its size and its pages; a click on it opens a copy
  with the system's program for its type and selects no card. The copy
  is named by the file's hash and its ending alone, and the program is
  started without a shell (`ShellExecuteW`, `open`, `xdg-open`), as for
  a file link. Documents, pictures, sound, video and `.zip` open without
  asking; any other ending, or none, could run a program and asks once
  first, also for the user's own file: "… could run a program. Open it
  anyway?", with the person who added it when another person did, and
  only a click on Open anyway answers it. One
  whose bytes are not here yet, or that no program opens, is announced.
  Its Attachment Text goes into the Note's text (obf-1234), never under the file. **Each row has a
  menu of its own** (obf-1401), on a card, on a merged Note's files and in the Note dialog: a ⋮
  right after the file's words and a right-click on the row, with Open, as the click, and Save
  as…, which writes a copy to exactly the path picked; neither opens the file by itself nor selects
  the card. A file whose bytes are not here or that cannot be written there is announced; a dialog
  left and a file saved say nothing. Save as Markdown… writes the Note's Attachments into the
  folder beside the file with its photos and recordings (obf-1402), each linked under the text,
  and a Note of files alone can be saved. Where the Note may be changed, the row's menu ends
  with Move to another Note…, which opens the Note picker with every Note that takes the file,
  and Make a Note of it, a new Note in the same Area holding the file (obf-1404); the file's
  text is read again in its new Note, what the old Note's text holds stays. A contact file whose
  bytes are here has Import… after Save as… (obf-1405), not in a Legacy space: a dialog names how
  many contacts the file holds, Cancel and Import; then the People import runs and announces as
  from the People page; a file without a contact is announced; the Attachment stays. A calendar
  file (`.ics`, `text/calendar`) on a Note not in the trash has the same Import… (obf-1407): a
  dialog with a scrolling preview lists, under "Each becomes a Reminder.", the events that will
  be imported with their date, time and repetition in the app's wording, a time given for a
  named zone marked as not converted, and under "Not imported" the skipped ones with their
  reason; Cancel and Import, no Import with nothing to import; then "N Reminders made."; each
  event is a Note of its own beside the file's Note and related to it. The computer
  reads the text of every file waiting, those left to it by a phone
  too, on a thread of its own, a PDF page by page with its scanned pages
  read as photos are; a file that does not read as its kind gets an
  empty text, so it is not read again, and one whose bytes are not here
  waits for them. In the Note dialog each file has Read the text again for a file of a kind with text and "Remove
  Attachment, keep text", asked once; "Attach a file…" under Add
  (obf-1073) picks more. The card's own menu has none of these, as it has none for a photo.
- **Hidden from AI on the desktop** (#267, ADR 0049): a card's ⋮ and
  right-click under This Note ▸, an Area's right-click in the sidebar
  and the ⋮ of its band have the checkbox "Hidden from AI", the Note dialog its badge, offered
  as on the phone (Phone ▸ Cards) and read as the menu opens; the badge
  says "Off, hidden by its Area" while only another mark hides it.
- **Favourites on the desktop** (obf-1208): Add to Favourites, once
  starred Remove from Favourites, stands in a card's ⋮ and right-click
  after Open in its own window, so no group passes seven, in an Area's
  and a Topic's right-click in the sidebar and in the ⋮ of its band, read
  as the menu opens; an Area's menu keeps to seven with More… ▸, which
  holds Move up, Move down, Export as Pack… and Export as AXT file…. The
  Note dialog's This Note group has the badge Favourite, On or Off, a
  click switching it at once. Anyone may star, in a Shared Area too,
  each person for themselves; a Note in the trash or merged offers none,
  a starred one only Remove. A starred card shows a star before its
  other buttons, named "Favourite" to a screen reader and in a tooltip.
- **A photo gets out of the Note** (#149): on the desktop a right-click
  on a photo in the Note editor or full screen offers "Save photo…",
  "Copy photo" and "Open in another app" (obf-1014). Saved and copied say
  nothing; a failure is announced.
- **The Agenda's rows are tight** (#208): on the desktop a row's card
  has 6 above and below its content, 6 between cards and 2 between a
  heading's time and words, so the next row starts 52 below, where
  0.3.1 had 84; the box stays 28. The "Eat a frog" rows are as tight.

### Capture

- **On the desktop** the capture popup and the window's quick note
  dialog, which File ▸ New Note, Ctrl+N, "Quick note" in Unsorted's "+"
  and the Dashboard's Text open (#146, obf-1141, obf-1277), are the quick note; while an Area or a Topic is
  shown, File ▸ New Note and Ctrl+N open the Note dialog on a new Note
  filed there instead, as its "+ New Note ▸ Note" does (obf-1140), and
  only files dropped onto it open a quick note that files the Note
  there, with one Save in place of the Nudge buttons. The
  quick note holds (#352) the text, then, once something is typed or held,
  the Nudge buttons and under them Open in the editor, nothing else;
  desktop Settings ▸ Quick note keeps only Nudge buttons. Open in the
  editor saves the Note and opens it in the
  window's Note dialog in place of the dialog; in the popup it closes
  the popup and opens the Note there in the window, brought back from
  the tray. The Note dialog holds Voice, Paste and Attach a file… under
  Add (obf-1073), Add to a Shopping List under Tidy (between Merge
  into… and Move to trash; its lists as radio buttons, the one used last
  at the top; with one list a single entry naming it, "Add to Weekly",
  #276), the badges under This Note and the format bar. Files dropped
  onto the window open the quick note dialog and wait in it above the
  text (#267): a picture as a photo, a
  sound file as a voice recording, any other file as an Attachment, each
  named on its own line; Ctrl+V in the empty field holds a pasted
  picture the same way. **A file dropped onto the Note dialog goes onto
  its Note** while nothing lies over the dialog, a picture as its photo,
  a sound file as its recording, any other as its Attachment; onto a
  Note's own window the same. A file larger than 256 MB, or one that
  cannot be read, is told by its size before it is read, not attached
  and announced; the others are. Leaving the dialog by its cross, Esc,
  Alt+Left, the mouse's back button or a click beside it keeps what is
  typed, nudged in 1 h.
- **A pause ends a recording only where the computer says so**
  (obf-1053): desktop Settings ▸ Capture, a card of its own with "End a
  recording after a pause", kept on this computer only under the
  phone's key, offers Off, the default, which ignores pauses, and 2, 3,
  5 or 10 s as chips. Set as Voice starts, the recording ends
  once the microphone stayed under 2 % of full scale at its peak that
  long after it heard something louder, and is kept on the Note as Stop
  keeps it, the Note dialog staying open; one nothing was said into yet
  goes on, and a level that cannot be told counts as no quiet. The card
  shows only where the computer records.

### Text editor and Lines

- The desktop keeps its own field, not the phone's two rows. The
  desktop's field shows a formatted text's Markdown, its marks dimmed,
  underlined words underlined and words in a text colour or a font size
  in it (obf-1181), a highlight's words and the marks among them on its
  ground, its own `==` and colour bare (obf-1182), except a table,
  which it shows as its grid (see "In the editor a table is edited as
  its grid"), whose column widths are dragged at their borders. As on
  the phone, what is typed right before or after a table goes on a line
  of its own, so the table keeps its rows.
- **On a long text the format bar stays in view** (obf-1177), in the
  Note dialog and in a Note's own window alike: while the field
  reaches there, its format bar stays at the top of what the dialog or
  the window shows and, in "Add a part", the row of its Add at the
  bottom, each on the field's ground with a thin line towards the
  text, which scrolls under them; a text that fits shows them where
  they always are. The line typed on scrolls clear of both. Save is
  on the bar of tabs under the text (obf-1300), always in view. The
  dialog's and the window's own bar, with Undo, Redo, ⋮ and the cross,
  stays above the text in any case.
- **What is typed survives a crash** (obf-1178): while text is typed
  into a Note's text or a Section's in the Note dialog or a Note's own
  window and is not saved, a Crash copy of it is written beside the
  database once typing rests for two seconds, off the window's thread,
  outside the log: never synced, in no History, no step of Undo. It
  goes once the text is saved (Ctrl+Enter, Ctrl+S, Save, leaving the Note,
  closing the window) or typed back to what is stored; nothing goes
  into the log any sooner than before. A start that finds one asks
  once the main window is free, one copy at a time, in a dialog naming
  the Note by its first line: **Restore unsaved text?**, with
  **Discard** outlined and **Restore** on the accent, which Ctrl+Enter
  also runs.
  Restore opens the Note in the Note dialog with the copy in its fields,
  not saved yet, the keyboard in its text, Undo and Revert all changes
  going back to what is stored; Discard deletes the copy. Until it is
  answered, and after Esc or a click beside it, the copy stays as it
  is, nothing typed this time written over it nor deleted, and Esc
  asks again at the next start. A copy
  of a Note that is gone, in the trash or merged, or holding what is
  stored, is deleted without a question. The phone has none.
- On the desktop **Tab and Shift+Tab** put a Line under the Line above
  or back at the top, in place of the in and out buttons, and Up and
  Down move the cursor to the Line above and below.
- In a formatted text on the desktop, **Tab and Shift+Tab move list
  items one level in and out** (obf-1187) wherever the selection
  touches an item, as Indent and Outdent do; the keyboard stays in the
  field, also at the third level or the first, where nothing moves.
  Where the selection touches no item, Tab moves the keyboard on as
  before; a table's cells keep their own Tab (#257).
- **Alt+Up and Alt+Down move a Checklist's Line** the cursor is in
  (#283, Q678), as ⋮ Move up and Move down do, which name the keys: a
  Line of a group within its group, a Line at the top past the next one
  with its group, the cursor staying in the Line; at an end nothing
  moves. **A Line is dragged by its handle**, beside its ⋮ wherever ⋮
  is, by the same rule: a line shows the gap within its group or the
  top level it goes into; let go where it stands or away from its
  level, it stays and nothing is written. Into a group and out stays
  with Tab and Shift+Tab. **A Shopping List's open Lines move the same
  way** (#283, Q678 (b)): Alt+Up and Alt+Down, ⋮ Move up and Move down
  and the handle move one among the open Lines as they show; a struck
  Line has no handle nor Move up and Move down, the keys do nothing in
  it, and no open Line goes among the struck ones.
- **The Note dialog's bar has Undo, Redo and ⋮** (obf-1051), before
  "Open in its own window" and the cross, and so has a Note's own window
  before "Reading view", which shows none. They go step by step through
  everything changed since the Note opened: its text, its tables' cells,
  its Sections' texts, the words a removed photo put into them
  (obf-1084; the photo stays gone, an empty text stays as it is now),
  its Lines (their checks too, as on the phone), its
  Area and Topic and its badges, each greyed while it has
  nothing to do. Typing is one step until it rests for a second, a new
  word begins, its field is left or saved, or anything else is done; a
  table's menu (insert, move, delete, align, and what ⋮ of a table adds)
  is a step of its own after the cell typed before it. A step is written
  back as an edit writes it, nothing deleted. In ⋮, **Revert all
  changes**, greyed while nothing changed, and, in the Note dialog only,
  **History** (#193, obf-1065), which the menu bar's Note menu had.
  Revert all changes asks once ("Revert all
  changes?", Cancel and Revert) and brings the Note back to how it
  opened; Redo then makes the changes again one by one. In a text field
  Ctrl+Z, Ctrl+Shift+Z and Ctrl+Y stay the field's own, for its typing;
  once Undo, Redo or Revert wrote a field, its own history is forgotten.
  A formatted text stays formatted (ADR 0033), and a Tally or Session made
  or unmade, or a change written elsewhere meanwhile, starts the steps
  again from there. A box ticked in a text is a check-off with its own
  history (ADR 0035), no step; a captured detail removed after its
  question has no way back. A step that also waits for Ctrl+Z, as a Line
  deleted, goes from there once the bar's Undo takes it back. Nothing is
  stored: the steps go as the Note closes.
- **A Checklist, Shopping List or Tally is one card** in the Note
  dialog and a Note's own window (obf-1071, C14), as on the phone: its
  name as the heading, then its Lines (of a Tally its setup, "Fields"
  over it, as before), in the card of the name, without the kind as a
  second heading. There is no Add Line button and no Add field
  (obf-1374), as on the phone: Return makes new Lines, and a click
  under the Lines puts the keyboard at the end of the last one. **Its description shows only
  after "Add a description"**, a small weak text button under the name
  where this Device may change the text and the description is empty:
  a click opens its field with the keyboard in it, as Enter in the name
  does; left empty, the button comes back and nothing is written. A
  description that is there shows as before, folded to its first line
  until a click. A Session keeps its empty description field with its
  hint.
- **The Amend box shows only when asked** (obf-1072, C15): the Note
  dialog and a Note's own window show no format bar, "What's new?" nor
  "Add" on their own. A Note just made and opened there, a
  Checklist, a Shopping List or a Note by "+" (obf-1140) or a Note by
  the quick note's "Open in the editor", has no "Add a part" while that dialog stays open;
  opened again later, it has it. Where this Device may amend the Note,
  **"Add a part"** stands last under Add (obf-1073); a click opens the
  box at the Note's end, scrolled into view, its field taking the
  keyboard (obf-1239), and opening it is no step of Undo; Add a part in
  a card's Add ▸ opens the Note dialog with the box so (obf-1014).
  The box stays while it holds text and goes once "Add" added
  the Section or the Note is left, which adds what was typed, as ever.
- **A table's ⋮ sits beside its top right corner** (obf-1050) wherever
  a table is drawn on the desktop: on a card, in a Section, in the Note
  dialog's text as it reads and on its grid while edited, in the reading
  view, in the Markdown viewer, and full screen at the end of the bar,
  Copy staying in the bar. The table gives up the ⋮'s room, so it never
  covers a cell. It takes its own click, never the card's or the
  table's, and opens under it. It offers Copy everywhere, as the full
  screen's Copy; in the Note dialog and a Note's own window, where the
  text is edited, also Move up and Move down past the block above or
  below (the phone's blocks, see Phone ▸ Text editor), greyed with none
  there, and Delete table, asking "Delete the table?" once while a cell
  holds words. Move and Delete are each a step of the bar's Undo; done
  on the text as it reads, the text is then edited, its cursor outside
  the table.
- **A photo placed in a text is a picture of its own between two
  lines** (obf-1183, ADR 0060): on a full card, in a Section, in the
  Note dialog's text as it reads, in the reading view, as wide as the
  column or as its own pixels, whichever is less, in its proportions,
  no higher than 800 points, its Photo Text dimmed and labelled under
  it where the text reads; a click opens it full screen, as a photo of
  the card. Only a photo of that Note or Section shows: one it lacks, or
  whose bytes have not arrived, is a placeholder on the tint of code
  with the photo icon and the image's words, or "Photo not here yet".
  The photos under a text are those it does not place; a compact card,
  a Note of a kind's description and other read views without its
  photos show the image's words. The format bar of the Note dialog's
  text and a Section's has Image after Table, opening a menu under it
  (as Text colour's, keeping the field edited) of the photos not in the
  text, each with a thumbnail and its Photo Text's first line or "Photo
  n", scrolling past 360 points, and, in the Note's own text, Add a
  photo… after them, which picks a picture file, adds it as a photo and
  places it; greyed in a cell. The photo goes in at the cursor on a line
  of its own, the text formatted from then on, a step of Undo. Where the
  text is edited, a ⋮ on a round ground at the picture's top right
  corner offers Open, Remove from the text (the photo stays, under the
  text again), Move up and Move down (past the line, table or code block
  above or below, greyed at the text's edge), each a step of Undo. In the
  field the image's line stays as written, its marks dimmed and its
  words as typed, the picture in room under it; a click on it or its ⋮
  keeps the field edited, and a menu closed with nothing picked gives it
  its keyboard back.
- **Doodles hang on words** (obf-1184, ADR 0061): a ring around some
  words, an arrow from some words to others, drawn as by hand in the red
  of the text colours over the text, taking no click, from where the
  words are laid out each frame, so they go with their words at any
  window width: on full cards, in Sections, in the Note dialog and a
  Note's own window as the text reads, in the reading view and in the
  field while the Markdown is edited (its marks dimmed; not over a table
  edited as its grid). A ring goes around each row its words are on; an
  arrow is a curve from the row of its start nearest its end to that
  end, with an open head, and is drawn only while both ends are drawn,
  never on a compact card's cut-off line. The format bar of the Note
  dialog's text and a Section's has Ring and Arrow after Image (after
  Table where Image is not), greyed in a cell, not in Add a part: Ring
  rings the selection or the word at the cursor, the first format
  making the text formatted, and is highlighted in a ring's words,
  where it takes that ring off. Arrow keeps the selection or the word
  at the cursor as the start and puts a line under the bar's buttons,
  "Select the words the arrow points to", Put the arrow and Cancel;
  Put the arrow ends it at the selection or the word at the cursor
  then (words it cannot end at keep it waiting), and Cancel, Esc (before
  the find bar and the dialog) and typing in the text or leaving it
  drop it, nothing written. A right-click on the words of a doodle in
  the field offers Remove ring and Remove arrow for each doodle hanging
  there, below the formats; the words stay.
- **Covered text shows as dots on a grey ground** on the desktop
  (obf-1190, ADR 0062), a dot for each character of its words, on full
  and compact cards, in Sections, in the Note dialog and a Note's own
  window as the text reads, in the reading view and in Sent Items;
  never its words, and a screen reader hears "Covered text, click to
  show". A click on the dots shows the words of that covered text alone,
  where it was clicked, and a second click on them covers them again
  ("Covered text shown, click to cover"); the click is the covered
  text's, never the card's or the text's. They are covered again once
  that text is not drawn there for a frame (the dialog or the window
  closed, another Note shown, the text edited, a card scrolled away)
  and while their window does not have the keyboard or is minimised. In
  the field its words are drawn invisibly on that ground, every
  character there for the cursor, its own `||` dimmed, and show as they
  are while the cursor or the selection lies in them and the field and
  its window have the keyboard. Where only words fit, a window's or a
  dialog's title, a card's name to a screen reader, an Agenda row, a
  Routine's or a Session's name, a Link to… target, a Linked from row,
  the History of a formatted Note and a Sent Item's changes, each
  covered text reads "•••". Cover, the eye crossed out, is last on the
  format bar of the Note's and a Section's text and of Add a part,
  highlighted in covered words, where it takes the cover off; it is
  greyed in a table's cell and changes nothing on a table's line. No
  key covers.
- **A click on a cell of the header row sorts a table being read** by
  its column (obf-1052), as on the phone: on a card, the search's
  included, in a Section, in the reading view, in the Markdown viewer
  and full screen where it is only read: ascending, descending, then as
  written, an arrow in that cell saying which and a screen reader
  hearing "Sorted ascending" or "Sorted descending", in the view only;
  the Note's text stays as written, a card's first 10 rows are the first
  in that order, and the order is forgotten once the table is not drawn.
  The click is the header row's alone, never the card's or the table's,
  which the rows under it keep. In the Note dialog's text as it reads, a
  click on the header row edits the cell, as on any row. Full screen
  where the table is edited, the column's letter offers Show sorted ▸
  with Show sorted ascending, Show sorted descending and Show as
  written, and putting in, moving or deleting a row or column shows the
  rows as written again. On the Note dialog's grid the column's letter
  offers Sort rows ▸ with Sort rows by this column and Sort rows by this
  column, descending, which rewrite the rows in the text, each a step
  of the bar's Undo, none when the rows already stand so. **A column's
  menu keeps to seven entries** (obf-1014): on the grid Insert ▸ (to the
  left, to the right), Move ▸ (left, right), Align ▸ (left, Centre,
  right), Sort rows ▸, Delete column and First column as headings; full
  screen Insert ▸, Move ▸, Delete column, Show sorted ▸ and First column
  as headings. A row's menu stays flat.
- **A drag that starts on a cell selects cells** (obf-1054), as the
  phone's long press does: in a text only read in the Note dialog, in
  the reading view, in the Markdown viewer, on the Note dialog's grid
  (not in the cell being edited, whose field selects its words, the
  cell edited being left as the drag starts) and full screen; never on a
  card, where a drag selects words (obf-1217), nor in the Note dialog's text as it
  reads, a click on which edits it. The cells from the one pressed to
  the one under the pointer, in the rows as they show, are tinted; the
  pointer past the table's edge stays on its last row or column.
  Shift+click selects from the cell selected first to the one clicked,
  one cell where none is, also on a cell of the header row, a link, a
  tag or a box, which then sort, open and tick nothing, as they do for
  a click while cells are selected. A click and a drag that does not
  start on a cell still open, sort, edit and select words as before;
  Shift with the wheel still moves a wide table, keeping the cells
  selected, its bar still moves it too, and a column's border on the
  grid still drags it. Ctrl+C (Cmd on macOS) and Copy in the right-click
  menu of a text only read (obf-1055), and of a cell selected on the
  grid and full screen, put the cells on the clipboard as a table of
  their own, as the table's Copy does: HTML beside Markdown, the first
  row selected its header row, the line marking the first column as
  headings only while that column is selected, each box as it shows,
  one cell as a table of one cell. Where the menu has Find in Note, it takes
  the words of one cell, greyed for more. A click on the table and Esc
  end the selection, each doing nothing else; a press beside the cells,
  on the table's bar too, ends it as well, doing what it does. A
  selection that starts outside a table runs through its cells as
  through the rest of the text and copies as text; Select all selects
  words, never cells.
- **A right-click in a text field opens its menu at the pointer**
  (#253): every field one types into has Cut, Copy, Paste and Select
  all, Cut and Copy greyed without a selection or in a password field,
  Select all in an empty field. With a selection in a formatted text,
  and in the quick note and Add to Note while their format bar shows,
  the menu also has the bar's Bold, Italic, Code, Link and Code block,
  as far as the bar has them (the quick note no Link). A right-click on
  the selection keeps it, and the field keeps the cursor through the
  menu, so nothing it does on losing the cursor happens. Cut, Copy and
  Paste work as their keys do. No spelling entries.
  In the Note dialog and a Note's own window the menu also has
  **Find in Note** (obf-1055, obf-1014) after Paste, greyed without a
  selection: it opens the Note's find bar with the words selected, as
  they read, its lines one line. A text only read there (#255) has Copy,
  Find in Note and Select all, no Paste; in the Markdown viewer the
  entry reads Find, as its ⋮ does. No field outside the Note open
  offers it, and a
  card's right-click stays its ⋮ menu. The find bar has **Search all
  Notes**, an icon button beside ✕, greyed while its field is empty: All
  Notes' search finds its words in the main window.
- **The find bar replaces where the Note is edited** (obf-1180): in
  the Note dialog and a Note's own window, over a Note this Device may
  change, a button before the bar's field ("Find and replace", Ctrl+H;
  Cmd+Option+F on macOS, where Cmd+H hides the app) opens and closes a
  second row under it: the field "Replace with", **Replace** and
  **Replace all**, greyed while no place found lies in a text that may
  change here. Ctrl+H also works while typing in the Note's text, whose
  Backspace it then is not, and opens the bar with the cursor in its
  field while that is empty, else in "Replace with"; without a Note open
  a field keeps it. Replace saves what was typed, replaces the current
  place, or the first after it that may change, and goes on to the next
  place after the words put in; Enter in "Replace with" does the same,
  the field keeping the cursor. Replace all replaces every place in the
  Note's text and in each Section with a field of its own, once each, so
  words that hold the ones found are not replaced again. Each is saved
  at once and is one step of the bar's Undo, Replace all too. A
  Transcript, a Photo Text, a file's name or text and a text only read
  keep their words; the reading view, the Markdown viewer and a Note
  only read have no replace row. A replace that empties a text leaves it
  as it was, as an emptied text always does.
- **The bar of the Note dialog and of a Note's own window counts the
  text** (obf-1180): after Undo, small and in the weak colour, "120
  words · 734 characters" of a Plain Note's text this Device edits,
  following the typing; words are runs between spaces and line breaks
  with a letter or a digit, characters all but line breaks, a box's id
  none. A Note of a kind, a text only read and the reading view show no
  count, and a bar without room for it leaves it out. It is counted again
  only as the text changes.
- **The Outline of a formatted text** (obf-1180): in the same bar,
  before the count, an icon button ("Outline") over a Plain Note's
  formatted text opens a menu listing its headings top first, those of
  the second level indented, as a list of choices (Both apps ▸
  Wording), scrolling where it is long; "No headings yet" while there is
  none. A click on one closes the menu and goes there: the text is
  edited, the cursor before the heading's words, and the heading shows
  at the top, under the format bar. It is read only while the menu is
  open.
- **A selection scrolls while it is dragged** (#256): in every text
  field and in the Note dialog's texts that are only read, while the
  button is held the wheel scrolls and the selection follows the
  pointer, and a drag past the top or bottom edge of the view scrolls by
  itself, faster the further out the pointer is. The selection stays
  when its start scrolls out of view.

### Settings

- **The hotkey is recorded by pressing it** (#283, Q679): Record keys
  beside the Hotkey field reads "Press the keys…" and takes the next
  chord pressed, Ctrl, Alt or both (Cmd on macOS) with a letter, a
  digit, F1 to F12 or Space, as the hotkey, which goes into the field.
  While it records every key is its alone, so none of the app's own
  keys works and the hotkey held lets go of its key; another key waits
  for a chord, and Esc, a click elsewhere or leaving the Settings stops
  it, keeping the hotkey. The field stays for typing a chord, also one
  with Super, which the window does not hear off macOS.
- **The Settings dialog is a short page of groups** (obf-1284), as on
  the phone (Phone ▸ Settings): under the search and the intro line one
  card with a button per group and its sections' names, small and weak,
  under it; a click opens the group's page in the same Page dialog, its
  title the group's name, the arrow back leading to the Settings. The
  desktop's groups: Look (This computer, Units); Agenda and alarms
  (Alarms, Nudges, Agenda); Capture (Quick capture, Quick note, Capture,
  Speech model); Privacy (History); Other features (the row "AI…");
  Help (Tips, Complexity, Send feedback). Code languages left for the
  text format dialog (obf-1285). An
  app link to a section opens its group's page over the Settings, at
  the section.
- **Date format's first choice is "As this computer's region: <date>"**
  (obf-1377), as on the phone (Phone ▸ Settings), the region the system
  reports.
- **The First day of the week is a card under Date format** (obf-1376),
  as on the phone (Phone ▸ Settings), its default "As this computer's
  region: <day>", the region the system reports.
- **A group's page is a column of cards** (draft, #196): each card
  embossed as a Note's, its heading strong on top (This computer, Tips,
  Capture, Alarms, Nudges, Units, Agenda, History, Features, …), its settings
  under it, each with its small weak detail line.
- **A search field sits at the top of the Settings dialog** (#282),
  under its heading, on the band of the desktop's fixed search fields
  (see Dialogs, obf-1088), staying there while the cards, the intro line
  first, scroll under its line; nothing focuses it on opening, so Alt+Left and Esc keep
  leaving, and Ctrl+F while the Settings show puts the cursor into it.
  It finds as on the phone (Phone ▸ Settings): every word typed in a
  setting's label, detail line or, without a label of its own, its
  options' names, in any case, in the app's language, a heading that
  matches finding its card whole. Only the first page has it, and it
  searches every group (obf-1284): in place of the groups' buttons one
  card lists each setting found, its label as a button and under it,
  small and weak, "Group ▸ Section", a click opening the group's page
  at that card. A card drawn as one piece (the row "AI…", Quick
  capture, the speech model, Units, Features) is one
  setting, found by its heading. The intro line goes
  while a search runs, and a search that finds nothing says so in the
  dialog ("No setting matches “…”."), not at the top. ✕ in the field,
  or emptying it, shows the groups again; the search stays into a
  group's page, Send feedback and back, and the Settings open anew with
  the groups.

### Buttons and look

- **Buttons look like buttons** (#218): a rounded rectangle (radius
  8 px) with a tonal fill and a 1 px outline in light and dark, darker
  in light and lighter in dark under the pointer, and pressed or holding
  the keyboard focus a step further with a 2 px ring. The main action of
  a dialog or page (Save, Create, Done, Use, Restore, Continue) is
  on the accent with its text in `on_accent`; Delete, Remove and Move to
  Trash are on the error colour; Cancel and Close in a dialog's action
  row are text buttons without an icon (Design system ▸ Buttons,
  obf-1102); every other button is secondary. The
  text on every fill is at least 4.5:1. Links stay links, entries of a
  menu stay flat, icon-only buttons (⋮, Edit, the view button, the
  format bar) get the same rounded background under the pointer and the
  ring while focused, and badges keep their own look (#192). The look
  lives in `theme.rs`; a screen takes `theme::primary` or
  `theme::destructive` for the two emphasised kinds, and
  `theme::checkbox` (or `theme::square_boxes`) for a checkbox, whose
  box stays square, not round as a radio button.
- **The theme is picked in View ▸ Theme** (draft, #196): System, Light
  or Dark, kept on this computer. The question marks move in parallax
  as on the phone, but the desktop reads no "remove animations"
  setting yet, so its parallax never stops.
- **On the desktop the green "!" comes with a pointer's click**
  (obf-1143): a button clicked with the mouse, of egui's own or the
  design set's, the "+" and icon buttons among them, shows Material's
  priority_high in green above the pointer, 1.6 times its height above
  the click as on the phone, kept inside the window, over the Note
  dialog, the modal dialogs and the menus, in the Note windows, the
  Markdown viewers and the capture popup too. A card, a row (a Frog's,
  a Tally entry's, a Session's pick), a chip, a checkbox, a switch and
  a menu's entry show none, nor does a click by the keyboard or a
  screen reader, which has no pointer to stand above. As the parallax,
  it always grows and fades, the desktop reading no "remove
  animations". "Show taps", the phone's words, is a switch in
  Settings ▸ This computer, the desktop having no Look card, after Text
  size; it is kept on this computer only, as the phone keeps it.

### Notifications

- **The desktop's notifications are the system's** (draft, #196), for
  as long as the app runs, in the tray too: on Linux and Windows an
  alarm offers Done, Snooze, Not today and "Open Old Brain Fix" (#269),
  as Windows toasts and some Linux desktops show only a few buttons;
  Snooze shows it again in place with 10 min, 30 min and 1 h, and Not
  today with Skip and Tomorrow, under "Skip it, or tomorrow at the same
  time?", Tomorrow only for an Occurrence of today or later. On macOS it
  has no buttons; there is no full-screen alarm. A click on the Nudge
  opens the window on Unsorted, in place of the phone's Nudge screen.
- **A click on a notification brings the window before the other apps
  and opens what it is about** (obf-1039), on Linux, Windows and macOS
  alike, the body or "Open Old Brain Fix" alike, and the notification
  goes. A Reminder's or Routine's opens the Agenda with that Occurrence
  scrolled into view and outlined in the accent colour: today's row, a
  later day's, else its Routine in the Missed Summary. Listed nowhere,
  as one Done or skipped meanwhile, the Agenda opens with "Already
  done" or "Skipped" at the top; one still open that no day shows, as a
  weekly one of yesterday, opens its Note dialog over the Agenda, its
  Due line answering it. Done, Snooze and Not today are in the
  row's ⋮ and right-click menu; Done also is its box. The outline goes
  once the Agenda is left. The Note open is kept and closed first; a
  Routine editor or Tally form stays over the Agenda with its draft. The
  Catch-up Notification's click opens the Agenda, the Nudge's Unsorted.
- **Every click on a notification is traced** (obf-1039): when, the
  notification's kind and ids, the button, whether the window showed or
  waited in the tray, and where it went, never a Note's text; the last
  eight, in memory while the app runs. Send feedback offers them as
  "Notification clicks", ticked, while there are any.

### What the desktop does not have

- **No App Lock, no Area Locks, no Calendar** (draft, #196): the
  desktop has no App Lock and no Area Locks, so nothing on it is Masked
  and Grooming asks for no PIN before it searches (obf-1209);
  no Calendar page and no appointments on the Agenda; no camera, photos
  coming from a file, the clipboard or a drop. The laws of Both apps
  about these hold where they arise and ask nothing of the desktop
  otherwise.
