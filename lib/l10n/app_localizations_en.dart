// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Old Brain Fix';

  @override
  String get noNotesYet => 'Nothing captured yet.';

  @override
  String get captureTooltip => 'Capture a Note';

  @override
  String get captureHint => 'What\'s on your mind?';

  @override
  String get capturePhotoHint => 'A few words about it (optional)';

  @override
  String get photo => 'Photo';

  @override
  String get voice => 'Voice';

  @override
  String get gallery => 'Gallery';

  @override
  String get paste => 'Paste';

  @override
  String get pasteEmpty =>
      'Nothing to paste: the clipboard holds no text and no picture.';

  @override
  String get text => 'Text';

  @override
  String get captureFanEditor => 'Editor';

  @override
  String get captureFanClose => 'Close';

  @override
  String get captureLongPressHint => 'write a Note at once';

  @override
  String get captureLongPressAction => 'Write a Note at once';

  @override
  String get photoMissing => 'Photo not on this device';

  @override
  String morePhotos(int count) {
    return '+$count';
  }

  @override
  String get save => 'Save';

  @override
  String get dismissAnnouncement => 'Dismiss';

  @override
  String get areasTitle => 'Areas';

  @override
  String get noAreasYet => 'No Areas yet. Tap + to make one.';

  @override
  String get noTopicsYet =>
      'No Topics yet. Notes can sit in the Area itself, or tap + to make a Topic.';

  @override
  String get newArea => 'New Area';

  @override
  String get rearrangeAreas => 'Rearrange';

  @override
  String get rearrangeDone => 'Done';

  @override
  String get newTopic => 'New Topic';

  @override
  String get nameHint => 'Name';

  @override
  String get cancel => 'Cancel';

  @override
  String get create => 'Create';

  @override
  String get rename => 'Rename';

  @override
  String get areaNameTaken => 'Another Area is called so already.';

  @override
  String get topicNameTaken =>
      'Another Topic of this Area is called so already.';

  @override
  String get delete => 'Delete';

  @override
  String get areaLook => 'Colour and icon';

  @override
  String get topicLook => 'Icon';

  @override
  String get colourHeading => 'Colour';

  @override
  String get iconHeading => 'Icon';

  @override
  String get noColour => 'No colour';

  @override
  String get noIcon => 'No icon';

  @override
  String areaColourName(String colour) {
    String _temp0 = intl.Intl.selectLogic(colour, {
      'c620E1C': 'Dark wine red',
      'cC62828': 'Red',
      'cFF8A65': 'Salmon',
      'cFF9999': 'Light pink',
      'c993300': 'Rust',
      'cEF6C00': 'Orange',
      'cF9A825': 'Amber',
      'cD1B275': 'Sand',
      'c544B1C': 'Dark olive',
      'c9E9D24': 'Olive',
      'cD9D4BF': 'Cream',
      'c669900': 'Grass green',
      'cAED581': 'Light green',
      'c1B5E20': 'Dark green',
      'c2E7D32': 'Green',
      'c33E600': 'Bright green',
      'c2A4633': 'Fir green',
      'c8CBAAB': 'Sage green',
      'c00838F': 'Petrol',
      'c00EBC4': 'Turquoise',
      'c1565C0': 'Blue',
      'c4FC3F7': 'Light blue',
      'c283593': 'Dark blue',
      'c8C75FF': 'Blue violet',
      'cB2A6F2': 'Lavender',
      'c6A1B9A': 'Purple',
      'cC8BFD9': 'Pale lilac',
      'c462A46': 'Aubergine',
      'cFF1AD9': 'Bright pink',
      'cBA68C8': 'Orchid',
      'cAD1457': 'Raspberry',
      'cF06292': 'Pink',
      'cF2A6CC': 'Pale pink',
      'c202020': 'Black',
      'c8D6E63': 'Brown',
      'c546E7A': 'Blue grey',
      'other': 'Colour',
    });
    return '$_temp0';
  }

  @override
  String get ownEmoji => 'Your own emoji';

  @override
  String get ownEmojiHint => 'Type or paste one emoji';

  @override
  String get ownEmojiRefused => 'Only a single emoji can be the symbol.';

  @override
  String iconName(String icon) {
    String _temp0 = intl.Intl.selectLogic(icon, {
      'home': 'Home',
      'kitchen': 'Fridge',
      'cleaning': 'Broom',
      'laundry': 'Washing machine',
      'bed': 'Bed',
      'repairs': 'Spanner',
      'garden': 'Garden',
      'sofa': 'Sofa',
      'chair': 'Chair',
      'bath': 'Bath',
      'shower': 'Shower',
      'toilet': 'Toilet',
      'door': 'Door',
      'window': 'Window',
      'stairs': 'Stairs',
      'heating': 'Thermometer',
      'water': 'Water',
      'plug': 'Plug',
      'recycling': 'Recycling',
      'tools': 'Tools',
      'painting': 'Paint roller',
      'ironing': 'Iron',
      'tv': 'TV',
      'flats': 'Block of flats',
      'lock': 'Lock',
      'boxes': 'Box',
      'food': 'Knife and fork',
      'coffee': 'Cup',
      'cake': 'Cake',
      'pizza': 'Pizza',
      'burger': 'Burger',
      'icecream': 'Ice cream',
      'bread': 'Croissant',
      'egg': 'Egg',
      'wine': 'Wine glass',
      'beer': 'Beer',
      'soup': 'Soup',
      'grill': 'Barbecue',
      'cookie': 'Cookie',
      'health': 'Heart',
      'doctor': 'Medical cross',
      'medication': 'Medicine',
      'relax': 'Lotus flower',
      'sport': 'Dumbbell',
      'running': 'Running',
      'cycling': 'Cycling',
      'heartbeat': 'Heartbeat',
      'vaccine': 'Vaccination',
      'wheelchair': 'Wheelchair',
      'walking': 'Walking',
      'sleep': 'Moon',
      'eye': 'Eye',
      'ear': 'Ear',
      'plaster': 'Plaster',
      'hands': 'Washing hands',
      'meditation': 'Meditation',
      'money': 'Piggy bank',
      'shopping': 'Shopping trolley',
      'bank': 'Bank',
      'receipt': 'Receipt',
      'gift': 'Present',
      'card': 'Bank card',
      'cash': 'Banknotes',
      'wallet': 'Wallet',
      'bag': 'Shopping bag',
      'shop': 'Shop',
      'growth': 'Rising line',
      'percent': 'Percent',
      'insurance': 'Shield',
      'contract': 'Handshake',
      'diamond': 'Diamond',
      'clothes': 'Clothes hanger',
      'ticket': 'Ticket',
      'family': 'Family',
      'kids': 'Child',
      'meetings': 'Group',
      'party': 'Party',
      'phone': 'Mobile phone',
      'mail': 'Envelope',
      'person': 'Person',
      'friends': 'Two people',
      'oldpeople': 'Old person',
      'pram': 'Pram',
      'chat': 'Speech bubble',
      'call': 'Phone receiver',
      'smile': 'Smiling face',
      'help': 'Hand with heart',
      'church': 'Church',
      'mosque': 'Mosque',
      'synagogue': 'Synagogue',
      'temple': 'Temple',
      'globe': 'Globe',
      'pets': 'Paw',
      'plants': 'Flower',
      'sun': 'Sun',
      'beetle': 'Beetle',
      'bird': 'Bird',
      'rabbit': 'Rabbit',
      'fish': 'Fish',
      'tree': 'Tree',
      'grass': 'Grass',
      'leaf': 'Leaf',
      'farm': 'Tractor',
      'mountain': 'Mountains',
      'sea': 'Waves',
      'snow': 'Snowflake',
      'cloud': 'Cloud',
      'storm': 'Thunderstorm',
      'volcano': 'Volcano',
      'car': 'Car',
      'travel': 'Plane',
      'bus': 'Bus',
      'train': 'Train',
      'boat': 'Ship',
      'beach': 'Beach umbrella',
      'map': 'Map',
      'hotel': 'Hotel bed',
      'motorbike': 'Motorbike',
      'scooter': 'Scooter',
      'lorry': 'Lorry',
      'campervan': 'Van',
      'rocket': 'Rocket',
      'luggage': 'Suitcase',
      'rucksack': 'Rucksack',
      'compass': 'Compass',
      'pin': 'Place marker',
      'signpost': 'Signpost',
      'fuel': 'Petrol pump',
      'parking': 'Parking',
      'anchor': 'Anchor',
      'castle': 'Castle',
      'idcard': 'ID card',
      'lights': 'Traffic light',
      'work': 'Briefcase',
      'school': 'Graduation cap',
      'computer': 'Laptop',
      'book': 'Book',
      'science': 'Lab flask',
      'idea': 'Light bulb',
      'code': 'Code',
      'document': 'Document',
      'event': 'Calendar page',
      'folder': 'Folder',
      'clip': 'Paper clip',
      'pencil': 'Pencil',
      'calculator': 'Calculator',
      'printer': 'Printer',
      'clock': 'Clock',
      'chart': 'Bar chart',
      'factory': 'Factory',
      'law': 'Judge’s hammer',
      'microscope': 'Microscope',
      'megaphone': 'Megaphone',
      'languages': 'Languages',
      'maths': 'Sum sign',
      'robot': 'Robot',
      'music': 'Music note',
      'photo': 'Camera',
      'movie': 'Film clapper',
      'games': 'Game controller',
      'art': 'Paint palette',
      'crafts': 'Paintbrush',
      'hiking': 'Hiking',
      'football': 'Football',
      'piano': 'Piano',
      'headphones': 'Headphones',
      'microphone': 'Microphone',
      'radio': 'Radio',
      'theatre': 'Theatre masks',
      'museum': 'Museum',
      'puzzle': 'Puzzle piece',
      'dice': 'Dice',
      'scissors': 'Scissors',
      'basketball': 'Basketball',
      'tennis': 'Tennis',
      'volleyball': 'Volleyball',
      'golf': 'Golf',
      'swimming': 'Swimming',
      'sailing': 'Sailing boat',
      'surfing': 'Surfing',
      'skiing': 'Skiing',
      'martialarts': 'Martial arts',
      'fishing': 'Fish hook',
      'nightout': 'Drink and music',
      'trophy': 'Trophy',
      'racing': 'Chequered flag',
      'star': 'Star',
      'flag': 'Flag',
      'bolt': 'Lightning bolt',
      'key': 'Key',
      'brain': 'Head with cogwheel',
      'bell': 'Bell',
      'warning': 'Warning',
      'question': 'Question mark',
      'magic': 'Sparkles',
      'hourglass': 'Hourglass',
      'bookmark': 'Bookmark',
      'fire': 'Fire',
      'heartbroken': 'Broken heart',
      'award': 'Award',
      'pushpin': 'Drawing pin',
      'other': 'Icon',
    });
    return '$_temp0';
  }

  @override
  String get iconThemeHome => 'Home';

  @override
  String get iconThemeFood => 'Food and drink';

  @override
  String get iconThemeHealth => 'Health and fitness';

  @override
  String get iconThemeMoney => 'Money and shopping';

  @override
  String get iconThemePeople => 'People';

  @override
  String get iconThemeAnimals => 'Animals and nature';

  @override
  String get iconThemeTravel => 'Travel';

  @override
  String get iconThemeWork => 'Work and school';

  @override
  String get iconThemeHobby => 'Hobbies';

  @override
  String get iconThemeSigns => 'Signs';

  @override
  String deleteAreaQuestion(String name) {
    return 'Delete the Area “$name”?';
  }

  @override
  String deleteTopicQuestion(String name) {
    return 'Delete the Topic “$name”?';
  }

  @override
  String get topicsGoToo => 'Its Topics are deleted with it.';

  @override
  String notesInside(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notes inside.',
      one: '1 Note inside.',
    );
    return '$_temp0';
  }

  @override
  String get whereNotesGo => 'Where should they go?';

  @override
  String get areaDeletingStarted => 'Being deleted…';

  @override
  String areaDeleting(int moved, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Being deleted: $moved of $count Notes moved',
      one: 'Being deleted: $moved of 1 Note moved',
    );
    return '$_temp0';
  }

  @override
  String get areaDeleteFailed => 'The Area could not be deleted.';

  @override
  String get areaDeleteFailedTitle => 'Area not deleted';

  @override
  String get areaDeleteFailedCause => 'Not all of its Notes could be moved.';

  @override
  String get areaDeleteFailedFix =>
      'The Notes already moved stay where they went. Delete the Area again to move the rest.';

  @override
  String get moveToUnsorted => 'Move to Unsorted';

  @override
  String moveToArea(String area) {
    return 'Move to “$area”';
  }

  @override
  String get unsorted => 'Unsorted';

  @override
  String get fileInto => 'File into…';

  @override
  String get fileIntoFilterHint => 'Filter Areas and Topics';

  @override
  String get fileIntoRecent => 'Filed into recently';

  @override
  String get fileIntoNewArea => 'New Area…';

  @override
  String get fileIntoNewTopic => 'New Topic…';

  @override
  String get fileIntoUnfold => 'Show its Topics';

  @override
  String get fileIntoFold => 'Hide its Topics';

  @override
  String get mergeIntoUnfold => 'Show its Notes';

  @override
  String get mergeIntoFold => 'Hide its Notes';

  @override
  String get fileIntoNoMatch => 'No Area or Topic matches.';

  @override
  String get firstStartTitle => 'Welcome to Old Brain Fix';

  @override
  String get firstStartIntro => 'How does Old Brain Fix start on this Device?';

  @override
  String get firstStartNew => 'New to Old Brain Fix';

  @override
  String get firstStartNewDetail => 'Start with a set of Areas to pick from.';

  @override
  String get firstStartDevice => 'Add a Device of mine';

  @override
  String get firstStartDeviceDetail =>
      'Old Brain Fix runs on another Device of yours. Pair with it, and everything comes over.';

  @override
  String get hostContinue => 'Continue';

  @override
  String get starterSetTitle => 'Pick your Areas';

  @override
  String get starterSetIntro =>
      'Here is a start. Untick what you don\'t need — you can change everything later.';

  @override
  String get starterSetDone => 'Start';

  @override
  String get starterHousehold => 'Household';

  @override
  String get starterKitchen => 'Kitchen';

  @override
  String get starterGarden => 'Garden';

  @override
  String get starterCleaning => 'Cleaning';

  @override
  String get starterWork => 'Work';

  @override
  String get starterMeetings => 'Meetings';

  @override
  String get starterToSortOut => 'To sort out';

  @override
  String get starterCar => 'Car';

  @override
  String get starterService => 'Service';

  @override
  String get starterRepairs => 'Repairs';

  @override
  String get starterHealth => 'Health';

  @override
  String get starterDoctor => 'Doctor';

  @override
  String get starterMedication => 'Medication';

  @override
  String get searchAllHint => 'Search all Notes';

  @override
  String get searchAreaHint => 'Search this Area';

  @override
  String get searchTopicHint => 'Search this Topic';

  @override
  String get clearSearch => 'Clear search';

  @override
  String searchFilterKeep(String filter) {
    return 'Keep: $filter';
  }

  @override
  String searchFilterLeaveOut(String filter) {
    return 'Leave out: $filter';
  }

  @override
  String get searchFilterKind => 'Kind';

  @override
  String get searchFilterArea => 'Area';

  @override
  String get searchFilterTopic => 'Topic';

  @override
  String get searchFilterTag => 'Tag';

  @override
  String get searchFilterSuggestions => 'Search filters';

  @override
  String get nothingFound => 'No Note matches.';

  @override
  String findingsMore(int count) {
    return '+$count more';
  }

  @override
  String get sideBySide => 'Side by side';

  @override
  String get sideBySideOff => 'One below the other';

  @override
  String get sideBySideNow => 'Now';

  @override
  String get pageTurnSideways => 'Turn sideways';

  @override
  String get pageTurnUpright => 'Turn upright';

  @override
  String get findInNote => 'Find in Note';

  @override
  String findCount(int at, int count) {
    return '$at of $count';
  }

  @override
  String get findNone => 'Not in this Note';

  @override
  String get findPrevious => 'Previous place found';

  @override
  String get findNext => 'Next place found';

  @override
  String get findClose => 'Close the find bar';

  @override
  String get noNotesHere => 'No Notes here yet. Tap + to add one.';

  @override
  String get noteTitle => 'Note';

  @override
  String get importance => 'Importance';

  @override
  String get importanceUnimportant => 'Unimportant';

  @override
  String get importanceNormal => 'Normal';

  @override
  String get importanceImportant => 'Important';

  @override
  String get capturedHeading => 'Captured';

  @override
  String get amend => 'Add to Note';

  @override
  String get amendHint => 'What\'s new?';

  @override
  String get addAPart => 'Add a part';

  @override
  String get add => 'Add';

  @override
  String get editorGroupThisNote => 'This Note';

  @override
  String get editorGroupTidy => 'Tidy';

  @override
  String get moveToTrash => 'Move to trash';

  @override
  String get trashTitle => 'Trash';

  @override
  String get trashEmpty => 'The trash is empty.';

  @override
  String get trashEmptyNow => 'Empty the trash now';

  @override
  String trashEmptyNotes(int notes) {
    String _temp0 = intl.Intl.pluralLogic(
      notes,
      locale: localeName,
      other: 'Delete $notes Notes for good? They can\'t come back.',
      one: 'Delete 1 Note for good? It can\'t come back.',
    );
    return '$_temp0';
  }

  @override
  String trashEmptyRoutines(int routines) {
    String _temp0 = intl.Intl.pluralLogic(
      routines,
      locale: localeName,
      other: 'Delete $routines Routines for good? They can\'t come back.',
      one: 'Delete 1 Routine for good? It can\'t come back.',
    );
    return '$_temp0';
  }

  @override
  String trashEmptyBoth(int notes, int routines) {
    String _temp0 = intl.Intl.pluralLogic(
      notes,
      locale: localeName,
      other: '$notes Notes',
      one: '1 Note',
    );
    String _temp1 = intl.Intl.pluralLogic(
      routines,
      locale: localeName,
      other: '$routines Routines',
      one: '1 Routine',
    );
    return 'Delete $_temp0 and $_temp1 for good? They can\'t come back.';
  }

  @override
  String get deleteForGood => 'Delete for good';

  @override
  String get trashEmptyFailed => 'The trash could not be emptied.';

  @override
  String get trashEmptyFailedTitle => 'Trash not emptied';

  @override
  String get trashEmptyFailedCause =>
      'The Notes in the trash could not be deleted for good.';

  @override
  String get trashEmptyFailedFix =>
      'What was not deleted stays in the trash. Try again.';

  @override
  String get restore => 'Restore';

  @override
  String goneIn(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Deleted for good in $count days',
      one: 'Deleted for good in 1 day',
      zero: 'Deleted for good within a day',
    );
    return '$_temp0';
  }

  @override
  String get trashThem => 'Move to trash';

  @override
  String get orderByImportance => 'Order by Importance';

  @override
  String get orderByTime => 'Order by time';

  @override
  String get hideUnimportant => 'Hide unimportant Notes';

  @override
  String get showUnimportant => 'Show unimportant Notes';

  @override
  String get addHere => 'Add here';

  @override
  String get addFanNote => 'Note';

  @override
  String get newChecklist => 'New Checklist';

  @override
  String get newShoppingList => 'New Shopping List';

  @override
  String get newTally => 'New Tally';

  @override
  String get newFrog => 'New Frog';

  @override
  String get kindName => 'Name';

  @override
  String get kindNameMissing => 'Give it a name.';

  @override
  String get topicChoice => 'Topic';

  @override
  String get mergeInto => 'Merge into…';

  @override
  String get noOtherNotes => 'There is no other Note to merge into.';

  @override
  String get addToNote => 'Add to Note…';

  @override
  String get addToNoteRecent => 'Added to recently';

  @override
  String get noNoteToAddTo => 'There is no Note to add to.';

  @override
  String get locationExplainTitle => 'Remember where you were?';

  @override
  String get locationExplainBody =>
      'Old Brain Fix can note where you are when you capture a Note, so “nees mor sauce” still makes sense days later. Name your own places, like Home or Work, and a Note says “Home” instead of coordinates. The place goes only where its Note goes: to your own Devices, and to the people of a Shared Area you file the Note in. Never to anyone else.';

  @override
  String get notNow => 'Not now';

  @override
  String get allowLocation => 'Allow';

  @override
  String get locationNotAllowed =>
      'Old Brain Fix may not use your location, so it cannot tell where you are.';

  @override
  String get locationUnknown => 'The phone could not find out where you are.';

  @override
  String get namedPlacesTitle => 'Named Places';

  @override
  String get noNamedPlacesYet =>
      'No Named Places yet. Go to a spot like Home or Work and tap + to name it.';

  @override
  String get newNamedPlace => 'Name this place';

  @override
  String get editNamedPlace => 'Rename or resize';

  @override
  String get namedPlaceHint => 'Name, like Home';

  @override
  String get radiusHeading => 'Counts within';

  @override
  String radiusMetres(int metres) {
    return '$metres m';
  }

  @override
  String deleteNamedPlaceQuestion(String name) {
    return 'Delete the Named Place “$name”?';
  }

  @override
  String get deleteNamedPlaceDetail =>
      'Notes captured there show their coordinates again.';

  @override
  String get agendaToday => 'Today';

  @override
  String get agendaTomorrow => 'Tomorrow';

  @override
  String get nothingToday =>
      'Nothing due today. Capture a thought from the Dashboard.';

  @override
  String agendaDay(DateTime day) {
    final intl.DateFormat dayDateFormat = intl.DateFormat(
      'EEEE, d MMM',
      localeName,
    );
    final String dayString = dayDateFormat.format(day);

    return '$dayString';
  }

  @override
  String agendaDayFolded(String day, int count) {
    return '$day · $count';
  }

  @override
  String get nothingPlanned => 'Nothing planned';

  @override
  String get justCaptured => 'Just captured';

  @override
  String get allNotesTitle => 'All Notes';

  @override
  String get sidebarAgenda => 'Agenda';

  @override
  String get newRoutineTooltip => 'New Routine or Reminder';

  @override
  String get routineOrReminder => 'Routine, Reminder, Frog or Session';

  @override
  String get routine => 'Routine';

  @override
  String get reminder => 'Reminder';

  @override
  String get remindMe => 'Remind me…';

  @override
  String get spawnSession => 'Session…';

  @override
  String get newRoutine => 'New Routine';

  @override
  String get newReminder => 'New Reminder';

  @override
  String get routineWhatHint => 'What is to be done?';

  @override
  String get fromNote => 'From the Note';

  @override
  String get noteGone => 'The Note is gone';

  @override
  String get scheduleSentenceLabel => 'When';

  @override
  String get scheduleSentenceHint => 'Every day at 08:00';

  @override
  String get scheduleSentenceUnknown =>
      'Marked words are not understood and change nothing.';

  @override
  String get scheduleSentenceAdvanced => 'Switch to Simple to type.';

  @override
  String quickInAnHour(String time) {
    return 'In 1 h, $time';
  }

  @override
  String quickTonight(String time) {
    return 'Tonight $time';
  }

  @override
  String quickTomorrow(String time) {
    return 'Tomorrow $time';
  }

  @override
  String quickInAWeek(String time) {
    return 'In a week, $time';
  }

  @override
  String get scheduleSimple => 'Simple';

  @override
  String get scheduleAdvanced => 'Advanced';

  @override
  String get repeatOnce => 'Once';

  @override
  String get repeatEvery => 'Every …';

  @override
  String get repeatWeekdays => 'Weekdays';

  @override
  String get repeatMonthDay => 'Monthly on a day';

  @override
  String get repeatMonthWeekday => 'Monthly on a weekday';

  @override
  String get dayOfMonthLabel => 'Day of the month';

  @override
  String get monthDaySkipped => 'Months without this day are skipped.';

  @override
  String get whichInMonthLabel => 'Which one in the month';

  @override
  String nthOption(String which) {
    String _temp0 = intl.Intl.selectLogic(which, {
      '1': 'First',
      '2': 'Second',
      '3': 'Third',
      '4': 'Fourth',
      'other': 'Last',
    });
    return '$_temp0';
  }

  @override
  String get weekdayLabel => 'Weekday';

  @override
  String get endsLabel => 'Ends';

  @override
  String get endNever => 'Never';

  @override
  String get endOnDay => 'On a day';

  @override
  String get endAfterCount => 'After a number of times';

  @override
  String get endLastDay => 'Last day';

  @override
  String get endCountLabel => 'How many times';

  @override
  String get endCountExplain => 'Each time of day counts separately.';

  @override
  String unitTimes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'times',
      one: 'time',
    );
    return '$_temp0';
  }

  @override
  String get everyLabel => 'Every';

  @override
  String get fewer => 'Fewer';

  @override
  String get more => 'More';

  @override
  String unitMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'minutes',
      one: 'minute',
    );
    return '$_temp0';
  }

  @override
  String unitHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'hours',
      one: 'hour',
    );
    return '$_temp0';
  }

  @override
  String unitDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'days',
      one: 'day',
    );
    return '$_temp0';
  }

  @override
  String unitWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'weeks',
      one: 'week',
    );
    return '$_temp0';
  }

  @override
  String unitMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'months',
      one: 'month',
    );
    return '$_temp0';
  }

  @override
  String unitYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'years',
      one: 'year',
    );
    return '$_temp0';
  }

  @override
  String get startsOn => 'Starts';

  @override
  String get onDay => 'On';

  @override
  String get timesHeading => 'Times of day';

  @override
  String get allDay => 'All day';

  @override
  String get addTime => 'Add a time';

  @override
  String removeTime(String time) {
    return 'Remove $time';
  }

  @override
  String get rruleLabel => 'Repeat rule (RRULE)';

  @override
  String get rruleHelper =>
      'Leave empty for once. Example: FREQ=MONTHLY;BYDAY=1MO';

  @override
  String rruleInvalid(String detail) {
    return 'Not a rule this app understands: $detail';
  }

  @override
  String get nextOccurrences => 'Next';

  @override
  String get neverDue => 'This never comes up.';

  @override
  String get deleteRoutineQuestion =>
      'Delete this Routine? It stays in the trash for 30 days. Its Note stays.';

  @override
  String get deleteReminderQuestion =>
      'Delete this Reminder? It stays in the trash for 30 days. Its Note stays.';

  @override
  String get routinesHeading => 'Routines and Reminders';

  @override
  String everyNDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count days',
      one: 'Every day',
    );
    return '$_temp0';
  }

  @override
  String everyNWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count weeks',
      one: 'Every week',
    );
    return '$_temp0';
  }

  @override
  String everyNMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count months',
      one: 'Every month',
    );
    return '$_temp0';
  }

  @override
  String everyNYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count years',
      one: 'Every year',
    );
    return '$_temp0';
  }

  @override
  String onWeekdays(String days) {
    return 'Every $days';
  }

  @override
  String onceOn(String date) {
    return 'Once, $date';
  }

  @override
  String ruleSummary(String rule) {
    return 'Rule: $rule';
  }

  @override
  String everyMonthOnDay(int count, int day) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count months on day $day',
      one: 'Every month on day $day',
    );
    return '$_temp0';
  }

  @override
  String everyMonthOnNth(int count, String nth, String weekday) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Every $count months on the $nth $weekday',
      one: 'Every month on the $nth $weekday',
    );
    return '$_temp0';
  }

  @override
  String nthWord(String which) {
    String _temp0 = intl.Intl.selectLogic(which, {
      '1': 'first',
      '2': 'second',
      '3': 'third',
      '4': 'fourth',
      'other': 'last',
    });
    return '$_temp0';
  }

  @override
  String repeatUntil(String repeat, String date) {
    return '$repeat, until $date';
  }

  @override
  String repeatCount(int count, String repeat) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$repeat, $count times',
      one: '$repeat, once',
    );
    return '$_temp0';
  }

  @override
  String get markDone => 'Done';

  @override
  String get notFiled => 'Not filed';

  @override
  String get alarmChannel => 'Routines and Reminders';

  @override
  String get snooze => 'Snooze';

  @override
  String get snoozeQuestion => 'Remind me again in …';

  @override
  String get snooze10 => '10 min';

  @override
  String get snooze30 => '30 min';

  @override
  String get snooze60 => '1 h';

  @override
  String snoozeHours(int hours) {
    return '$hours h';
  }

  @override
  String get snoozeLevel => 'Snooze choices';

  @override
  String get snoozeLevelDetail =>
      'How long Snooze waits. Longer choices help when you put something off until the evening.';

  @override
  String get snoozeLevelNormal => 'Normal';

  @override
  String get snoozeLevelLazy => 'Lazy';

  @override
  String get snoozeLevelDepression => 'Depression';

  @override
  String snoozeLevelChoice(String level, String choices) {
    return '$level: $choices';
  }

  @override
  String get notToday => 'Not today';

  @override
  String get editSchedule => 'Edit schedule';

  @override
  String get notTodayQuestion => 'Skip it, or tomorrow at the same time?';

  @override
  String get skip => 'Skip';

  @override
  String get notTodayTomorrow => 'Tomorrow';

  @override
  String get occurrenceSkipped => 'Skipped';

  @override
  String get occurrenceTomorrowInstead => 'The day after instead';

  @override
  String get occurrenceFromDayBefore => 'From the day before';

  @override
  String get notificationAlreadyDone => 'Already done';

  @override
  String get notificationSkipped => 'Skipped';

  @override
  String get alarmsBanner =>
      'Alarms may come late or not at all: a permission is missing. Tap to fix it.';

  @override
  String get setupTitle => 'Set up alarms';

  @override
  String setupStep(int step, int count) {
    return 'Step $step of $count';
  }

  @override
  String get setupAllow => 'Allow';

  @override
  String get setupGranted => 'Allowed';

  @override
  String get setupNext => 'Next';

  @override
  String get setupDone => 'Done';

  @override
  String get permNotifications => 'Notifications';

  @override
  String get permNotificationsWhy =>
      'Routines and Reminders show up as notifications. Tick them off as Done or snooze them right there, even on the lock screen.';

  @override
  String get permExactAlarms => 'Alarms on the minute';

  @override
  String get permExactAlarmsWhy =>
      'Without this, Android may bring an alarm up to a quarter of an hour late. Turn it on for Old Brain Fix on the page that opens.';

  @override
  String get permFullScreen => 'Full-screen alarms';

  @override
  String get permFullScreenWhy =>
      'Lets a Routine you keep ignoring turn into a full-screen alarm you can\'t miss, if you switch that on for it. Turn it on for Old Brain Fix on the page that opens.';

  @override
  String get permAlarms => 'Alarms';

  @override
  String get permAlarmsWhy =>
      'Lets a Routine you keep ignoring turn into an alarm that rings through silent mode and Focus, if you switch that on for it. Allow it in the dialog that opens, or for Old Brain Fix in Settings.';

  @override
  String get catchUpTitle => 'Missed while the phone was off';

  @override
  String get catchUpOne => 'One alarm was Missed. Open the app to see it.';

  @override
  String catchUpMany(String count) {
    return '$count alarms were Missed. Open the app to see them.';
  }

  @override
  String get missedTitle => 'Missed';

  @override
  String missedTimes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count times',
      one: 'once',
    );
    return '$_temp0';
  }

  @override
  String missedMore(int count) {
    return 'and $count more';
  }

  @override
  String get missedSeen => 'Seen';

  @override
  String get renagHeading => 'Re-nag';

  @override
  String renagSummary(int minutes) {
    return 'Rings again every $minutes min until Done';
  }

  @override
  String get renagExplain =>
      'An ignored alarm rings again at this interval until it is Done or snoozed, or until the next one is due; then it counts as Missed. A Reminder stops at midnight.';

  @override
  String get renagThis => 'This one';

  @override
  String get renagDevice => 'Default on this phone';

  @override
  String renagDeviceDefault(int minutes) {
    return 'Default ($minutes min)';
  }

  @override
  String renagMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get ringChannel => 'Full-screen alarms';

  @override
  String get escalatedChannel => 'Escalated alarms';

  @override
  String get quietChannel => 'Routines and Reminders in the Quiet Hours';

  @override
  String get quietToday => 'Quiet today';

  @override
  String get quietDayLine => 'Quiet day until midnight';

  @override
  String get endQuietDay => 'End quiet day';

  @override
  String get agendaPlus => 'New Reminder, Routine or Session';

  @override
  String get quietDayEnd => 'End';

  @override
  String get headsUpChannel => 'Heads-ups';

  @override
  String get headsUpsHeading => 'Heads-ups';

  @override
  String get addHeadsUp => 'Add heads-up';

  @override
  String get removeHeadsUp => 'Remove heads-up';

  @override
  String get headsUpCustom => 'Custom…';

  @override
  String get headsUpCustomTitle => 'Custom heads-up';

  @override
  String get headsUpCustomCount => 'How long before';

  @override
  String headsUpCustomRange(int most) {
    return 'From 1 to $most.';
  }

  @override
  String headsUpMinutesBefore(int minutes) {
    return '$minutes min before';
  }

  @override
  String headsUpHoursBefore(int hours) {
    return '$hours h before';
  }

  @override
  String headsUpHoursMinutesBefore(int hours, int minutes) {
    return '$hours h $minutes min before';
  }

  @override
  String headsUpDaysBefore(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days before',
      one: '1 day before',
    );
    return '$_temp0';
  }

  @override
  String headsUpWeeksBefore(int weeks) {
    String _temp0 = intl.Intl.pluralLogic(
      weeks,
      locale: localeName,
      other: '$weeks weeks before',
      one: '1 week before',
    );
    return '$_temp0';
  }

  @override
  String headsUpInMinutes(int minutes) {
    return 'in $minutes min';
  }

  @override
  String headsUpInHours(int hours) {
    return 'in $hours h';
  }

  @override
  String headsUpInHoursMinutes(int hours, int minutes) {
    return 'in $hours h $minutes min';
  }

  @override
  String headsUpInDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'in $days days',
      one: 'in 1 day',
    );
    return '$_temp0';
  }

  @override
  String headsUpInWeeks(int weeks) {
    String _temp0 = intl.Intl.pluralLogic(
      weeks,
      locale: localeName,
      other: 'in $weeks weeks',
      one: 'in 1 week',
    );
    return '$_temp0';
  }

  @override
  String get escalationHeading => 'Escalation';

  @override
  String get escalationOff => 'Off: it only Re-nags';

  @override
  String escalationSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Full-screen alarm after $count ignored Re-nags',
      one: 'Full-screen alarm after 1 ignored Re-nag',
    );
    return '$_temp0';
  }

  @override
  String get escalationExplain =>
      'When this one is ignored again and again, it turns into a full-screen alarm with sound, even over the lock screen. It rings for up to 5 minutes, then Re-nags again, until it is Done or snoozed.';

  @override
  String get escalationSwitch => 'Escalate to a full-screen alarm';

  @override
  String get escalationSwitchIphone => 'Escalate to an iPhone alarm';

  @override
  String escalationSummaryIphone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'iPhone alarm after $count ignored Re-nags',
      one: 'iPhone alarm after 1 ignored Re-nag',
    );
    return '$_temp0';
  }

  @override
  String get escalationExplainIphone =>
      'When this one is ignored again and again, it rings as an iPhone alarm, through silent mode and Focus, also on the lock screen. Stop counts as Done; Snooze rings it again in 10 min.';

  @override
  String get escalationAfter => 'After ignored Re-nags';

  @override
  String get ringHeading => 'Ring';

  @override
  String get ringExplain =>
      'Android phones and the desktop ring this Routine with this sound in place of their own; an iPhone keeps its own sound for now. A Device with notifications off or in its Quiet Hours stays silent, and Escalation rings the system\'s alarm sound.';

  @override
  String get ringSound => 'Sound';

  @override
  String get ringDeviceSound => 'This Device\'s sound';

  @override
  String get ringListen => 'Listen';

  @override
  String get ringSoundChime => 'Chime';

  @override
  String get ringSoundBell => 'Bell';

  @override
  String get ringSoundMarimba => 'Marimba';

  @override
  String get ringSoundPulse => 'Pulse';

  @override
  String get ringSoundRising => 'Rising beeps';

  @override
  String get ringSoundUrgent => 'Urgent';

  @override
  String get ringOwnSound => 'Own sound';

  @override
  String get ringOwnRecording => 'Recording';

  @override
  String get ringOwnPick => 'Pick a file…';

  @override
  String get ringOwnRecord => 'Record';

  @override
  String get ringOwnStop => 'Stop';

  @override
  String ringOwnTooLong(String length) {
    return 'This sound lasts $length. A sound of your own must be under 30 seconds.';
  }

  @override
  String get ringOwnNoSound =>
      'This file holds no sound Old Brain Fix can play.';

  @override
  String get ringOwnNoMicrophone => 'No microphone to record with.';

  @override
  String get ringOwnShared =>
      'Everyone in this Shared Area hears this sound, and it syncs to their Devices.';

  @override
  String get ringOwnIphone =>
      'This iPhone still rings with its own notification sound.';

  @override
  String get nudgeHeading => 'Remind me to sort it in';

  @override
  String unsortedBanner(int count) {
    return '$count Unsorted';
  }

  @override
  String get noUnsorted => 'Nothing is Unsorted. Well done!';

  @override
  String get nudgeScreenTitle => 'Waiting to be sorted';

  @override
  String nudgeMore(int count) {
    return '+$count';
  }

  @override
  String get nudgeMoreTooltip => 'All Unsorted Notes';

  @override
  String get nudgeChannel => 'Nudges';

  @override
  String nudgeTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notes are Unsorted',
      one: '1 Note is Unsorted',
    );
    return '$_temp0';
  }

  @override
  String get nudgeBody => 'Tap to sort them.';

  @override
  String get nudgeSettingsExplain =>
      'While anything is Unsorted, a Nudge comes again after this long when you ignore it. In the Quiet Hours Nudges wait until they end; Routines and Reminders show on time but without sound, unless Escalation is on for them; only an all-day one waits until they end.';

  @override
  String get nudgeRepeat => 'Nudge again after';

  @override
  String get quietHours => 'Quiet Hours';

  @override
  String get quietFrom => 'From';

  @override
  String get quietUntil => 'Until';

  @override
  String get yes => 'Yes';

  @override
  String get no => 'No';

  @override
  String get deleteNoteLinkedDetail =>
      'They stay in the trash with it for 30 days and come back when you restore it.';

  @override
  String get noteInTrash => 'The Note is in the trash';

  @override
  String get noteDeleted => 'The Note was deleted';

  @override
  String get allowAccess => 'Allow';

  @override
  String get captureContextTitle => 'Capture Context';

  @override
  String get captureContextIntro =>
      'Besides when and where, a Note can record more of what was going on. This is off until you switch it on, and stays in the Note on your own devices.';

  @override
  String get calendarContextSwitch => 'Note the running appointment';

  @override
  String get calendarContextDetail =>
      'The event running when a Note is captured, like “during: Dentist”.';

  @override
  String get bluetoothContextSwitch => 'Bluetooth device';

  @override
  String get bluetoothContextDetail =>
      'The device connected when a Note is captured, like your car or headphones.';

  @override
  String get calendarExplainTitle => 'Remember your appointment?';

  @override
  String get calendarExplainBody =>
      'Old Brain Fix can note the calendar event running when you capture a Note, so it says “during: Dentist” days later. It reads your calendar only at that moment. The event goes only where its Note goes: to your own Devices, and to the people of a Shared Area you file the Note in. Never to anyone else.';

  @override
  String get bluetoothExplainTitle => 'Remember what was connected?';

  @override
  String get bluetoothExplainBody =>
      'Old Brain Fix can note the Bluetooth device connected when you capture a Note, like your car or your headphones. Android calls this “Nearby devices”; Old Brain Fix only reads the names of connected devices and never searches for others. The name goes only where its Note goes: to your own Devices, and to the people of a Shared Area you file the Note in. Never to anyone else.';

  @override
  String get bluetoothExplainBodyIphone =>
      'Old Brain Fix can note the Bluetooth device the iPhone plays sound through when you capture a Note, like your car or your headphones. It reads only the name of that device and never searches for others. The name goes only where its Note goes: to your own Devices, and to the people of a Shared Area you file the Note in. Never to anyone else.';

  @override
  String get bluetoothNotAllowed =>
      'Old Brain Fix may not see your Bluetooth devices.';

  @override
  String contextSourceApp(String app) {
    return 'Shared from $app';
  }

  @override
  String contextDuring(String events) {
    return 'During: $events';
  }

  @override
  String contextBluetooth(String devices) {
    return 'Connected: $devices';
  }

  @override
  String get copyText => 'Copy text';

  @override
  String sectionEdited(String when) {
    return 'Edited $when';
  }

  @override
  String sectionEditedBy(String when, String name) {
    return 'Edited $when by $name';
  }

  @override
  String get moreCaptureContext => 'More about the capture';

  @override
  String get recording => 'Recording…';

  @override
  String get stopRecording => 'Stop';

  @override
  String get voiceRecording => 'Voice recording';

  @override
  String get playRecording => 'Play the voice recording';

  @override
  String get stopPlaying => 'Stop';

  @override
  String get privateRecording => 'Private recording';

  @override
  String get microphoneExplainTitle => 'Use the microphone?';

  @override
  String get microphoneExplainBody =>
      'Voice Notes record what you say, so a thought is kept before it is gone. Old Brain Fix uses the microphone only while you record. The recording goes only where its Note goes: to your own Devices, and to the people of a Shared Area you file the Note in. Never to anyone else.';

  @override
  String get microphoneMissing => 'Voice Notes need the microphone.';

  @override
  String get typeInstead => 'Type instead';

  @override
  String get widgetNothingToday => 'Nothing due today.';

  @override
  String get speechModelTitle => 'Speech model';

  @override
  String get speechModelIntro =>
      'Voice Notes get a Transcript you can read and search. Whisper writes it on this phone, in English or German, with a speech model it needs once. The recording is always kept.';

  @override
  String speechModelSource(int megabytes) {
    return 'The download is about $megabytes MB, comes only from Old Brain Fix\'s own release on GitHub, and is checked against a fixed checksum before it is used. Wi-Fi is best. Nothing else is ever sent or fetched.';
  }

  @override
  String get speechModelCredit =>
      'The speech model is the base model of Whisper by OpenAI, Copyright (c) 2022 OpenAI, under the MIT License.';

  @override
  String get speechModelChecking => 'Checking the speech model…';

  @override
  String get speechModelUnsupported =>
      'Transcripts are not available on this device. Voice recordings are kept as they are.';

  @override
  String get speechModelReady =>
      'The speech model is ready. Voice Notes are transcribed on this phone.';

  @override
  String get speechModelMissing => 'No speech model yet';

  @override
  String speechModelDownload(int megabytes) {
    return 'Download ($megabytes MB)';
  }

  @override
  String get speechModelPick => 'Use a file of my own';

  @override
  String get speechModelPickDetail =>
      'It must be whisper.cpp\'s multilingual ggml-base.bin; any other file is rejected.';

  @override
  String speechModelDownloading(String received, String total) {
    return 'Downloading: $received of $total MB';
  }

  @override
  String get speechModelFailed =>
      'The download did not finish, and nothing was kept. Try again later.';

  @override
  String get speechModelMismatch =>
      'That is not the expected speech model, so it was not kept.';

  @override
  String get speechModelSourceModels =>
      'Each download comes only from Old Brain Fix\'s own release on GitHub and is checked against a fixed checksum before it is used. Wi-Fi is best. Nothing else is ever sent or fetched.';

  @override
  String get speechModelCreditModels =>
      'The speech models are the base and small models of Whisper by OpenAI, Copyright (c) 2022 OpenAI, under the MIT License.';

  @override
  String get speechModelChoice => 'Model';

  @override
  String speechModelBase(int megabytes) {
    return 'Base, $megabytes MB';
  }

  @override
  String get speechModelBaseDetail =>
      'Faster, and enough for English or German alone.';

  @override
  String speechModelSmall(int megabytes) {
    return 'Small, $megabytes MB';
  }

  @override
  String get speechModelSmallDetail =>
      'Better with English words in German speech, but slower, and it needs more memory.';

  @override
  String get speechModelKeepsOne =>
      'Choosing a model downloads it. Only the chosen model is kept: the one before is deleted once the new one is in place.';

  @override
  String get speechModelPickEither =>
      'It must be whisper.cpp\'s multilingual ggml-base.bin or ggml-small.bin; any other file is rejected.';

  @override
  String get agenda => 'Agenda';

  @override
  String get speechOfferQuestion => 'Transcribe voice Notes on the phone?';

  @override
  String speechOfferDetail(int megabytes) {
    return 'Download the speech model ($megabytes MB) once. It downloads in the background while you go on, and Settings offers it any time later.';
  }

  @override
  String speechOfferMobileData(int megabytes) {
    return 'You are on mobile data. The download uses $megabytes MB of it.';
  }

  @override
  String speechOfferRestored(String model) {
    return 'The Backup names the speech model used before: $model. Download it once. It downloads in the background while you go on, and Settings offers it any time later.';
  }

  @override
  String speechOfferRestoredFile(String model) {
    return 'The Backup names the speech model used before: $model. It came from a file of your own: pick that file again. Settings offers it any time later.';
  }

  @override
  String get speechOfferPickAgain => 'Pick the file again';

  @override
  String get speechRestoredDownload =>
      'The speech model from the Backup is not on this phone yet. Download';

  @override
  String get speechRestoredPick =>
      'The speech model from the Backup is not on this phone yet. Pick its file';

  @override
  String get transcribing => 'Transcribing…';

  @override
  String get historyTitle => 'History';

  @override
  String get streakHeading => 'Streak';

  @override
  String get streakNow => 'Now';

  @override
  String get streakLongest => 'Longest';

  @override
  String get lastSevenDays => 'Last 7 days';

  @override
  String dayAllDone(String day) {
    return '$day: all Done';
  }

  @override
  String dayPartlyDone(String day) {
    return '$day: partly Done, partly Missed';
  }

  @override
  String dayMissed(String day) {
    return '$day: Missed';
  }

  @override
  String dayOpen(String day) {
    return '$day: still due';
  }

  @override
  String dayNothing(String day) {
    return '$day: nothing due';
  }

  @override
  String get adherenceHeading => 'Adherence';

  @override
  String get adherenceThisWeek => 'This week';

  @override
  String get adherenceThisMonth => 'This month';

  @override
  String get adherenceLast30Days => 'Last 30 days';

  @override
  String adherenceOf(int done, int total) {
    return '$done of $total Done';
  }

  @override
  String get adherenceNone => 'Nothing yet';

  @override
  String get showStreaks => 'Show Streaks on this phone';

  @override
  String get showStreaksDetail => 'Adherence shows either way.';

  @override
  String get historyLog => 'Log';

  @override
  String get historyEmpty => 'Nothing was due yet.';

  @override
  String get snoozesHere =>
      'Snoozes show only as this phone recorded them, for about the last month.';

  @override
  String logDone(String time) {
    return 'Done: $time';
  }

  @override
  String logDoneEarly(String time) {
    return 'Done early: $time';
  }

  @override
  String logDoneLate(String time) {
    return 'Done late: $time';
  }

  @override
  String get logMissed => 'Missed';

  @override
  String get logOpen => 'Due, not Done yet';

  @override
  String daySkipped(String day) {
    return '$day: skipped';
  }

  @override
  String adherenceSkipped(int count) {
    return '$count skipped';
  }

  @override
  String get logSkipped => 'Skipped';

  @override
  String get logSkippedTomorrow => 'Skipped, the day after instead';

  @override
  String get logComing => 'Still to come';

  @override
  String logSnoozed(String time) {
    return 'Snoozed until $time';
  }

  @override
  String get calendarTooltip => 'Calendar';

  @override
  String get addNoteToCalendar => 'Add to calendar at a time you pick';

  @override
  String addToCalendarAt(String when) {
    return 'Add to calendar: $when';
  }

  @override
  String get shareCalendarFile => 'Share as calendar file';

  @override
  String get noCalendarApp => 'There is no calendar app to add it to.';

  @override
  String get nothingTakesCalendarFile => 'No app can take the calendar file.';

  @override
  String get share => 'Share';

  @override
  String get exportCalendarFile => 'Export';

  @override
  String get allRoutinesTitle => 'All Routines and Reminders';

  @override
  String get allRoutinesEmpty => 'No Routines or Reminders yet.';

  @override
  String get calendarPageTitle => 'Calendar';

  @override
  String get monthCalendarTitle => 'Month calendar';

  @override
  String get monthPrevious => 'Previous month';

  @override
  String get monthNext => 'Next month';

  @override
  String monthDayPlanned(DateTime day) {
    final intl.DateFormat dayDateFormat = intl.DateFormat(
      'EEEE, d MMMM',
      localeName,
    );
    final String dayString = dayDateFormat.format(day);

    return '$dayString, something planned';
  }

  @override
  String get calendarReadHeading => 'Read from your calendar';

  @override
  String get calendarWriteHeading => 'Write to your calendar';

  @override
  String get calendarMirrorSwitch =>
      'Write Routines and Reminders into a calendar';

  @override
  String get calendarMirrorDetail =>
      'Your Routines and Reminders appear in a calendar of your choice on this device and follow every change.';

  @override
  String calendarMirrorIn(String calendar) {
    return 'In “$calendar”. Tap to choose another calendar.';
  }

  @override
  String get calendarMirrorExplainTitle => 'Write them into your calendar?';

  @override
  String get calendarMirrorExplainBody =>
      'Old Brain Fix can write your Routines and Reminders into a calendar you choose and keep them up to date. It only ever changes or removes the events it wrote itself, and turning this off removes them. Wherever that calendar syncs to, they show up too.';

  @override
  String get calendarMirrorNotAllowed =>
      'Old Brain Fix may not write to your calendar.';

  @override
  String get calendarMirrorNoCalendar =>
      'There is no calendar on this device to write into.';

  @override
  String get calendarMirrorNotRemoved =>
      'Old Brain Fix could not remove the events it wrote from the calendar.';

  @override
  String get agendaCalendarSwitch =>
      'Show my calendar\'s appointments on the Agenda';

  @override
  String get agendaCalendarDetail =>
      'The appointments of the calendars you pick show beside your Routines and Reminders. Nothing is copied.';

  @override
  String get agendaCalendarNonePicked =>
      'No calendar picked yet. Tap to pick calendars.';

  @override
  String agendaCalendarShows(String calendars) {
    return 'From $calendars. Tap to pick other calendars.';
  }

  @override
  String get agendaCalendarExplainTitle => 'Show your appointments?';

  @override
  String get agendaCalendarExplainBody =>
      'Old Brain Fix can show the appointments of the calendars you pick on the Agenda. It reads them whenever the Agenda shows, keeps no copy and sends nothing anywhere.';

  @override
  String get agendaCalendarNoCalendar =>
      'There is no calendar on this device to read from.';

  @override
  String get agendaCalendarsTitle => 'Calendars on the Agenda';

  @override
  String get agendaCalendarsHint =>
      'The Agenda shows the appointments of the calendars picked here.';

  @override
  String appointmentFromCalendar(String calendar) {
    return 'From the calendar “$calendar”';
  }

  @override
  String get appointmentCopy => 'Copy into a Note';

  @override
  String get appointmentNoTitle => 'Appointment without a title';

  @override
  String appointmentSince(String time) {
    return 'from $time';
  }

  @override
  String appointmentUntil(String time) {
    return 'until $time';
  }

  @override
  String appointmentPlace(String place) {
    return 'Place: $place';
  }

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsIntro =>
      'Simple or Advanced and the Trash setting sync to your own Devices; the other settings belong to this phone.';

  @override
  String get settingsSearchHint => 'Search Settings';

  @override
  String settingsSearchNothing(String query) {
    return 'No setting matches “$query”.';
  }

  @override
  String get settingsPageAgenda => 'Agenda and alarms';

  @override
  String get settingsPageOther => 'Other features';

  @override
  String get settingsPageHelp => 'Help';

  @override
  String get settingsLook => 'Look';

  @override
  String get dateStyle => 'Date format';

  @override
  String get dateStyleDetail => 'How dates show on all your Devices.';

  @override
  String dateStyleRegion(String date) {
    return 'As the phone\'s region: $date';
  }

  @override
  String get firstDay => 'First day of the week';

  @override
  String get firstDayDetail => 'The day weeks begin on, on all your Devices.';

  @override
  String firstDayRegion(String day) {
    return 'As the phone\'s region: $day';
  }

  @override
  String get firstDayMonday => 'Monday';

  @override
  String get firstDaySunday => 'Sunday';

  @override
  String get firstDaySaturday => 'Saturday';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get pictograms => 'Pictograms';

  @override
  String get pictogramsDetail =>
      'Every button and menu entry shows a large symbol, with its text small under it.';

  @override
  String get fatFingers => 'Fat fingers';

  @override
  String get fatFingersDetail =>
      'Text, icons and buttons show 1.3 times their size, on top of the system\'s font size, on the Agenda\'s widget too.';

  @override
  String get tapMarks => 'Show taps';

  @override
  String get tapMarksDetail =>
      'A green \"!\" shows above the finger for a moment when a tap does something. Where the action takes longer, a second one shows when it is done, a red one if it failed.';

  @override
  String get textSize => 'Text size';

  @override
  String get textSizeDetail =>
      'How large the text of Notes, Lines, the Agenda and Ask\'s answers shows, on top of the system\'s font size and “Fat fingers”.';

  @override
  String get textSizeNormal => 'Normal';

  @override
  String get textSizeLarger => 'Larger';

  @override
  String get textSizeLargest => 'Largest';

  @override
  String get settingsAlarms => 'Alarms';

  @override
  String get notificationsHere => 'Notifications on this phone';

  @override
  String get notificationsHereDetail =>
      'Routines, Reminders, Heads-ups and Nudges ring here. Off, this phone stays silent, and the Agenda still shows everything.';

  @override
  String get settingsAlarmSetupDetail =>
      'The permissions alarms need to ring on time.';

  @override
  String get settingsRenagDetail =>
      'How often an ignored alarm rings again, unless its Routine has its own interval.';

  @override
  String get allDayFrom => 'All-day items remind from';

  @override
  String get allDayFromDetail =>
      'Before this time an all-day Routine or Reminder only shows on the Agenda. From it on it rings and Re-nags. Quiet Hours win: it waits until they end, and in them it Re-nags without sound unless Escalation is on.';

  @override
  String get alarmSound => 'Alarm sound';

  @override
  String get alarmSoundOwn =>
      'Old Brain Fix\'s own chime. Tap to choose another sound of the phone.';

  @override
  String get alarmSoundChosen =>
      'A sound of the phone. Tap to choose another, or Old Brain Fix\'s own chime.';

  @override
  String get settingsNudges => 'Nudges';

  @override
  String get settingsCapture => 'Capture';

  @override
  String get settingsNamedPlacesDetail =>
      '“Home” or “Work” instead of coordinates. Kept with your Notes, not just on this phone.';

  @override
  String get settingsCaptureContextDetail => 'Bluetooth device with each Note.';

  @override
  String get settingsSpeechModelDetail => 'For Transcripts of voice Notes.';

  @override
  String get printService => 'Print to Old Brain Fix';

  @override
  String get printServiceOn =>
      'On. Print in any app and pick Old Brain Fix as the printer to capture the pages as a PDF.';

  @override
  String get printServiceOff =>
      'Off. Turn on Old Brain Fix in Android\'s print settings to print pages into a Note.';

  @override
  String get printServiceUnknown =>
      'Turn on Old Brain Fix in Android\'s print settings. Then print in any app and pick Old Brain Fix as the printer to capture the pages as a PDF.';

  @override
  String get printServiceOpen => 'Open print settings';

  @override
  String get autofillServiceTurnOn => 'Turn on';

  @override
  String get passwordsAndPasskeys => 'Passwords and passkeys';

  @override
  String get passwordsAndPasskeysDetail =>
      'Your Logins fill passwords in other apps and the browser, your cards fill payment forms, and sites save their passkeys in Logins, after the fingerprint or screen lock.';

  @override
  String get passwordsOn => 'Passwords on';

  @override
  String get passwordsOff => 'Passwords off';

  @override
  String get passkeysOn => 'Passkeys on';

  @override
  String get passkeysOff => 'Passkeys off';

  @override
  String get passwordsChangeInAndroid => 'Change in Android';

  @override
  String get passwordsTurnOff => 'Turn off';

  @override
  String get settingsHistory => 'History';

  @override
  String get aboutTitle => 'About Old Brain Fix';

  @override
  String get aboutTagline =>
      'Capture a thought in one tap. Get nagged until it is sorted or done.';

  @override
  String versionLabel(String version, String build) {
    return 'Version $version ($build)';
  }

  @override
  String get frameTimesOn => 'Frame times on';

  @override
  String get frameTimesOff => 'Frame times off';

  @override
  String frameTimesLast(String build, String raster) {
    return 'Last frames: build $build ms, raster $raster ms';
  }

  @override
  String frameTimesWorst(String total) {
    return 'Slowest in the last second: $total ms';
  }

  @override
  String get documentation => 'Documentation';

  @override
  String get privacyPolicy => 'Privacy policy';

  @override
  String get sourceCode => 'Source code';

  @override
  String get reportProblem => 'Report a problem or an idea';

  @override
  String get githubIssues => 'GitHub issues';

  @override
  String get writeTheDeveloper => 'Write to the developer';

  @override
  String get buyCoffee => 'Buy me a coffee';

  @override
  String get coffeeSubtitle => 'On Ko-fi, if Old Brain Fix helps you';

  @override
  String get openSourceLicenses => 'Open-source licenses';

  @override
  String get dangerButton => 'DON\'T PRESS.\nDANGER';

  @override
  String get dangerThanks => 'Thank you for using Old Brain Fix!';

  @override
  String get settingsPrivacy => 'Privacy';

  @override
  String get appLock => 'App Lock';

  @override
  String get appLockDetail =>
      'Asks for the PIN before showing your Notes. Capture and alarms never need it.';

  @override
  String get appLockOff => 'Turn off the App Lock';

  @override
  String get unlockApp => 'Unlock Old Brain Fix';

  @override
  String get lockedTitle => 'Old Brain Fix is locked';

  @override
  String get lockedExplain =>
      'Unlock to see your Notes. You can capture with + right away.';

  @override
  String get unlock => 'Unlock';

  @override
  String get unlockBiometrics => 'Unlock with fingerprint or screen lock';

  @override
  String get unlockBiometricsIphone => 'Unlock with Face ID or Touch ID';

  @override
  String get biometricsDetail => 'The PIN always works as well.';

  @override
  String get pinLabel => 'PIN';

  @override
  String get pinAgainLabel => 'PIN again';

  @override
  String get pinWrong => 'Wrong PIN';

  @override
  String pinTooShort(int count) {
    return 'At least $count digits';
  }

  @override
  String get pinMismatch => 'The two PINs differ';

  @override
  String get pinNewTitle => 'New PIN';

  @override
  String get pinNewExplain =>
      'It unlocks the App Lock and the Area Locks on this phone.';

  @override
  String get forgotPin => 'Forgot PIN?';

  @override
  String get forgotPinIntro =>
      'Enter the passphrase of your Backups, or the recovery key on your Recovery Sheet. Then choose a new PIN. Your Notes stay as they are.';

  @override
  String get forgotPinNoBackups =>
      'With the passphrase or the Recovery Sheet of your Backups you could set a new PIN here. But Backups are not set up on this phone, so there is neither.';

  @override
  String get forgotPinContinue => 'Choose a new PIN';

  @override
  String get forgotPinChecking => 'Checking…';

  @override
  String get forgotPinWrong =>
      'This is not the passphrase or recovery key of your Backups. An older passphrase or Recovery Sheet no longer works here.';

  @override
  String get forgotPinNeither => 'If you have neither';

  @override
  String get forgotPinStaysLocked =>
      'Nobody can reset the PIN for you. What it locks stays locked on this phone. If you sync with other devices, your synced Notes are still there. If you reinstall the app, it starts without your Notes on this phone.';

  @override
  String get pinNoWayBack =>
      'If you forget this PIN, the passphrase or Recovery Sheet of your Backups lets you back in. You have not set up Backups yet.';

  @override
  String get spotSettingsAppLock =>
      'Forgot the PIN? The passphrase or Recovery Sheet of your Backups lets you back in.';

  @override
  String get pinChange => 'Change PIN';

  @override
  String get relockAfter => 'Lock again after';

  @override
  String get relockDetail =>
      'How long the app may be in the background before it locks again.';

  @override
  String get relockAtOnce => 'At once';

  @override
  String get areaLocksTitle => 'Area Locks';

  @override
  String get areaLocksDetail =>
      'Areas that stay locked even while the app is open.';

  @override
  String get areaLocksExplain =>
      'A locked Area and its Notes stay hidden until you unlock it. Its alarms show Masked, “Private Routine, 08:00”, unless you choose to show them in full; they can be checked off either way.';

  @override
  String get areaLocked => 'Locked';

  @override
  String unlockArea(String area) {
    return 'Unlock $area';
  }

  @override
  String areaLockOff(String area) {
    return 'Unlock $area for good';
  }

  @override
  String areaShowFull(String area) {
    return 'Show the alarms of $area in full';
  }

  @override
  String get areaAlarmsShow => 'Alarms and Agenda show';

  @override
  String get areaAlarmsMasked => 'Masked';

  @override
  String get areaAlarmsFull => 'In full';

  @override
  String get maskedRoutine => 'Private Routine';

  @override
  String maskedRoutineAt(String time) {
    return 'Private Routine, $time';
  }

  @override
  String get maskedReminder => 'Private Reminder';

  @override
  String get syncTitle => 'Sync';

  @override
  String get syncSettingsEntry => 'Sync with another Device';

  @override
  String get syncSettingsDetail =>
      'Pair once by code; both then hold the same Notes, Areas and Routines.';

  @override
  String get syncJoinIntro =>
      'Open Sync on the other Device. Scan the code it shows, or type it in.';

  @override
  String get syncScan => 'Scan the code';

  @override
  String get syncCodeLabel => 'Pair code';

  @override
  String get syncJoin => 'Sync now';

  @override
  String get syncShowIntro =>
      'Or show a code here for the other Device to scan.';

  @override
  String get syncShowCode => 'Show this Device\'s code';

  @override
  String get shareShowIntro => 'Or show a code here for their Device to scan.';

  @override
  String get hostTitle => 'This Device\'s code';

  @override
  String get hostIntro =>
      'On the other Device, open Sync and scan this code, or type in the code under it.';

  @override
  String get hostInviteIntro =>
      'On their Device, open Sync and scan this code, or type in the code under it. Their Profile then shows here to confirm.';

  @override
  String get hostTypedCode => 'Code to type';

  @override
  String get hostStays =>
      'The code holds while this page is open. Go back once the other Device says it synced.';

  @override
  String get hostNoNetwork =>
      'This Device is on no Wi-Fi. Connect it to the same Wi-Fi as the other Device, then try again.';

  @override
  String get hostLocked =>
      'Too many wrong codes were tried. Make a new code to go on.';

  @override
  String get hostFailed => 'No code could be made. Try again.';

  @override
  String get hostTryAgain => 'Try again';

  @override
  String get hostNewCode => 'New code';

  @override
  String hostAskTitle(String name) {
    return 'Let $name join?';
  }

  @override
  String get hostAskUnnamed => 'Let the other Device join?';

  @override
  String get hostAskText =>
      'It gets everything on this Device and syncs with it from then on. Say yes only to a Device of your own.';

  @override
  String get hostAllow => 'Let it join';

  @override
  String get syncSyncing => 'Syncing…';

  @override
  String syncConfirmOn(String name) {
    return 'Confirm on $name…';
  }

  @override
  String get syncConfirmOnOther => 'Confirm on the other Device…';

  @override
  String get syncInvalidCode =>
      'That is not a pair code. Check it against the other Device\'s screen.';

  @override
  String get syncNoCode => 'No pair code was found in the photo.';

  @override
  String syncCameIn(String name, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes came in',
      one: '1 change came in',
      zero: 'nothing new came in',
    );
    return 'Synced with $name: $_temp0.';
  }

  @override
  String syncRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes were refused: their signatures did not match.',
      one: '1 change was refused: its signature did not match.',
    );
    return '$_temp0';
  }

  @override
  String get syncFailNotPrivate =>
      'This code points outside your home network. Only Devices on the same network can sync.';

  @override
  String get syncFailUnreachable =>
      'The other Device did not answer. Does it still show the code, and are both on the same Wi-Fi?';

  @override
  String get syncFailWrongHost => 'This is not the Device the code belongs to.';

  @override
  String get syncFailWrongPin => 'The PIN does not match. Type the code again.';

  @override
  String get syncFailLocked =>
      'Too many wrong tries. Show a new code on the other Device.';

  @override
  String get syncFailDeclined => 'The other Device said no to this one.';

  @override
  String get syncFailUpdateHere =>
      'Old Brain Fix on this Device needs an update to sync with the other Device.';

  @override
  String get syncFailUpdateThere =>
      'Old Brain Fix on the other Device needs an update to sync with this one.';

  @override
  String syncUpdateHereWith(String name) {
    return 'Old Brain Fix on this Device needs an update to sync with $name.';
  }

  @override
  String syncUpdateThereWith(String name) {
    return 'Old Brain Fix on $name needs an update to sync with this Device.';
  }

  @override
  String get folderNeedsUpdate =>
      'Another Device writes a newer format into the shared folder. Old Brain Fix on this Device needs an update to read it.';

  @override
  String get syncFailFailed => 'Sync broke off. Nothing was lost; try again.';

  @override
  String get pairedDevicesTitle => 'Paired Devices';

  @override
  String get pairedNone => 'No paired Devices yet.';

  @override
  String get pairedReachable => 'Reachable';

  @override
  String get pairedNotFound => 'Not found';

  @override
  String pairedSyncedMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'synced $minutes min ago',
      one: 'synced 1 min ago',
      zero: 'synced just now',
    );
    return '$_temp0';
  }

  @override
  String pairedSyncedHours(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: 'synced $hours hours ago',
      one: 'synced 1 hour ago',
    );
    return '$_temp0';
  }

  @override
  String pairedSyncedDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'synced $days days ago',
      one: 'synced yesterday',
    );
    return '$_temp0';
  }

  @override
  String get pairedSyncNow => 'Sync now';

  @override
  String get forgetDevice => 'Forget';

  @override
  String get syncSettingsStay =>
      'Simple or Advanced and the Trash setting sync to your own Devices; other settings stay on each Device.';

  @override
  String get syncAutomatically => 'Sync automatically';

  @override
  String get syncAutoIntro =>
      'Paired Devices on the same Wi-Fi sync on their own about once a minute while the app is open, and every quarter of an hour in the background. On mobile data only the shared folder syncs.';

  @override
  String get conflictsTitle => 'Conflicts';

  @override
  String conflictsEntry(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count conflicts to settle',
      one: '1 conflict to settle',
      zero: 'No conflicts',
    );
    return '$_temp0';
  }

  @override
  String get conflictsIntro =>
      'Two Devices changed the same thing before they synced. Tap the version that stays; until then the newer one shows.';

  @override
  String get conflictsNone => 'No conflicts. Every Device agrees.';

  @override
  String get conflictNoteText => 'Note text';

  @override
  String get conflictSectionText => 'Text added to a Note';

  @override
  String get conflictLineText => 'Line of a Checklist';

  @override
  String get conflictShoppingLineText => 'Line of a Shopping List';

  @override
  String get conflictAreaName => 'Area name';

  @override
  String get conflictTopicName => 'Topic name';

  @override
  String get conflictPlaceName => 'Named Place name';

  @override
  String get conflictPlaceRadius => 'Named Place radius';

  @override
  String get conflictSchedule => 'Routine schedule';

  @override
  String get conflictOther => 'Change';

  @override
  String get conflictEmpty => '(empty)';

  @override
  String get conflictNewerFormat =>
      'A version was written with a newer version of Old Brain Fix. Update the app to pick one.';

  @override
  String get textNewerFormat =>
      'This text was written with a newer version of Old Brain Fix. Update the app to change it.';

  @override
  String get newerVersionNeeded =>
      'Saved by a newer version of Old Brain Fix. Update the app to change it.';

  @override
  String get storeNeedsUpdate =>
      'This Device\'s data was saved by a newer Old Brain Fix; install that version again.';

  @override
  String get storeNeedsUpdateUnchanged => 'Nothing on this Device was changed.';

  @override
  String conflictOnThisDevice(String when) {
    return 'On this Device, $when';
  }

  @override
  String conflictOnDevice(String device, String when) {
    return 'On $device, $when';
  }

  @override
  String conflictOnUnnamed(String when) {
    return 'On a Device without a name, $when';
  }

  @override
  String get conflictKeep => 'Keep this version';

  @override
  String get folderTitle => 'Shared folder';

  @override
  String get folderIntro =>
      'Syncs through a folder that Syncthing, Nextcloud or a USB stick carries between your Devices, wherever they are. Everything in it is encrypted: only Devices paired with this one can read it.';

  @override
  String get folderPick => 'Choose folder';

  @override
  String get folderForget => 'Forget';

  @override
  String get folderNotYet => 'Not synced yet';

  @override
  String folderSynced(String when, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes came in',
      one: '1 change came in',
      zero: 'nothing new',
    );
    return 'Last synced $when: $_temp0';
  }

  @override
  String folderUnreachable(String when) {
    return 'The folder could not be reached at $when. It is tried again later.';
  }

  @override
  String folderUnreadable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count files are from Devices this one is not paired with. Pair them first.',
      one: '1 file is from a Device this one is not paired with. Pair them first.',
    );
    return '$_temp0';
  }

  @override
  String get bundleTitle => 'Sync bundle';

  @override
  String get bundleIntro =>
      'Sends what is new as one file through any messenger or mail, and the other Device imports it. Everything in it is encrypted: only Devices paired with this one can read it.';

  @override
  String get bundleFor => 'For';

  @override
  String get bundleEverything => 'Everything';

  @override
  String get bundleSend => 'Send bundle';

  @override
  String get bundleImport => 'Import bundle';

  @override
  String bundleNothingNew(String name) {
    return 'Nothing new to send to $name.';
  }

  @override
  String bundleCameIn(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes came in with the bundle.',
      one: '1 change came in with the bundle.',
      zero: 'Nothing new came in with the bundle.',
    );
    return '$_temp0';
  }

  @override
  String get bundlePairFirst =>
      'This bundle is from a Device this one is not paired with, so nothing in it can be read. Pair them first, then import it again.';

  @override
  String get bundleNotABundle =>
      'This file is no sync bundle this app can read.';

  @override
  String get bundleNeedsUpdate =>
      'This bundle comes from a newer Old Brain Fix. Old Brain Fix on this Device needs an update to read it.';

  @override
  String get bundleFailed =>
      'The bundle did not work out. Nothing was lost; try again.';

  @override
  String get bundleNoApp => 'No app here can take the bundle.';

  @override
  String get shareArea => 'Share with people…';

  @override
  String get areaShared => 'Shared';

  @override
  String get peopleTitle => 'People';

  @override
  String shareTitle(String area) {
    return 'Share $area';
  }

  @override
  String get shareIntro =>
      'Meet the other person. On their Device, open Sync and show the code; scan it or type it here. Their Profile shows to confirm; then they get this Area and nothing else.';

  @override
  String get roleHeading => 'They may';

  @override
  String get roleManager => 'Manager';

  @override
  String get roleMember => 'Member';

  @override
  String get roleManagerDetail => 'Everything in this Area.';

  @override
  String get roleMemberDetail =>
      'Add Notes and change their own, add to any Note, check off Routines, Reminders and Frogs, and add and check Lines of Checklists and Shopping Lists.';

  @override
  String get shareInvite => 'Invite';

  @override
  String shareDone(String area, String name) {
    return '$area is now shared with $name.';
  }

  @override
  String sharedWithYou(String name, String area) {
    return '$name shared $area with you.';
  }

  @override
  String peopleYou(String name) {
    return '$name (you)';
  }

  @override
  String get makeManager => 'Make Manager';

  @override
  String get makeMember => 'Make Member';

  @override
  String get removePerson => 'Remove';

  @override
  String removePersonQuestion(String name, String area) {
    return 'Remove $name from $area?';
  }

  @override
  String get removePersonDetail =>
      'Nothing more of this Area goes to them. What they already have stays with them.';

  @override
  String get peopleIntro =>
      'A Manager may do everything here. A Member may add Notes and change their own, add to any Note, check off Routines, Reminders and Frogs, and add and check Lines of Checklists and Shopping Lists.';

  @override
  String get onlyManagers => 'Only a Manager of this Area can change this.';

  @override
  String get pairedPerson => 'Another person\'s Device';

  @override
  String get sendTitle => 'Send this Note';

  @override
  String get sendWho => 'Who gets it?';

  @override
  String get sendAnyone => 'Anyone, not encrypted';

  @override
  String sendEncrypted(String name) {
    return '$name, encrypted';
  }

  @override
  String get sendPlainHint =>
      'Not encrypted: whoever gets the file can read it. To encrypt it, share an Area with the person or pair with their Device first.';

  @override
  String get sendWhat =>
      'It carries the text, the Sections and the Routines and Reminders; no photos, recordings or where it was captured. Sending it again later sends it as an update.';

  @override
  String get sendAction => 'Send';

  @override
  String get sendNoApp => 'No app here can take the file.';

  @override
  String get sentItemTitle => 'Sent to you';

  @override
  String sentItemFrom(String name) {
    return 'From $name';
  }

  @override
  String sentItemVerified(String code) {
    return 'Verified: code compared in person. Code $code';
  }

  @override
  String sentItemKnown(String code) {
    return 'Not verified: known here, code not compared yet. Code $code';
  }

  @override
  String sentItemUnknown(String code) {
    return 'Not verified: this Profile is new here. Code $code';
  }

  @override
  String get sentItemCompare => 'Compare codes';

  @override
  String sentItemCompareHint(String name, String code) {
    return 'Ask $name, in person, to read out the code on their Profile page. It must be $code.';
  }

  @override
  String get sentItemCodesMatch => 'Codes match';

  @override
  String get sentItemCodesDiffer => 'Codes differ';

  @override
  String get sentItemVerifiedOnAccept => 'Marked as verified when you accept.';

  @override
  String get sentItemCodesDiffered =>
      'The codes differ: this file may not come from the person it names.';

  @override
  String get sentItemEncrypted => 'It came encrypted to this Device.';

  @override
  String get sentItemPlain =>
      'It came unencrypted: others may have read it on the way.';

  @override
  String get sentItemAccept => 'Accept';

  @override
  String get sentItemDecline => 'Decline';

  @override
  String get sentItemAccepted => 'Added to Unsorted, with its alarms on.';

  @override
  String get sentItemDeclined => 'Declined: nothing was kept.';

  @override
  String get sentItemAlready =>
      'Already up to date: you accepted this version or a newer one before.';

  @override
  String get sentItemUnreadable =>
      'This file cannot be read: it is damaged, or not signed by the key it names.';

  @override
  String get sentItemNotForUs => 'This file is encrypted for someone else.';

  @override
  String get sendUpdate => 'Send an update';

  @override
  String get sendCancel => 'Send a cancellation instead';

  @override
  String get sendCancelHint =>
      'They can then move it to their trash, with its alarms off.';

  @override
  String get sentItemUpdate => 'An update to a Note you accepted before.';

  @override
  String get sentItemChanges => 'What changes';

  @override
  String sentItemTextWas(String text) {
    return 'Text so far: $text';
  }

  @override
  String sentItemTextNow(String text) {
    return 'New text: $text';
  }

  @override
  String get sentItemTextYours =>
      'You changed this text yourself; the update replaces your version.';

  @override
  String sentItemSectionAdded(String text) {
    return 'Added: $text';
  }

  @override
  String sentItemRescheduled(String before, String after) {
    return '$before → $after';
  }

  @override
  String sentItemRerung(String schedule) {
    return 'New Ring: $schedule';
  }

  @override
  String sentItemRoutineAdded(String schedule) {
    return 'New: $schedule';
  }

  @override
  String sentItemRoutineRemoved(String schedule) {
    return 'Removed: $schedule';
  }

  @override
  String get sentItemMakesChecklist => 'It becomes a Checklist.';

  @override
  String get sentItemMakesShoppingList => 'It becomes a Shopping List.';

  @override
  String sentItemLineReappear(String time) {
    return 'Reappear time: $time';
  }

  @override
  String get sentItemMakesPlain => 'It becomes a plain Note again.';

  @override
  String sentItemLineAdded(String text) {
    return 'New Line: $text';
  }

  @override
  String sentItemLineRenamed(String before, String after) {
    return 'Line: $before → $after';
  }

  @override
  String sentItemLineRemoved(String text) {
    return 'Line removed: $text';
  }

  @override
  String get sentItemNoChanges => 'Nothing changed.';

  @override
  String get sentItemRestores =>
      'It is in your trash; the update brings it back.';

  @override
  String get sentItemKeeps =>
      'Your own Sections, Routines and Reminders, Done marks, Importance and where you filed it stay as they are.';

  @override
  String get sentItemApply => 'Apply update';

  @override
  String get sentItemApplied => 'Updated. Your own additions stayed.';

  @override
  String sentItemCancelled(String text) {
    return 'Cancelled: $text';
  }

  @override
  String get sentItemCancelDetail =>
      'Accepting moves it and its Routines and Reminders to the trash, alarms off. You can restore it from there.';

  @override
  String get sentItemAcceptCancel => 'Move to trash';

  @override
  String get sentItemTrashed =>
      'Moved to the trash with its alarms off. You can restore it from there.';

  @override
  String get sentItemNothingToCancel =>
      'Nothing to cancel: this Note is not among yours, or is in the trash already.';

  @override
  String get sentItemNotFromSender =>
      'Refused: this file would change a Note someone sent you, but it is not signed by them.';

  @override
  String get sentItemClose => 'Close';

  @override
  String get backupsTitle => 'Backups';

  @override
  String get backupsSettingsEntry => 'Back up this Device';

  @override
  String get backupsSettingsDetail =>
      'Encrypted files of everything on this Device, in a folder you choose.';

  @override
  String get backupsIntro =>
      'A Backup is an encrypted file of all your Areas, Notes, photos, voice recordings, Routines and their history. Only your passphrase, or the recovery key on the Recovery Sheet, opens it. It also holds this Device\'s settings, the App Lock, the Area Locks, the paired Devices, the shared folder, the Backup folder and which speech model it uses, not the model itself. The alarm sound is not in it: set it again after a restore. All your Devices share one passphrase and one recovery key, and each writes Backups of its own.';

  @override
  String get backupPassphrase => 'Passphrase';

  @override
  String get backupPassphraseAgain => 'Passphrase again';

  @override
  String get backupPassphraseHint =>
      'At least 8 characters. A short sentence is easy to remember.';

  @override
  String get backupPassphraseShort => 'At least 8 characters, please.';

  @override
  String get backupPassphraseMismatch => 'The two do not match.';

  @override
  String get backupSetUp => 'Set up Backups';

  @override
  String get backupSettingUp => 'Setting up… this takes a few seconds.';

  @override
  String get backupSetUpElsewhere =>
      'Set up already on another of your Devices? Sync with it, and this Device takes the same passphrase and recovery key.';

  @override
  String get backupSheetTitle => 'Recovery Sheet';

  @override
  String get backupSheetIntro =>
      'Print the Recovery Sheet or save it somewhere safe. Its recovery key opens the Backups of all your Devices when the passphrase is forgotten.';

  @override
  String get backupSheetPrint => 'Print or save';

  @override
  String get backupSheetShare => 'Share';

  @override
  String get backupSheetFailed =>
      'The Recovery Sheet could not be made. Try again.';

  @override
  String get backupSheetNoApp => 'No app here can take the Recovery Sheet.';

  @override
  String get backupFolderTitle => 'Folder';

  @override
  String get backupFolderNone =>
      'No folder chosen yet. Backups go into a folder you choose: on this Device, on a USB stick or in a cloud app.';

  @override
  String backupFolderChosen(String name) {
    return 'Backups go into $name.';
  }

  @override
  String get backupChooseFolder => 'Choose folder';

  @override
  String get backupWeekly => 'Back up every week';

  @override
  String get backupWeeklyDetail =>
      'The last 4 Backups of this Device are kept; older ones go.';

  @override
  String get backupNow => 'Back up now';

  @override
  String get backupWorking => 'Backing up…';

  @override
  String backupLast(String when) {
    return 'Last Backup: $when';
  }

  @override
  String get backupNotYet => 'No Backup yet.';

  @override
  String backupFailedAt(String when) {
    return 'The Backup of $when could not be written. Is the folder still there?';
  }

  @override
  String get backupDone => 'Backup written.';

  @override
  String get backupFailed =>
      'The Backup could not be written. Is the folder still there?';

  @override
  String get restoreOffer => 'Restore from a Backup';

  @override
  String get restoreOfferDetail =>
      'Coming from another Device? Bring everything back from a Backup file.';

  @override
  String get restoreIntro =>
      'Choose the Backup file, then open it with your passphrase or with the recovery key from the Recovery Sheet. The settings, the locks, the folders and the paired Devices come back with it.';

  @override
  String get restorePick => 'Choose the Backup file';

  @override
  String get restoreNotABackup => 'This file is not a Backup of Old Brain Fix.';

  @override
  String restoreFile(String when) {
    return 'Backup of $when';
  }

  @override
  String get restoreOr => 'or';

  @override
  String get restoreCodeLabel => 'Recovery key';

  @override
  String get restoreScan => 'Scan the Recovery Sheet';

  @override
  String get restoreNoCode => 'No recovery key was found in the photo.';

  @override
  String get restoreInvalidCode =>
      'That is not a recovery key. Check it against the Recovery Sheet.';

  @override
  String get restoreStart => 'Restore';

  @override
  String get restoreWorking => 'Restoring… this takes a moment.';

  @override
  String get restoreWrong =>
      'This passphrase or recovery key does not open the Backup.';

  @override
  String get restoreDamaged =>
      'The Backup is damaged or incomplete. Nothing was restored; try an older one.';

  @override
  String get restoreNotEmpty =>
      'This Device holds Notes already, so nothing was restored.';

  @override
  String get restoreFailed =>
      'The Backup could not be restored. Nothing was changed.';

  @override
  String restoreDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes',
      one: '1 change',
    );
    return 'Restored: $_temp0. Set the App Lock, the Area Locks and the alarm sound again, choose the Backup folder again, and pair your other Devices again.';
  }

  @override
  String restoreDoneComplete(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes',
      one: '1 change',
    );
    return 'Restored: $_temp0, with the settings. Set the alarm sound again.';
  }

  @override
  String get restoreDoneLocks =>
      'The App Lock and the Area Locks came back with their PIN.';

  @override
  String get restoreDoneFolders => 'The folders came back.';

  @override
  String restoreDonePaired(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count paired Devices came back',
      one: '1 paired Device came back',
    );
    return '$_temp0: your other Devices take this one in the old one\'s place at their next sync.';
  }

  @override
  String get restoreFoldersTitle => 'Choose the folders again';

  @override
  String get restoreFoldersText =>
      'The phone lets the app into the shared folder and the Backup folder only once you chose them here. The picker opens at each one; choose it there. A folder you back out of is forgotten and can be chosen later on its page.';

  @override
  String get restoreFoldersChoose => 'Choose the folders';

  @override
  String get restoreFoldersLater => 'Later';

  @override
  String get recoverySheetPdfTitle => 'Old Brain Fix: Recovery Sheet';

  @override
  String recoverySheetMade(String date) {
    return 'Made on $date';
  }

  @override
  String recoverySheetProfile(String name) {
    return 'Profile: $name';
  }

  @override
  String get recoverySheetPdfIntro =>
      'This recovery key opens the Backups of all your Devices, even when the passphrase is forgotten. Whoever holds it can read them: keep this sheet somewhere safe, in a drawer or a password manager, never next to the Backups.';

  @override
  String get recoverySheetKey => 'Recovery key';

  @override
  String get recoverySheetStepRestore =>
      'To restore, install Old Brain Fix, choose “Restore from a Backup” on the first screen, pick the newest Backup file and type this key, or scan the QR code.';

  @override
  String get recoverySheetStepSettings =>
      'A Backup file brings the settings, the locks, the folders and the paired Devices back. A few, such as the alarm sound, are set again on the new Device.';

  @override
  String get backupAutoTitle => 'Google backup';

  @override
  String get backupAutoSwitch =>
      'Also keep the newest Backup in my Google account';

  @override
  String get backupAutoDetail =>
      'Android\'s own backup then keeps the newest Backup file, encrypted as it is, in your Google account, and nothing else of the app. On a new phone it comes back with your apps, and the app asks for the passphrase or the recovery key.';

  @override
  String get backupAutoTooBig =>
      'The newest Backup is larger than the 25 MB Android sends to Google, so Google keeps none. A folder still takes it.';

  @override
  String get restoreFoundTitle => 'A Backup came back';

  @override
  String get restoreFound =>
      'This phone brought a Backup back from your Google account. Open it with your passphrase or with the recovery key from the Recovery Sheet.';

  @override
  String get restoreFoundSkip => 'Start without it';

  @override
  String get profileTitle => 'Profile';

  @override
  String get profileNoName => 'No name';

  @override
  String get profileName => 'Name';

  @override
  String get profileCode => 'Your code';

  @override
  String get profilePictureChange => 'Change the picture';

  @override
  String get profilePictureChoose => 'Choose a picture';

  @override
  String get profilePictureTake => 'Take a photo';

  @override
  String get profilePictureInitials => 'Show initials instead';

  @override
  String get profilePictureUnreadable => 'This picture cannot be read.';

  @override
  String get profileCropTitle => 'Choose the square';

  @override
  String get profileCropHint =>
      'Drag the square to move it. The slider sets its size.';

  @override
  String get profileCropSize => 'Size of the square';

  @override
  String get profileCropUse => 'Use this part';

  @override
  String get profileBackups => 'Backups and recovery';

  @override
  String get profileDevices => 'Your Devices';

  @override
  String get profileDeviceSettings => 'Settings of this Device';

  @override
  String get profileDeviceSettingsDetail =>
      'Most belong to this Device; Simple or Advanced and the Trash setting sync to your own Devices.';

  @override
  String get profileWhichTitle => 'Which one is you?';

  @override
  String get profileWhichText =>
      'Both Devices had a Profile of their own. The one you pick is kept on all of your Devices.';

  @override
  String get profileWhichThisDevice => 'On this Device';

  @override
  String get profileWhichOtherDevice => 'On the other Device';

  @override
  String get profileWhichPick => 'This is me';

  @override
  String get profileWhichLater => 'Later';

  @override
  String get profileWhichWaiting =>
      'Your Devices have two Profiles. Pick yours.';

  @override
  String inviteConfirmTitle(String area) {
    return 'Share $area with this person?';
  }

  @override
  String get inviteConfirmText =>
      'Compare the code with the one on their Profile page. Only then is anything shared.';

  @override
  String get inviteConfirmShare => 'Share';

  @override
  String get profileTheirCode => 'Their code';

  @override
  String authorPicture(String name) {
    return 'Written by $name';
  }

  @override
  String get shareCancelled => 'Nothing was shared.';

  @override
  String get personVerified => 'Verified: code compared in person.';

  @override
  String get personNotVerified =>
      'Not verified: compare codes in person to be sure.';

  @override
  String get personCodesDiffered =>
      'The codes differ: this Profile may not be the person it names.';

  @override
  String get personForMe => 'Name and picture for me';

  @override
  String get personForMeDetail =>
      'Only you see them, on your own Devices. Their own name and picture stay as they are.';

  @override
  String get personForMeName => 'Name for me';

  @override
  String get personForMePicture => 'Change the picture for me';

  @override
  String get personTheirPicture => 'Use their own picture';

  @override
  String get profilePeopleEmpty =>
      'Nobody yet. The people you add from their Profile card, share an Area with or accept Sent Items from show here.';

  @override
  String get personFilter => 'Show Notes by…';

  @override
  String get personFilterMe => 'Me';

  @override
  String get personFilterEveryone => 'Everyone';

  @override
  String get personFilterShowing => 'Only Notes by';

  @override
  String get madeHiddenByFilter => 'Made, hidden by the filter';

  @override
  String get showHidden => 'Show';

  @override
  String get personTheirNotes => 'Their Notes';

  @override
  String get crashTitle => 'That should not have happened';

  @override
  String get crashBody =>
      'Old Brain Fix ran into an unexpected error. Your saved Notes are safe. Restart the app, and if this happens again, send the report so it can be fixed.';

  @override
  String get crashRestart => 'Restart the app';

  @override
  String get crashSendReport => 'Send report to the developer';

  @override
  String get crashLastRunBody =>
      'Old Brain Fix stopped unexpectedly last time. Tap for details.';

  @override
  String get crashLastRunTitle => 'Old Brain Fix stopped unexpectedly';

  @override
  String get crashLastRunErrorCause =>
      'The last run ended with an error or was ended by the system; the text below says how.';

  @override
  String get crashLastRunKilledCause =>
      'The last run was ended while on screen without leaving an error behind, most likely because the phone ran short of memory.';

  @override
  String get crashLastRunFix =>
      'Your saved Notes are safe. “Report” sends this text to the developer by mail; “Close” sends nothing.';

  @override
  String get sendToPerson => 'Send to a person';

  @override
  String get addToCalendar => 'Add to calendar';

  @override
  String get deleteNoteQuestion => 'Move this Note to the trash?';

  @override
  String get deleteNoteDetail => 'It stays in the trash for 30 days.';

  @override
  String deleteNoteLinkedQuestion(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Move this Note and its $count Routines and Reminders to the trash?',
      one: 'Move this Note and its 1 Routine to the trash?',
    );
    return '$_temp0';
  }

  @override
  String get deleteNoteReminderQuestion =>
      'Move this Note and its 1 Reminder to the trash?';

  @override
  String get removeRecording => 'Remove recording';

  @override
  String get removePhotoKeepText => 'Remove photo';

  @override
  String get removeRecordingQuestion => 'Remove this recording?';

  @override
  String get removePhotoQuestion => 'Remove this photo?';

  @override
  String get removeAttachmentDetail =>
      'The file goes from all your Devices and from everyone you share the Note\'s Area with. The text stays on the Note.';

  @override
  String get removeRecordingDetail =>
      'The recording goes from all your Devices and from everyone you share the Note\'s Area with.';

  @override
  String get remove => 'Remove';

  @override
  String removeCapturedLabel(String detail) {
    String _temp0 = intl.Intl.selectLogic(detail, {
      'place': 'Remove the place',
      'event': 'Remove the calendar events',
      'device': 'Remove the Bluetooth devices',
      'other': 'Remove the app',
    });
    return '$_temp0';
  }

  @override
  String removeCapturedQuestion(String detail) {
    String _temp0 = intl.Intl.selectLogic(detail, {
      'place': 'Remove the place from this Note?',
      'event': 'Remove the calendar events from this Note?',
      'device': 'Remove the Bluetooth devices from this Note?',
      'other': 'Remove the app from this Note?',
    });
    return '$_temp0';
  }

  @override
  String removeCapturedSectionQuestion(String detail) {
    String _temp0 = intl.Intl.selectLogic(detail, {
      'place': 'Remove the place from this Section?',
      'event': 'Remove the calendar events from this Section?',
      'device': 'Remove the Bluetooth devices from this Section?',
      'other': 'Remove the app from this Section?',
    });
    return '$_temp0';
  }

  @override
  String get removeCapturedDetail =>
      'It goes from all your Devices and from everyone you share the Note\'s Area with. The time it was captured stays.';

  @override
  String get removeCapturedFailed => 'A captured detail could not be removed.';

  @override
  String get removeCapturedFailedTitle => 'Not removed';

  @override
  String get removeCapturedFailedCause =>
      'This Device may not change this Note any more, for example because a role in its Area changed.';

  @override
  String get removeCapturedFailedFix =>
      'The detail stays on the Note. A Manager of the Area can remove it.';

  @override
  String get transcribeAgain => 'Transcribe again';

  @override
  String get readTextAgain => 'Read the text again';

  @override
  String get removePhotoTextQuestion => 'Remove this Photo Text?';

  @override
  String get removeGeneratedTextDetail =>
      'Search no longer finds the text, on all your Devices. The file stays, and the text can be made from it again.';

  @override
  String get transcribeAgainFailed => 'A recording could not be transcribed.';

  @override
  String get transcribeAgainFailedTitle => 'Recording not transcribed';

  @override
  String get transcribeAgainFailedCause =>
      'Whisper made no text from this recording.';

  @override
  String get readTextAgainFailed => 'The text in a photo could not be read.';

  @override
  String get readTextAgainFailedTitle => 'Photo not read';

  @override
  String get readTextAgainFailedCause =>
      'The text recognition could not read this photo.';

  @override
  String get generatedTextAgainFix =>
      'The file stays on the Note; try again later.';

  @override
  String get playbackSpeed => 'Playback speed';

  @override
  String playbackSpeedLabel(String speed) {
    return '$speed×';
  }

  @override
  String playbackSpeedOption(String speed) {
    return '×$speed';
  }

  @override
  String playbackSpeedSemantics(String speed) {
    return 'Playback speed $speed times';
  }

  @override
  String get close => 'Close';

  @override
  String get report => 'Report';

  @override
  String sharedRecordingFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Shared recordings cannot be transcribed.',
      one: 'A shared recording cannot be transcribed.',
    );
    return '$_temp0';
  }

  @override
  String get sharedRecordingFailedTitle => 'Recording not transcribed';

  @override
  String get sharedRecordingUnreadable =>
      'No sound was found in the shared file: it is not a sound file, or it is damaged.';

  @override
  String get sharedRecordingUnsupported =>
      'This phone cannot decode the format of the shared file.';

  @override
  String get sharedRecordingFix =>
      'The file stays in the Note as it is; type what it says into the Note, or share it again as m4a or mp3.';

  @override
  String get personBlock => 'Block';

  @override
  String get personUnblock => 'Unblock';

  @override
  String get personBlocked =>
      'Blocked: nothing they write is kept or shown, only their check-offs.';

  @override
  String personBlockQuestion(String name) {
    return 'Block $name?';
  }

  @override
  String personBlockDetail(String name) {
    return 'Everything $name wrote is deleted from your Devices, except their check-offs, and nothing more of theirs is kept. A shared folder can still hold their encrypted files, which the app never opens; leaving the folder removes them.';
  }

  @override
  String personBlockLeaveDetail(String name, String areas) {
    return 'Everything $name wrote is deleted from your Devices, except their check-offs, and you leave $areas, which they manage. A shared folder can still hold their encrypted files, which the app never opens; leaving the folder removes them.';
  }

  @override
  String get personBlockLeave => 'Block and leave';

  @override
  String personUnblockQuestion(String name) {
    return 'Unblock $name?';
  }

  @override
  String get personUnblockDetail =>
      'What they wrote comes back with the next sync with a Device that still holds it.';

  @override
  String get peopleBlocked => 'Blocked';

  @override
  String get sentItemBlock => 'Decline and block';

  @override
  String get sentItemBlocked => 'Declined and blocked: nothing was kept.';

  @override
  String get sentItemFromBlocked =>
      'This file comes from a person you blocked.';

  @override
  String get sentItemStranger => 'An unknown person: not among your People.';

  @override
  String get sentItemHidden =>
      'What they sent stays hidden until you tap Show.';

  @override
  String get sentItemShow => 'Show';

  @override
  String get sentItemGone =>
      'This Sent Item is no longer waiting: it was accepted or declined.';

  @override
  String sentItemsWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Sent Items waiting',
      one: '1 Sent Item waiting',
    );
    return '$_temp0';
  }

  @override
  String get sentItemsWaitingTitle => 'Sent Items waiting';

  @override
  String get sentItemsNoneWaiting => 'No Sent Items are waiting.';

  @override
  String get profileCardSend => 'Send my Profile';

  @override
  String get profileCardSendDetail => 'As a small file, through any messenger.';

  @override
  String get profileCardShowQr => 'Show my QR';

  @override
  String get profileCardShowQrDetail => 'For someone next to you to scan.';

  @override
  String get profileExchangeInPerson => 'Exchange in person';

  @override
  String get profileExchangeInPersonDetail =>
      'Your QR and the camera, for someone next to you.';

  @override
  String get profileCardNotYet =>
      'Sync with your other Device first, then try again.';

  @override
  String get profileCardNoApp => 'No app here can take the file.';

  @override
  String get profileQrTitle => 'My Profile QR';

  @override
  String get profileQrHint =>
      'The other person scans this in Old Brain Fix, under Profile, Add a person. Scanned in person, you are verified for them at once.';

  @override
  String get profileQrTooLong =>
      'Your Profile has too many Devices for one QR. Send it as a link instead.';

  @override
  String get personAdd => 'Add a person';

  @override
  String get personAddDetail => 'From a QR in a picture or their link.';

  @override
  String get personAddIntro =>
      'Ask the person to send their Profile through a messenger; the file opens in Old Brain Fix. A QR in a picture or a pasted link adds them here too. Next to you, use Exchange in person.';

  @override
  String get personAddScan => 'Scan their QR';

  @override
  String get personAddPicture => 'QR from a picture';

  @override
  String get personAddLink => 'Their Profile link';

  @override
  String get personAddOpen => 'Add';

  @override
  String get cardNoQr => 'No QR code was found in the picture.';

  @override
  String get cardUnreadable =>
      'This is not a Profile card, or it was changed on the way. Ask for the link again.';

  @override
  String get cardOwn => 'This is your own Profile card.';

  @override
  String get cardBlocked => 'This card is from a person you blocked.';

  @override
  String get cardRefused =>
      'This card names a person in People but was not made by them.';

  @override
  String get personSendBack => 'Send yours back';

  @override
  String personSendBackDetail(String name) {
    return 'So $name can add you too.';
  }

  @override
  String get shareAfarHeading => 'Someone not nearby';

  @override
  String get shareAfarIntro =>
      'Share it with a person in People. They get a file through any messenger and accept or decline it.';

  @override
  String get shareAfarPick => 'Share with…';

  @override
  String get shareAfarNobody =>
      'Nobody in People can get it yet. Add the person from their Profile card first.';

  @override
  String shareWithTitle(String area) {
    return 'Share $area with…';
  }

  @override
  String get shareNotVerified => 'Not verified';

  @override
  String transportTitle(String name) {
    return 'How do changes travel with $name?';
  }

  @override
  String get transportFolder => 'A shared folder you both reach';

  @override
  String get transportFolderDetail =>
      'Nextcloud, Syncthing or a USB folder; changes travel on their own.';

  @override
  String get transportBundle => 'Files through a messenger';

  @override
  String get transportBundleDetail =>
      'You send changes as a file from their Profile page.';

  @override
  String get shareAfarFailed => 'The Area could not be shared.';

  @override
  String get tickFailed => 'A tick could not be saved.';

  @override
  String get tickFailedTitle => 'Tick not saved';

  @override
  String get tickRefusedCause =>
      'A sync took the box away, or this Device\'s role in the Shared Area, while the tick waited.';

  @override
  String get tickRefusedFix =>
      'Look at the Note again and tick once more, or ask a Manager of the Area for a role.';

  @override
  String get tickStorageCause => 'This Device could not write to its storage.';

  @override
  String get tickStorageFix => 'Free some storage, then tick again.';

  @override
  String get areaOfferNotForUs =>
      'This shared Area is meant for another person or another of your Devices.';

  @override
  String get areaOfferFromBlocked =>
      'This shared Area comes from a person you blocked.';

  @override
  String get areaOfferRefused =>
      'This Area is your own on this Device already.';

  @override
  String get notAnAreaOffer =>
      'This file holds no shared Area this app can read.';

  @override
  String get areaOfferWaits => 'A shared Area is waiting on the Agenda.';

  @override
  String get areaOfferTitle => 'Shared Area';

  @override
  String areaOfferText(String name, String area, String role) {
    return '$name shares $area with you as $role';
  }

  @override
  String get areaOfferNoName => 'an Area';

  @override
  String get areaOfferByFolder =>
      'Changes travel through a shared folder you both reach.';

  @override
  String get areaOfferByBundle =>
      'Changes travel as files through a messenger.';

  @override
  String get areaOfferKeepsNothing =>
      'Nothing of the Area is kept until you accept.';

  @override
  String get areaOfferAccepted => 'Shared Area accepted.';

  @override
  String get areaOfferGone =>
      'This shared Area is no longer waiting: it was accepted or declined.';

  @override
  String get areaOfferFolderQuestion => 'Choose the shared folder?';

  @override
  String areaOfferFolderDetail(String area) {
    return 'Changes of $area travel through a folder you both reach. Choose it now, or later under Sync.';
  }

  @override
  String get areaOfferFolderLater => 'Later';

  @override
  String areaOffersWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count shared Areas waiting',
      one: '1 shared Area waiting',
    );
    return '$_temp0';
  }

  @override
  String get areaOffersWaitingTitle => 'Shared Areas waiting';

  @override
  String get areaOffersNoneWaiting => 'No shared Areas are waiting.';

  @override
  String personSendChanges(String name) {
    return 'Send changes to $name';
  }

  @override
  String get personSendChangesDetail => 'As a file through any messenger.';

  @override
  String changesNudgeTitle(String names) {
    return 'Changes for $names';
  }

  @override
  String get changesNudgeBody => 'Tap to send them.';

  @override
  String get changesNudgePublic => 'Changes are waiting to be sent';

  @override
  String namesAnd(String first, String last) {
    return '$first and $last';
  }

  @override
  String get frog => 'Frog';

  @override
  String get eatAFrog => 'Eat a frog';

  @override
  String get anotherFrog => 'Another one';

  @override
  String get frogsTitle => 'Frogs';

  @override
  String get frogsDone => 'Done';

  @override
  String frogDoneOn(String date) {
    return 'Done on $date';
  }

  @override
  String get frogsEmpty =>
      'No open Frogs. \"Routine, Reminder, Frog or Session\" on a Note\'s card makes one.';

  @override
  String get maskedFrog => 'Private Frog';

  @override
  String get deleteFrogQuestion =>
      'Move this Frog to the trash? Its Note stays.';

  @override
  String get frogOpen => 'Open';

  @override
  String get frogEatenToday => 'Eaten today';

  @override
  String get frogEatenYesterday => 'Eaten yesterday';

  @override
  String get frogEatNow => 'Eat now';

  @override
  String get frogRemove => 'Remove the Frog';

  @override
  String get makeTally => 'Make it a Tally';

  @override
  String get addTallyEntry => 'Add entry';

  @override
  String get addToHomeScreen => 'Add to home screen';

  @override
  String get addToHomeScreenIphone => 'Add to the app icon';

  @override
  String get tallyShortcutNotTaken => 'This home screen takes no shortcuts.';

  @override
  String tallyShortcutOnIcon(String name) {
    return '$name is in the app icon\'s menu: touch and hold the icon on the Home Screen.';
  }

  @override
  String get tallyShortcutGone => 'This Tally is no longer there.';

  @override
  String get makeChecklist => 'Make it a Checklist';

  @override
  String get checklistToPlain => 'Back to a plain Note';

  @override
  String get checklistUncheckAll => 'Uncheck all';

  @override
  String get checklistHeading => 'Checklist';

  @override
  String checklistOpenCount(int open, int count) {
    return '$open of $count open';
  }

  @override
  String shoppingStruckCount(int count) {
    return '$count struck through';
  }

  @override
  String tallyCardTotal(String field, String total, String target) {
    return '$field $total / $target';
  }

  @override
  String tallyCardTotalOnly(String field, String total) {
    return '$field $total';
  }

  @override
  String tallyCheckLast(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Last: $days days ago',
      one: 'Last: yesterday',
      zero: 'Last: today',
    );
    return '$_temp0';
  }

  @override
  String get tallyCheckNever => 'Not yet';

  @override
  String tallyCheckCounts(int week, int month, int year) {
    return 'This week $week · this month $month · this year $year';
  }

  @override
  String tallyCheckDayTicked(String day) {
    return '$day: ticked';
  }

  @override
  String tallyCheckDayNotTicked(String day) {
    return '$day: not ticked';
  }

  @override
  String get tallyMetWith => 'Met with someone…';

  @override
  String get tallyMetWithTitle => 'Who did you meet?';

  @override
  String get tallyMetWithPrefix => 'Met with';

  @override
  String get tallyMetField => 'Met';

  @override
  String get tallyMetWithHint => 'Name, or pick a Person below';

  @override
  String get tallyMetWithNewPerson => 'New Person';

  @override
  String sessionCardNext(String when) {
    return 'Next: $when';
  }

  @override
  String sessionCardWeek(int done, int skipped) {
    return 'done $done / skipped $skipped this week';
  }

  @override
  String get sessionHistory => 'Last 4 weeks';

  @override
  String sessionHistoryWeek(String day, int done, int skipped) {
    return 'Week of $day: done $done / skipped $skipped';
  }

  @override
  String get sessionRuns => 'Past runs';

  @override
  String get sessionRunsNone => 'No past runs yet.';

  @override
  String sessionRunDone(String name) {
    return '$name: done';
  }

  @override
  String sessionRunNotDone(String name) {
    return '$name: not done';
  }

  @override
  String sessionOlderRuns(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count older runs on the Session\'s page',
      one: '1 older run on the Session\'s page',
    );
    return '$_temp0';
  }

  @override
  String get checklistRenameTitle => 'Rename Line';

  @override
  String get checklistMoveUp => 'Move up';

  @override
  String get checklistMoveDown => 'Move down';

  @override
  String get checklistIndent => 'Put under the Line above';

  @override
  String get checklistOutdent => 'Back to the top level';

  @override
  String get checklistDeleteQuestion => 'Delete this Line?';

  @override
  String get makeShoppingList => 'Make it a Shopping List';

  @override
  String get shoppingHeading => 'Shopping List';

  @override
  String shoppingOpenCount(int count) {
    return '$count open';
  }

  @override
  String shoppingBackDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'in $count days',
      one: 'tomorrow',
    );
    return '$_temp0';
  }

  @override
  String shoppingBackWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'in $count weeks',
      one: 'in 1 week',
    );
    return '$_temp0';
  }

  @override
  String shoppingBackMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'in $count months',
      one: 'in 1 month',
    );
    return '$_temp0';
  }

  @override
  String shoppingBackYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'in $count years',
      one: 'in 1 year',
    );
    return '$_temp0';
  }

  @override
  String get shoppingReappear => 'Reappear time';

  @override
  String get shoppingOnce => 'Once';

  @override
  String shoppingWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count weeks',
      one: '1 week',
    );
    return '$_temp0';
  }

  @override
  String get shoppingReappearManual => 'Manual';

  @override
  String get shoppingReappearAfter => 'After';

  @override
  String get shoppingNewLinesReappear => 'Reappear time for new Lines';

  @override
  String get shoppingSelectLines => 'Select Lines';

  @override
  String shoppingSelectLine(String line) {
    return 'Select $line';
  }

  @override
  String get sectionMore => 'More for this Section';

  @override
  String get sectionUndoMerge => 'Undo Merge';

  @override
  String get undoSectionDeleted => 'The Section was deleted';

  @override
  String get undoSectionUnmerged => 'The Merge was undone';

  @override
  String trashedSectionOf(String note) {
    return 'Section of $note';
  }

  @override
  String get trashedSectionsHeading => 'Sections';

  @override
  String get spotEditorSectionMore =>
      'A Section\'s ⋮ deletes it or undoes its Merge.';

  @override
  String shoppingDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String shoppingMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count months',
      one: '1 month',
    );
    return '$_temp0';
  }

  @override
  String shoppingYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count years',
      one: '1 year',
    );
    return '$_temp0';
  }

  @override
  String shoppingShortDays(int count) {
    return '${count}d';
  }

  @override
  String shoppingShortWeeks(int count) {
    return '${count}w';
  }

  @override
  String shoppingShortMonths(int count) {
    return '${count}m';
  }

  @override
  String shoppingShortYears(int count) {
    return '${count}y';
  }

  @override
  String get shoppingDeleteForGood => 'Delete';

  @override
  String get tallyHeading => 'Tally';

  @override
  String get tallyNewField => 'New field';

  @override
  String get tallyField => 'Field';

  @override
  String get tallyFieldName => 'Name';

  @override
  String get tallyFieldNameHint => 'e.g. Push-ups, Pages read';

  @override
  String get tallyFieldNameMissing => 'Give the field a name.';

  @override
  String get tallyUnit => 'Unit';

  @override
  String get tallyUnitTyped => 'Another unit';

  @override
  String get tallyUnitFixed =>
      'Entries hold values for this field, so its kind of unit stays.';

  @override
  String get tallyUnitHint => 'e.g. kg, min, pages';

  @override
  String get tallyUnitHelper =>
      'Tap a suggestion for a known unit; anything else stays as typed.';

  @override
  String get unitNamesKg => 'kilogram, kilograms, kilogramme, kilo, kilos';

  @override
  String get unitNamesG => 'gram, grams, gramme';

  @override
  String get unitNamesKm => 'kilometre, kilometres, kilometer, kilometers';

  @override
  String get unitNamesM => 'metre, metres, meter, meters';

  @override
  String get unitNamesCm => 'centimetre, centimetres, centimeter, centimeters';

  @override
  String get unitNamesKmh =>
      'kilometres per hour, kilometers per hour, kmh, kph';

  @override
  String get unitNamesCelsius => 'degrees Celsius, Celsius';

  @override
  String get unitNamesDegree => 'degree, degrees';

  @override
  String get unitNamesHour => 'hour, hours, hr';

  @override
  String get unitNamesMinute => 'minute, minutes';

  @override
  String get unitNamesSecond => 'second, seconds, sec';

  @override
  String get unitNamesPound => 'pound, pounds, lbs';

  @override
  String get unitNamesOunce => 'ounce, ounces';

  @override
  String get unitNamesMile => 'mile, miles';

  @override
  String get unitNamesFoot => 'foot, feet';

  @override
  String get unitNamesInch => 'inch, inches';

  @override
  String get unitNamesMph => 'miles per hour';

  @override
  String get unitNamesFahrenheit => 'degrees Fahrenheit, Fahrenheit';

  @override
  String get unitKindMass => 'Mass';

  @override
  String get unitKindDistance => 'Distance';

  @override
  String get unitKindSpeed => 'Speed';

  @override
  String get unitKindTemperature => 'Temperature';

  @override
  String get unitKindAngle => 'Angle';

  @override
  String get unitKindTime => 'Time';

  @override
  String get tallyTarget => 'Target (optional)';

  @override
  String get tallyTargetHint =>
      'Per bar of the chart, prefilled in every new entry';

  @override
  String get tallyNotANumber => 'Not a number. Type it like 12, 2.5 or 1:30.';

  @override
  String get tallyRule => 'Several sets or entries in a bar count';

  @override
  String get tallyRuleSum => 'Their sum';

  @override
  String get tallyRuleMax => 'The largest';

  @override
  String get tallyHideField => 'Hide field';

  @override
  String get tallyHideFieldDetail =>
      'Its values stay stored and return when it is shown again.';

  @override
  String get tallyShowField => 'Show field again';

  @override
  String get tallyFieldHidden => 'Hidden';

  @override
  String get tallyAddField => 'Add field';

  @override
  String get tallyFieldsMissing => 'Give at least one field a name.';

  @override
  String get tallyRuleSumShort => 'Sum';

  @override
  String get tallyRuleMaxShort => 'Largest';

  @override
  String get tallyNoUnit => 'No unit';

  @override
  String get tallyTargetBadge => 'Target';

  @override
  String get tallyNoTarget => 'No target';

  @override
  String get tallyCountsInSets => 'Counts in sets';

  @override
  String get tallySets => 'Sets';

  @override
  String get tallySetsDetail =>
      'How many sets a new entry starts with, 1 for none. Each set repeats the fields, such as 60 kg × 10 three times, and Add set adds more. Each field totals the sets of an entry by its rule: reps by their sum, a weight by the largest.';

  @override
  String tallySetsTimes(int count) {
    return '×$count';
  }

  @override
  String tallyEntrySets(int held, int target) {
    return '$held/$target sets';
  }

  @override
  String get tallyAddSet => 'Add set';

  @override
  String tallySet(int number) {
    return 'Set $number';
  }

  @override
  String tallyRemoveSet(int number) {
    return 'Remove set $number';
  }

  @override
  String get tallyFieldKind => 'Kind of field';

  @override
  String get tallyFieldKindNumber => 'Number';

  @override
  String get tallyFieldKindCheck => 'Check field';

  @override
  String get tallyFieldKindCheckDetail =>
      'A box in each entry. A tick counts as 1, so a bar shows how often it was done. Its kind stays once it is added.';

  @override
  String get tallySetCounter => 'Counts the sets of older entries';

  @override
  String get tallyBarHint => 'The target counts per bar.';

  @override
  String get tallyFields => 'Fields';

  @override
  String get tallyNewEntry => 'New entry';

  @override
  String get tallyEntry => 'Entry';

  @override
  String get tallyEntryDate => 'Date';

  @override
  String get tallyEntryLine => 'Line of text';

  @override
  String get tallyEntryEmpty => 'Enter a value or a line of text.';

  @override
  String get tallyPeriod => 'One bar per';

  @override
  String get tallyPeriodDay => 'Day';

  @override
  String get tallyPeriodWeek => 'Week';

  @override
  String get tallyPeriodMonth => 'Month';

  @override
  String get tallyPeriodYear => 'Year';

  @override
  String get tallyShowEntries => 'Show entries';

  @override
  String get tallyEntriesMine => 'Mine';

  @override
  String get tallyEntriesEveryone => 'Everyone\'s';

  @override
  String get tallyEntries => 'Entries';

  @override
  String get tallyNoEntries => 'No entries yet.';

  @override
  String get tallyChartEmpty => 'No values yet.';

  @override
  String tallyChartRange(String from, String to) {
    return '$from to $to';
  }

  @override
  String tallyChartHighest(String value) {
    return 'Highest bar: $value';
  }

  @override
  String tallyChartLabel(String field, int bars) {
    return 'Chart of $field, $bars bars';
  }

  @override
  String tallyOlderEntries(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count older entries',
      one: '1 older entry',
    );
    return '$_temp0';
  }

  @override
  String get tallyRemovedEntries => 'Removed entries';

  @override
  String get deleteEntryQuestion =>
      'Delete this entry? It can be restored under \"Removed entries\".';

  @override
  String get edit => 'Edit';

  @override
  String get settingsUnits => 'Units';

  @override
  String get settingsUnitsDetail =>
      'How Tallies show known units. Values are stored in metric either way.';

  @override
  String unitSystemRegion(String system) {
    return 'As the phone\'s region: $system';
  }

  @override
  String get unitSystemMetric => 'Metric (kg, km, °C)';

  @override
  String get unitSystemImperial => 'Imperial (lb, mi, °F)';

  @override
  String get unitSystemMetricName => 'metric';

  @override
  String get unitSystemImperialName => 'imperial';

  @override
  String get session => 'Session';

  @override
  String get newSession => 'New Session';

  @override
  String get sessionPool => 'Pool';

  @override
  String get sessionPoolExplain => 'The Tallies it picks from.';

  @override
  String get sessionPoolOrder =>
      'Rolling goes through them from the top; drag a handle to change the order.';

  @override
  String get sessionPoolNone =>
      'No Tallies yet. \"Make it a Tally\" in a Note\'s ⋮ makes one.';

  @override
  String get sessionPoolMissing => 'Choose at least one Tally.';

  @override
  String sessionPoolHidden(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count more ticked, hidden by the filter',
      one: '1 more ticked, hidden by the filter',
    );
    return '$_temp0';
  }

  @override
  String get sessionSchedule => 'Schedule';

  @override
  String sessionMove(String name) {
    return 'Move $name';
  }

  @override
  String get sessionCount => 'How many it picks each time';

  @override
  String get sessionWeekdayCounts => 'Count per weekday';

  @override
  String sessionWeekdayCountsSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count weekdays with their own count',
      one: '1 weekday with its own count',
      zero: 'Every day the same',
    );
    return '$_temp0';
  }

  @override
  String get sessionWeekdayCountsExplain =>
      'A weekday without its own count picks as many as every day.';

  @override
  String get sessionWeekdayCountHint => 'As every day';

  @override
  String get sessionRule => 'How it picks';

  @override
  String get sessionRuleRandom => 'Random';

  @override
  String get sessionRuleRandomDetail => 'A new random pick each time.';

  @override
  String get sessionRuleRolling => 'Rolling';

  @override
  String get sessionRuleRollingDetail =>
      'Through the pool in its order, continuing where it stopped.';

  @override
  String get sessionRuleLeast => 'Least selected';

  @override
  String get sessionRuleLeastDetail =>
      'The Tallies with the fewest entries first.';

  @override
  String get sessionAnother => 'Another one';

  @override
  String sessionPicks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Picks $count Tallies',
      one: 'Picks 1 Tally',
    );
    return '$_temp0';
  }

  @override
  String get sessionNothingToPick => 'None of its Tallies is left to pick.';

  @override
  String get maskedTally => 'Private Tally';

  @override
  String captureChoicePlace(String place) {
    return '→ $place';
  }

  @override
  String captureChoiceRoutine(String schedule) {
    return 'Routine: $schedule';
  }

  @override
  String captureChoiceReminder(String schedule) {
    return 'Reminder: $schedule';
  }

  @override
  String captureChoiceSession(String schedule) {
    return 'Session: $schedule';
  }

  @override
  String captureChoiceTally(String field) {
    return 'Tally: $field';
  }

  @override
  String get addToShoppingList => 'Add to a Shopping List';

  @override
  String addToNamedShoppingList(String list) {
    return 'Add to $list';
  }

  @override
  String captureChoiceShopping(String list) {
    return 'Shopping List: $list';
  }

  @override
  String get captureShoppingGone =>
      'Kept as a Note: that Shopping List can no longer be added to.';

  @override
  String get captureShoppingNotAddedTitle => 'Not added to the Shopping List';

  @override
  String get captureShoppingGoneCause =>
      'The Shopping List was deleted or made a plain Note meanwhile, here or on another Device.';

  @override
  String get captureShoppingKeptFix =>
      'The Note keeps all of it: add its lines to a Shopping List by hand.';

  @override
  String get noteBeingCaptured => 'The Note being captured';

  @override
  String get showNotesCompact => 'Show compact views';

  @override
  String get showNotesFull => 'Show detailed views';

  @override
  String get settingsTyping => 'Typing';

  @override
  String get twoRowEditor => 'Type in two rows';

  @override
  String get twoRowEditorDetail =>
      'In the Note editor and when adding to a Note, a line above the keyboard shows the text around the cursor, with buttons that move it one character.';

  @override
  String get cursorBack => 'Cursor back one character';

  @override
  String get cursorForward => 'Cursor forward one character';

  @override
  String get selectionBack => 'Selection end back one character';

  @override
  String get selectionForward => 'Selection end forward one character';

  @override
  String get cursorLine => 'Text around the cursor';

  @override
  String get cursorLineSelect => 'start selecting';

  @override
  String get cursorLineStopSelecting => 'stop selecting';

  @override
  String get cursorSpace => 'Space';

  @override
  String get cursorNewLine => 'New line';

  @override
  String get profileCardNotMade => 'Your Profile card could not be made.';

  @override
  String get profileCardNotMadeTitle => 'No Profile card yet';

  @override
  String get profileCardNotYetCause =>
      'This Device joins your Profile only once it has synced with another of your Devices.';

  @override
  String get profileCardNotSent => 'Your Profile card was not sent.';

  @override
  String get profileCardNotSentTitle => 'Profile card not sent';

  @override
  String get profileCardNotWrittenCause =>
      'The file for your Profile card could not be written.';

  @override
  String get profileCardNoAppFix =>
      'Use Exchange in person with someone next to you instead, or install a messenger and send it again.';

  @override
  String get cardNotAdded => 'Nobody was added from the card.';

  @override
  String get cardNotAddedTitle => 'Nobody added';

  @override
  String get cardOwnFix => 'To add someone, open their card, not yours.';

  @override
  String get cardRefusedFix =>
      'Ask the person for their card again, in person if you can.';

  @override
  String get cardUnreadableCause =>
      'This is not a Profile card, or it was changed on the way.';

  @override
  String get cardAskAgainFix => 'Ask the person to send their Profile again.';

  @override
  String get cardNotRead => 'The picture could not be read.';

  @override
  String get cardNotReadTitle => 'No QR code found';

  @override
  String get cardNoQrFix =>
      'Try a picture taken a little closer, or ask the person to send their Profile.';

  @override
  String get profileExchangeHint =>
      'Whoever scans first starts it: the other person scans this QR under Exchange in person, or you scan theirs. Both Profiles go both ways at once, pictures included, and the one who scans takes the other as verified.';

  @override
  String get profileExchangeNetwork =>
      'Both Devices need the same network, such as the same Wi-Fi.';

  @override
  String get profileExchangeNotListening =>
      'Your Profile\'s code cannot be shown now.';

  @override
  String get profileExchanging => 'Exchanging Profiles…';

  @override
  String get profileExchangeSent =>
      'The other person has your Profile now too.';

  @override
  String get profileExchangeNotSent =>
      'Your Profile did not reach the other person.';

  @override
  String get profileExchangeFailed => 'The Profiles were not exchanged.';

  @override
  String get profileExchangeFailedTitle => 'Profiles not exchanged';

  @override
  String get profileExchangeNotConnected =>
      'The other Device could not be reached.';

  @override
  String get profileExchangeNothingCame =>
      'The other Device\'s Profile did not come.';

  @override
  String get profileExchangeNetworkFix =>
      'Put both Devices on the same network, then scan the code again.';

  @override
  String get profileExchangeOwn => 'The other side is one of your own Devices.';

  @override
  String get profileExchangeOwnFix =>
      'Exchange with the other person\'s Device instead.';

  @override
  String get profileExchangeNoCode =>
      'This QR code holds no Profile, or it was changed on the way.';

  @override
  String get profileExchangeNoCodeFix =>
      'Scan the QR code under Exchange in person on the other person\'s phone.';

  @override
  String get blockedFix =>
      'To take what they send, unblock them on their Profile under People, then ask them to send it again.';

  @override
  String get hostShareDone => 'Sharing finished.';

  @override
  String get hostSyncDone => 'Sync finished.';

  @override
  String hostRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Changes were refused.',
      one: 'A change was refused.',
    );
    return '$_temp0';
  }

  @override
  String get hostRefusedTitle => 'Changes refused';

  @override
  String get hostRefusedFix =>
      'Nothing of them was kept; the rest came in. If it happens again, report it.';

  @override
  String hostConflicts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Some things were changed on both Devices. Tap to pick which versions stay.',
      one: 'Something was changed on both Devices. Tap to pick which version stays.',
    );
    return '$_temp0';
  }

  @override
  String get areaOfferNotTaken => 'The shared Area was not taken.';

  @override
  String get areaOfferNotTakenTitle => 'Shared Area not taken';

  @override
  String get areaOfferAskAgainFix =>
      'Ask the sender to share it again with you.';

  @override
  String get areaOfferOwnFix =>
      'It is among your Areas already; nothing needs doing.';

  @override
  String get sentItemNotTaken => 'The file was not taken.';

  @override
  String get sentItemNotTakenTitle => 'File not taken';

  @override
  String get sentItemAskAgainFix => 'Ask the sender to send it again.';

  @override
  String get shareAfarFailedTitle => 'Area not shared';

  @override
  String get shareAfarFailedCause =>
      'The file for the shared Area could not be written.';

  @override
  String get shareAfarFailedFix => 'Nothing was lost; try again.';

  @override
  String get shareAfarNoAppFix =>
      'Install a messenger, or choose a shared folder, then share again.';

  @override
  String get calendarFileNotShared => 'The calendar file was not shared.';

  @override
  String get calendarFileNotSharedTitle => 'Calendar file not shared';

  @override
  String get calendarFileFix =>
      'Install a calendar app that opens .ics files, then try again.';

  @override
  String get agendaCalendarFailed =>
      'The calendar cannot be shown on the Agenda.';

  @override
  String get agendaCalendarFailedTitle => 'Calendar not shown';

  @override
  String get agendaCalendarNotAllowedCause =>
      'Old Brain Fix may not read your calendar.';

  @override
  String get agendaCalendarAllowFix =>
      'You can allow it in the system settings, then turn this on again.';

  @override
  String get agendaCalendarAddFix =>
      'Add a calendar account in the phone\'s settings, then turn this on again.';

  @override
  String get nothingLostFix => 'Nothing was lost; try again.';

  @override
  String get codeNotRead => 'The photo could not be read.';

  @override
  String get codeNotReadTitle => 'No code found';

  @override
  String get syncNoCodeFix => 'Try again a little closer, or type the code.';

  @override
  String get restoreNoCodeFix => 'Try again a little closer, or type the key.';

  @override
  String get syncNotDone => 'The sync did not go through.';

  @override
  String get syncNotDoneTitle => 'Sync failed';

  @override
  String get syncNotPrivateCause =>
      'This code points outside your home network.';

  @override
  String get syncNotPrivateFix =>
      'Only Devices on the same network can sync: connect both to the same Wi-Fi, then try again.';

  @override
  String get syncUnreachableCause => 'The other Device did not answer.';

  @override
  String get syncUnreachableFix =>
      'Check that it still shows the code and that both are on the same Wi-Fi, then try again.';

  @override
  String get syncWrongHostFix =>
      'Scan or type the code the other Device shows now.';

  @override
  String get syncWrongPinCause => 'The PIN does not match.';

  @override
  String get syncWrongPinFix => 'Type the code again.';

  @override
  String get syncLockedCause => 'There were too many wrong tries.';

  @override
  String get syncLockedFix =>
      'Show a new code on the other Device, then try again.';

  @override
  String get syncDeclinedFix =>
      'Try again, and say yes on the other Device when it asks.';

  @override
  String get syncBrokeOffCause =>
      'The connection broke off before the sync finished.';

  @override
  String get syncStopped => 'The sync stopped before it finished.';

  @override
  String get syncStoppedFix => 'Both Devices on the same Wi-Fi? Try again.';

  @override
  String get updateFix =>
      'Install the latest Old Brain Fix on the Device named, then sync again.';

  @override
  String get updateNeeded => 'An update is needed to sync.';

  @override
  String get updateNeededTitle => 'Update needed';

  @override
  String get bundleNothingToSend => 'There is nothing new to send.';

  @override
  String get bundleNotSent => 'The bundle was not sent.';

  @override
  String get bundleNotSentTitle => 'Bundle not sent';

  @override
  String get bundleNotWrittenCause => 'The bundle file could not be written.';

  @override
  String get bundleNoAppFix =>
      'Install a messenger or a mail app, or choose a shared folder, then send it again.';

  @override
  String get bundleNotImported => 'The bundle was not imported.';

  @override
  String get bundleNotImportedTitle => 'Bundle not imported';

  @override
  String get bundleAskAgainFix =>
      'Ask for the bundle again, or import another file.';

  @override
  String get bundleNeedsUpdateCause =>
      'This bundle comes from a newer Old Brain Fix.';

  @override
  String get bundleUpdateFix =>
      'Update Old Brain Fix on this Device, then import it again.';

  @override
  String get bundleNotReadCause => 'The bundle could not be read to the end.';

  @override
  String get bundleImportAgainFix => 'Nothing of it was kept; import it again.';

  @override
  String get bundlePairFirstCause =>
      'This bundle is from a Device this one is not paired with, so nothing in it can be read.';

  @override
  String get bundlePairFirstFix =>
      'Pair the two Devices first, then import it again.';

  @override
  String get bundleImported => 'Bundle imported.';

  @override
  String get sentItemNotSent => 'The Note was not sent.';

  @override
  String get sentItemNotSentTitle => 'Note not sent';

  @override
  String get sentItemNotWrittenCause =>
      'The file for the Note could not be written.';

  @override
  String get sendNoAppFix =>
      'Install a messenger or a mail app, then send it again.';

  @override
  String get shareToApp => 'Share to an app';

  @override
  String get noteNotShared => 'The Note was not shared.';

  @override
  String get noteNotSharedTitle => 'Note not shared';

  @override
  String get shareNoApp => 'No app here can take the Note.';

  @override
  String get shareNoAppFix =>
      'Install a messenger or a mail app, then share it again.';

  @override
  String get shareNotWrittenCause =>
      'The photos, recordings and Attachments of the Note could not be written for sharing.';

  @override
  String get shareNothingCause =>
      'The Note\'s photos, recordings and Attachments are not on this Device yet.';

  @override
  String get shareNothingFix =>
      'Sync with your other Devices, then share it again.';

  @override
  String get calendarMirrorNotOn =>
      'The Routines and Reminders were not written into the calendar.';

  @override
  String get calendarMirrorNotOnTitle => 'Not written into the calendar';

  @override
  String get calendarMirrorChooseAgainFix =>
      'Allow Old Brain Fix to use your calendar in the system settings, then choose the calendar again.';

  @override
  String get calendarMirrorNotOff =>
      'The events were not removed from the calendar.';

  @override
  String get calendarMirrorNotOffTitle => 'Events not removed';

  @override
  String get calendarMirrorOffAgainFix =>
      'Allow Old Brain Fix to use your calendar in the system settings, then turn this off again.';

  @override
  String get contextNotOn =>
      'This part of the Capture Context was not switched on.';

  @override
  String get contextNotOnTitle => 'Not switched on';

  @override
  String get calendarEventNotAdded =>
      'The event was not added to the calendar.';

  @override
  String get calendarEventNotAddedTitle => 'Event not added';

  @override
  String get noCalendarAppFix => 'Install a calendar app, then try again.';

  @override
  String get backupSheetNotOut =>
      'The Recovery Sheet was not printed or shared.';

  @override
  String get backupSheetNotOutTitle => 'Recovery Sheet not handed over';

  @override
  String get backupSheetFailedCause =>
      'The file for the Recovery Sheet could not be written.';

  @override
  String get backupSheetNoAppFix =>
      'Install an app that prints or opens PDF files, then try again.';

  @override
  String get backupNotWritten => 'The Backup was not written.';

  @override
  String get backupNotWrittenTitle => 'Backup not written';

  @override
  String get backupFailedCause =>
      'The Backup could not be written into its folder.';

  @override
  String get backupFailedFix =>
      'Check that the folder is still there, or choose it again, then back up again.';

  @override
  String get restoreNotDone => 'The Backup was not restored.';

  @override
  String get restoreNotDoneTitle => 'Backup not restored';

  @override
  String get restorePickFix => 'Pick the Backup file again.';

  @override
  String get restoreWrongFix =>
      'Type the passphrase again, or use the recovery key on the Recovery Sheet.';

  @override
  String get restoreDamagedCause => 'The Backup is damaged or incomplete.';

  @override
  String get restoreDamagedFix => 'Nothing was restored; try an older Backup.';

  @override
  String get restoreNotEmptyFix =>
      'A Backup goes only onto a Device that holds no Notes yet.';

  @override
  String get restoreFailedCause => 'The Backup could not be read to the end.';

  @override
  String get restoreFailedFix => 'Nothing was changed; try again.';

  @override
  String get restoreDoneShort => 'Backup restored.';

  @override
  String get namedPlaceNotAdded => 'The place was not named.';

  @override
  String get namedPlaceNotAddedTitle => 'Place not named';

  @override
  String get locationAllowFix =>
      'You can allow it in the system settings, then try again.';

  @override
  String get locationUnknownFix => 'Turn location on, then try again.';

  @override
  String get profilePictureNotSet => 'The picture was not set.';

  @override
  String get profilePictureNotSetTitle => 'Picture not set';

  @override
  String get profilePictureFix => 'Pick another picture, or take a new photo.';

  @override
  String get speechModelNotKept => 'The speech model was not kept.';

  @override
  String get speechModelNotKeptTitle => 'Speech model not kept';

  @override
  String get speechModelFailedCause => 'The download did not finish.';

  @override
  String get speechModelFailedFix => 'Nothing was kept; try again later.';

  @override
  String get speechModelMismatchCause =>
      'That is not the expected speech model.';

  @override
  String get speechModelMismatchFix =>
      'Download one of the models listed, or pick the file of one of them.';

  @override
  String shoppingRowOpen(String list, int count) {
    return '$list: $count open';
  }

  @override
  String get maskedShoppingList => 'Private Shopping List';

  @override
  String checklistRowOpen(String list, int open, int count) {
    return '$list: $open of $count open';
  }

  @override
  String get maskedChecklist => 'Private Checklist';

  @override
  String get checklistShowOnAgenda => 'Show on the Agenda';

  @override
  String get shoppingOnAgendaCount => 'One row with the number of open Lines';

  @override
  String get shoppingOnAgendaLines => 'Each open Line on its own row';

  @override
  String get textMarkCheck => 'Check';

  @override
  String get textMarkFail => 'Fail';

  @override
  String get textMarkReopen => 'Open';

  @override
  String get textMarkOpen => 'Open';

  @override
  String get textMarkChecked => 'Checked';

  @override
  String get textMarkFailed => 'Failed';

  @override
  String get boxInsert => 'Put in ☐';

  @override
  String get boxChange => 'change the box';

  @override
  String get boxShowTicks => 'Show ticks';

  @override
  String boxTickBy(String name, String when) {
    return '$name, $when';
  }

  @override
  String get boxTickYou => 'You';

  @override
  String get boxHistoryHint => 'Every change of this box, the oldest first.';

  @override
  String searchForTag(String tag) {
    return 'Search for $tag';
  }

  @override
  String get formatBold => 'Bold';

  @override
  String get formatItalic => 'Italic';

  @override
  String get formatStrike => 'Strike through';

  @override
  String get formatUnderline => 'Underline';

  @override
  String get formatColour => 'Text colour';

  @override
  String get formatColourRed => 'Red';

  @override
  String get formatColourOrange => 'Orange';

  @override
  String get formatColourGreen => 'Green';

  @override
  String get formatColourBlue => 'Blue';

  @override
  String get formatColourPurple => 'Purple';

  @override
  String get formatColourGrey => 'Grey';

  @override
  String get formatHighlight => 'Highlight';

  @override
  String get noHighlight => 'No highlight';

  @override
  String get formatHighlightYellow => 'Yellow';

  @override
  String get formatHighlightGreen => 'Green';

  @override
  String get formatHighlightBlue => 'Blue';

  @override
  String get formatHighlightPink => 'Pink';

  @override
  String get formatHighlightOrange => 'Orange';

  @override
  String get formatHighlightPurple => 'Purple';

  @override
  String get formatSize => 'Font size';

  @override
  String get formatSizeSmall => 'Small';

  @override
  String get formatSizeNormal => 'Normal';

  @override
  String get formatSizeLarge => 'Large';

  @override
  String get formatSizeVeryLarge => 'Very large';

  @override
  String get formatLineKind => 'Line kind';

  @override
  String get formatLineNormal => 'Normal text';

  @override
  String get formatLineMixed => 'Mixed';

  @override
  String get formatHeading1 => 'Large heading';

  @override
  String get formatHeading2 => 'Small heading';

  @override
  String get formatBullets => 'Bulleted list';

  @override
  String get formatNumbers => 'Numbered list';

  @override
  String get formatQuote => 'Quote';

  @override
  String get formatLink => 'Link';

  @override
  String get formatCode => 'Code';

  @override
  String get formatCodeBlock => 'Code block';

  @override
  String get formatIndent => 'Indent list item';

  @override
  String get formatOutdent => 'Move list item out';

  @override
  String get moreFormats => 'More formats';

  @override
  String get linkAddress => 'Web or e-mail address';

  @override
  String get linkRemoveHint => 'Leave it empty to remove the link.';

  @override
  String get linkSet => 'Set link';

  @override
  String get formatLinkTo => 'Link to…';

  @override
  String get linkToSearch => 'Search Notes, Areas and pages';

  @override
  String get linkToPages => 'Pages';

  @override
  String get linkToPlaces => 'Areas and Topics';

  @override
  String get linkToNotes => 'Notes';

  @override
  String get linkToNothing => 'Nothing found.';

  @override
  String get linkToGuide => 'User guide';

  @override
  String get linkNotAvailable => 'Not available here';

  @override
  String get linkedFrom => 'Linked from';

  @override
  String get fileLinkTitle => 'Open this file?';

  @override
  String fileLinkQuestion(String file, String app) {
    return 'Open \"$file\" from the shared folder with $app?';
  }

  @override
  String get fileLinkSomeApp => 'the app the system picks for it';

  @override
  String get fileLinkOpen => 'Open';

  @override
  String get formatTable => 'Table';

  @override
  String get formatImage => 'Image';

  @override
  String get formatRing => 'Ring';

  @override
  String get formatArrow => 'Arrow';

  @override
  String get doodleArrowHint => 'Tap the words the arrow points to';

  @override
  String get doodleArrowNew => 'New arrow from here';

  @override
  String doodleRemoveArrowTo(String words) {
    return 'Remove the arrow to “$words”';
  }

  @override
  String doodleRemoveArrowFrom(String words) {
    return 'Remove the arrow from “$words”';
  }

  @override
  String get formatCover => 'Cover';

  @override
  String get coveredText => 'Covered text';

  @override
  String get coveredTextShow => 'show';

  @override
  String get textImageMissing => 'Photo not here yet';

  @override
  String get textImageOpen => 'Open';

  @override
  String get textImageMoveUp => 'Move up';

  @override
  String get textImageMoveDown => 'Move down';

  @override
  String get textImageRemove => 'Remove from the text';

  @override
  String get textImageTake => 'Take a photo';

  @override
  String get textImagePick => 'Pick a photo';

  @override
  String textImagePhoto(int number) {
    return 'Photo $number';
  }

  @override
  String get tableTitle => 'Table';

  @override
  String get tableCopy => 'Copy';

  @override
  String get tableMore => 'More for the table';

  @override
  String get tableUp => 'Move up';

  @override
  String get tableDown => 'Move down';

  @override
  String get tableDelete => 'Delete table';

  @override
  String get tableOpen => 'Open the table';

  @override
  String get tableSideways => 'Move the table sideways';

  @override
  String tableShowAll(int count) {
    return 'Show all $count';
  }

  @override
  String tableRow(int number) {
    return 'Row $number';
  }

  @override
  String tableColumn(String letter) {
    return 'Column $letter';
  }

  @override
  String get tableAddRow => 'Add a row';

  @override
  String get tableAddColumn => 'Add a column';

  @override
  String get tableRowAbove => 'Insert a row above';

  @override
  String get tableRowBelow => 'Insert a row below';

  @override
  String get tableRowUp => 'Move up';

  @override
  String get tableRowDown => 'Move down';

  @override
  String get tableRowDelete => 'Delete row';

  @override
  String get tableColumnBefore => 'Insert a column to the left';

  @override
  String get tableColumnAfter => 'Insert a column to the right';

  @override
  String get tableColumnLeft => 'Move left';

  @override
  String get tableColumnRight => 'Move right';

  @override
  String get tableColumnDelete => 'Delete column';

  @override
  String get tableHeadingColumn => 'First column as headings';

  @override
  String get tableDeleteRowQuestion => 'Delete this row?';

  @override
  String get tableDeleteColumnQuestion => 'Delete this column?';

  @override
  String get tableDeleteTableQuestion => 'Delete the table?';

  @override
  String get tableDeleteBody =>
      'The words in its cells are deleted from the Note.';

  @override
  String get tableAlignLeft => 'Align left';

  @override
  String get tableAlignCenter => 'Centre';

  @override
  String get tableAlignRight => 'Align right';

  @override
  String get tableShowLines => 'Show as lines';

  @override
  String get tableShowGrid => 'Show as table';

  @override
  String tableCell(int number, String letter) {
    return 'Row $number, column $letter';
  }

  @override
  String get tableSort => 'Sort by this column';

  @override
  String get tableSortedUp => 'Sorted ascending';

  @override
  String get tableSortedDown => 'Sorted descending';

  @override
  String get tableShowSortedUp => 'Show sorted ascending';

  @override
  String get tableShowSortedDown => 'Show sorted descending';

  @override
  String get tableShowAsWritten => 'Show as written';

  @override
  String get tableSortRows => 'Sort rows by this column';

  @override
  String get tableSortRowsDown => 'Sort rows by this column, descending';

  @override
  String get tableInsertMenu => 'Insert';

  @override
  String get tableMoveMenu => 'Move';

  @override
  String get tableAlignMenu => 'Align';

  @override
  String get tableSortRowsMenu => 'Sort rows';

  @override
  String get tableShowSortedMenu => 'Show sorted';

  @override
  String get menuMore => 'More…';

  @override
  String get pairCodeNeedsUpdate =>
      'This code comes from a newer Old Brain Fix. Update Old Brain Fix on this Device, then try again.';

  @override
  String get sentItemNeedsUpdate =>
      'This file comes from a newer Old Brain Fix.';

  @override
  String get restoreNeedsUpdate =>
      'This Backup was made by a newer Old Brain Fix.';

  @override
  String get updateOpenAgainFix =>
      'Update Old Brain Fix on this Device, then open it again.';

  @override
  String get settingsUpdateNeeded => 'An update of Old Brain Fix is needed.';

  @override
  String get settingsNeedUpdate =>
      'A setting a newer Old Brain Fix saved on this Device is kept as it is.';

  @override
  String get settingsUpdateFix =>
      'Install the latest Old Brain Fix on this Device.';

  @override
  String get toFullEditor => 'To full editor';

  @override
  String get settingsQuickNote => 'Quick note';

  @override
  String get settingsQuickNoteDetail =>
      'The quick note shows the text, the three Nudge buttons and Open in the editor, which opens the full editor. Photo, Voice, Gallery, Paste, File and everything that sorts the Note are in the full editor.';

  @override
  String get quickNoteFormatBar => 'Format bar';

  @override
  String get quickNoteNudgeButtons => 'Nudge buttons';

  @override
  String get quickNoteNudgeButtonsDetail =>
      'Off: a single Save in their place, with a Nudge in 1 h, as on leaving.';

  @override
  String get quickNoteSchedule => 'Frog, Session or Tally';

  @override
  String get copyPhoto => 'Copy photo';

  @override
  String get savePhoto => 'Save photo';

  @override
  String get photoSaveFailed => 'The photo was not saved.';

  @override
  String get photoSaveFailedTitle => 'Photo not saved';

  @override
  String get photoSaveFailedCause =>
      'The photo could not be written into the phone\'s Pictures.';

  @override
  String get photoSaveFailedFix =>
      'Nothing was lost; free some space on the phone and save it again.';

  @override
  String get photoSaveTooOldCause =>
      'Saving into the phone\'s Pictures needs Android 10 or later.';

  @override
  String get photoSaveTooOldFix =>
      'Use Share and pick an app that keeps files.';

  @override
  String get photoCopyFailed => 'The photo was not copied.';

  @override
  String get photoCopyFailedTitle => 'Photo not copied';

  @override
  String get photoCopyFailedCause =>
      'The phone\'s clipboard did not take the picture.';

  @override
  String get photoCopyFailedFix =>
      'Use Share to hand it to the other app instead.';

  @override
  String get photoShareFailed => 'The photo was not shared.';

  @override
  String get photoShareFailedTitle => 'Photo not shared';

  @override
  String get photoShareNoAppCause => 'No app here can take the photo.';

  @override
  String get photoShareNoAppFix =>
      'Install a messenger or a gallery app, then share it again.';

  @override
  String get photoNotWrittenCause =>
      'The photo\'s file could not be written on this phone.';

  @override
  String get settingsImport => 'Import';

  @override
  String get settingsImportMoved => 'The button Imports is on the Dashboard';

  @override
  String get importFolder => 'Import a folder';

  @override
  String get importFolderDetail =>
      'Each Markdown, text, AsciiDoc, Org, reStructuredText or HTML file in it becomes a Note in a new Area, dated when the file was last changed.';

  @override
  String get importReading => 'Reading the folder…';

  @override
  String importAreaName(String folder) {
    return 'From $folder';
  }

  @override
  String get importFinished => 'Import finished.';

  @override
  String importFinishedNotes(int count, String area) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notes went into the new Area $area.',
      one: '1 Note went into the new Area $area.',
    );
    return '$_temp0';
  }

  @override
  String importFinishedSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files were skipped:',
      one: '1 file was skipped:',
    );
    return '$_temp0';
  }

  @override
  String get importOpenArea => 'Open the Area';

  @override
  String get importNothing => 'No file found to import.';

  @override
  String get importNothingTitle => 'Nothing imported';

  @override
  String get importNothingCause =>
      'The folder and its folders hold no Markdown file (.md, .markdown), text file (.txt), AsciiDoc file (.adoc, .asciidoc, .asc), Org file (.org), reStructuredText file (.rst) or HTML file (.html, .htm) that could be taken; other files and files that are too large are skipped.';

  @override
  String get importNothingFix =>
      'Pick the folder the notes lie in. Nothing was changed.';

  @override
  String importSkippedDetails(String folder, int notText, int tooLarge) {
    return 'Folder: $folder\nOther files: $notText\nToo large: $tooLarge';
  }

  @override
  String get importFailed => 'The folder could not be imported.';

  @override
  String get importFailedTitle => 'Import failed';

  @override
  String get importFailedCause =>
      'The folder or one of its files could not be read.';

  @override
  String get importFailedFix =>
      'Nothing was imported. Copy the folder onto the phone and import it from there.';

  @override
  String get importKeep => 'Import from Google Keep';

  @override
  String get importKeepDetail =>
      'The notes, lists and photos of a Google Takeout export become Notes in a new Area, dated when they were made in Keep.';

  @override
  String get importKeepReading => 'Reading the export…';

  @override
  String get importKeepAsk =>
      'Is the Takeout export a zip file, or a folder unpacked from it?';

  @override
  String get importKeepZip => 'Zip file';

  @override
  String get importKeepFolder => 'Folder';

  @override
  String get importKeepAreaName => 'From Google Keep';

  @override
  String importKeepChecklists(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count of them are Checklists. Checklists stay off the Agenda until you switch them on.',
      one: '1 of them is a Checklist. Checklists stay off the Agenda until you switch them on.',
    );
    return '$_temp0';
  }

  @override
  String importKeepPhotos(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos went into the Area with them.',
      one: '1 photo went into the Area with them.',
    );
    return '$_temp0';
  }

  @override
  String importKeepSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes or files were skipped:',
      one: '1 note or file was skipped:',
    );
    return '$_temp0';
  }

  @override
  String importKeepSkippedDetails(
    int trashed,
    int missing,
    int notPhoto,
    int tooLarge,
    int notText,
  ) {
    return 'In Keep\'s trash: $trashed\nMissing attachment: $missing\nNot a photo: $notPhoto\nToo large: $tooLarge\nNot text: $notText';
  }

  @override
  String get importKeepNothing => 'No Keep note found.';

  @override
  String get importKeepNothingCause =>
      'The export holds no note of Google Keep that could be taken; notes in Keep\'s trash and files that are too large are skipped.';

  @override
  String get importKeepNothingFix =>
      'Pick the Takeout zip file, or the folder unpacked from it, with the folder Keep inside. Nothing was changed.';

  @override
  String get importKeepFailed => 'The export could not be imported.';

  @override
  String get importKeepFailedCause =>
      'The zip file or the folder, or one of the files in it, could not be read.';

  @override
  String get importKeepFailedFix =>
      'Nothing was imported. Download the export again, copy it onto the phone and import it from there.';

  @override
  String importWritten(int written, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$written of $count Notes',
      one: '$written of 1 Note',
    );
    return '$_temp0';
  }

  @override
  String get importGoesOn =>
      'You can leave this page. The Import goes on beside the app, and the top of the screen says when it is done.';

  @override
  String importFillInAsk(String date, String area) {
    return 'Fill in the Import of $date into $area? Only what that Import did not bring in is added there.';
  }

  @override
  String get importFillIn => 'Fill in';

  @override
  String get importAsNew => 'Import as new';

  @override
  String importFilledIn(int count, String area) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notes went into the Area $area.',
      one: '1 Note went into the Area $area.',
    );
    return '$_temp0';
  }

  @override
  String importAlready(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count were imported before and are left out.',
      one: '1 was imported before and is left out.',
    );
    return '$_temp0';
  }

  @override
  String importNothingNew(int count) {
    return 'Nothing new: $count already imported';
  }

  @override
  String settingBadgeLabel(String setting, String value) {
    return '$setting: $value';
  }

  @override
  String get badgePlace => 'Area and Topic';

  @override
  String get badgeKind => 'Kind';

  @override
  String get kindPlain => 'Plain Note';

  @override
  String get kindLogin => 'Login';

  @override
  String get kindPerson => 'Person';

  @override
  String get kindAccount => 'Account';

  @override
  String get accountCurrency => 'Currency';

  @override
  String get accountCurrencyHint => 'e.g. EUR';

  @override
  String get accountCurrencyInvalid =>
      'A currency is three letters; type one such as EUR.';

  @override
  String accountBalance(String amount) {
    return 'Balance $amount';
  }

  @override
  String get accountAllAccounts => 'All accounts';

  @override
  String get accountAddTransaction => 'Add transaction';

  @override
  String get accountTransactions => 'Transactions';

  @override
  String get accountNoTransactions => 'No transactions yet.';

  @override
  String get transactionsSearchHint => 'Search transactions';

  @override
  String get transactionsSearchNone => 'No transaction found';

  @override
  String accountOlderTransactions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count older transactions',
      one: '1 older transaction',
    );
    return '$_temp0';
  }

  @override
  String get accountOlderMonths => 'Older months';

  @override
  String get accountIncome => 'Income';

  @override
  String get accountSpending => 'Spending';

  @override
  String get accountNoCategory => 'No category';

  @override
  String get accountTransfer => 'Transfer';

  @override
  String get accountNewTransaction => 'New transaction';

  @override
  String get accountTransaction => 'Transaction';

  @override
  String get accountDate => 'Date';

  @override
  String get accountSpent => 'Spent';

  @override
  String get accountReceived => 'Received';

  @override
  String get accountAmount => 'Amount';

  @override
  String accountAmountInvalid(String example) {
    return 'Not an amount; type one such as $example.';
  }

  @override
  String get accountPayee => 'Payee';

  @override
  String get accountCategory => 'Category';

  @override
  String get accountText => 'Text';

  @override
  String get undoTransactionDeleted => 'Transaction deleted';

  @override
  String get personNotePicture => 'Picture';

  @override
  String get personNoteUsePicture => 'Use as picture';

  @override
  String get personNotePrefix => 'Prefix';

  @override
  String get personNoteGivenName => 'Given name';

  @override
  String get personNoteMiddleName => 'Middle name';

  @override
  String get personNoteFamilyName => 'Family name';

  @override
  String get personNoteSuffix => 'Suffix';

  @override
  String get personNoteBirthday => 'Birthday';

  @override
  String get personNoteDay => 'Day';

  @override
  String get personNoteMonth => 'Month';

  @override
  String get personNoteYear => 'Year';

  @override
  String personNoteDayMonth(int day, String month) {
    return '$day $month';
  }

  @override
  String get personNoteNoSuchDay =>
      'There is no such day: the birthday stays as it was.';

  @override
  String get personNotePhones => 'Phone numbers';

  @override
  String get personNoteEmails => 'Email addresses';

  @override
  String get personNoteAddresses => 'Postal addresses';

  @override
  String get personNoteLabel => 'Label';

  @override
  String get personNoteLabelHint => 'e.g. mobile / home / work';

  @override
  String get personNotePhone => 'Phone number';

  @override
  String get personNoteEmail => 'Email address';

  @override
  String get personNoteStreet => 'Street';

  @override
  String get personNotePostalCode => 'Postal code';

  @override
  String get personNoteCity => 'City';

  @override
  String get personNoteRegion => 'Region';

  @override
  String get personNoteCountry => 'Country';

  @override
  String get personNoteAddPhone => 'Add phone number';

  @override
  String get personNoteAddEmail => 'Add email address';

  @override
  String get personNoteAddAddress => 'Add address';

  @override
  String get personNoteRemovePhone => 'Remove phone number';

  @override
  String get personNoteRemoveEmail => 'Remove email address';

  @override
  String get personNoteRemoveAddress => 'Remove address';

  @override
  String get personNoteCompany => 'Company';

  @override
  String get personNoteRole => 'Job title';

  @override
  String get personNoteWebsite => 'Website';

  @override
  String get personNoteCall => 'Call';

  @override
  String get personNoteWriteEmail => 'Write an email';

  @override
  String get personNoteOpenWebsite => 'Open in the browser';

  @override
  String get peopleAreaOfferTitle => 'An Area for your people?';

  @override
  String get peopleAreaOfferText =>
      'An Area named People keeps your Persons together. This Person moves into it.';

  @override
  String get peopleAreaMake => 'Make People Area';

  @override
  String get peopleAreaName => 'People';

  @override
  String get noteName => 'Name';

  @override
  String get addADescription => 'Add a description';

  @override
  String get noteDescription => 'Description';

  @override
  String get noteDescriptionUnfold => 'Show the whole description';

  @override
  String get noteDescriptionFold => 'Fold the description';

  @override
  String get settingOn => 'On';

  @override
  String get settingOff => 'Off';

  @override
  String get settingsAgenda => 'Agenda';

  @override
  String get hideCheckedOnAgenda => 'Hide what\'s checked on the Agenda';

  @override
  String get hideCheckedOnAgendaDetail =>
      'A Done Occurrence, a checked Line and a Session\'s pick with its entry leave the Agenda and the widget at once instead of staying struck through; a group with nothing left goes with them.';

  @override
  String get trashDoneReminder =>
      'Move a Note to the Trash when its one-time Reminder is done';

  @override
  String get trashDoneReminderDetail =>
      'Done on a one-time Reminder that is a plain Note\'s only Routine or Reminder moves the Note to the trash with it, wherever you check it off. Lists, Tallies and Sessions stay. The same on all your own Devices; unchecking doesn\'t bring the Note back, the trash does for 30 days.';

  @override
  String occurrenceDue(String when) {
    return 'Due $when';
  }

  @override
  String occurrenceMissedAt(String when) {
    return 'Missed $when';
  }

  @override
  String get doneAndTrash => 'Done and move to trash';

  @override
  String get badgeTextFormat => 'Text format';

  @override
  String get textFormatPlain => 'Plain text';

  @override
  String get textFormatFormatted => 'Formatted text';

  @override
  String get textFormatCode => 'Code';

  @override
  String get codePasted => 'This looks like code.';

  @override
  String get keepAsCode => 'Keep as code';

  @override
  String get richPasteQuestion => 'Make this a formatted text?';

  @override
  String get richPasteBody =>
      'What you pasted has formats such as headings, bold, lists or tables. A formatted text keeps them; No pastes the words alone.';

  @override
  String get showAsFormattedText => 'Show as formatted text';

  @override
  String get codeLanguage => 'Language';

  @override
  String get codeLanguageNone => 'No language';

  @override
  String get noteHistoryHint =>
      'Every change of this Note, its Amends and its Lines, the newest first.';

  @override
  String get noteHistoryCaptured => 'Captured';

  @override
  String get noteHistoryText => 'Text changed';

  @override
  String get noteHistoryAmended => 'Amended';

  @override
  String get noteHistoryAmendEdited => 'Amend changed';

  @override
  String get noteHistoryMergedIn => 'Note merged in';

  @override
  String get noteHistoryLineAdded => 'Line added';

  @override
  String get noteHistoryLineRenamed => 'Line renamed';

  @override
  String get noteHistoryLineChecked => 'Line checked';

  @override
  String get noteHistoryLineUnchecked => 'Line unchecked';

  @override
  String get noteHistoryLineRemoved => 'Line deleted';

  @override
  String get noteHistoryLineRestored => 'Line restored';

  @override
  String get noteHistoryTrashed => 'Moved to the trash';

  @override
  String get noteHistoryRestored => 'Restored from the trash';

  @override
  String get noteHistoryPhotoAdded => 'Photo added';

  @override
  String get noteHistoryPhotoRemoved => 'Photo removed';

  @override
  String get noteHistoryRecordingAdded => 'Recording added';

  @override
  String get noteHistoryRecordingRemoved => 'Recording removed';

  @override
  String get noteHistoryPlaceGone => 'An Area or Topic that is gone';

  @override
  String get noteHistoryLocked => 'A locked Area';

  @override
  String get noteHistoryBefore => 'Before';

  @override
  String get noteHistoryAfter => 'After';

  @override
  String get useThisVersion => 'Use this version';

  @override
  String get useThisVersionDone =>
      'The old text is back. The History keeps every version.';

  @override
  String get features => 'Complexity';

  @override
  String get featuresDetail =>
      'What you already made stays, either way. The same on all your own Devices; Settings changes it any time.';

  @override
  String get featuresSimple => 'Simple';

  @override
  String get featuresSimpleDetail =>
      'Notes, Checklists, Shopping Lists, Reminders and Routines.';

  @override
  String get featuresAdvanced => 'Advanced';

  @override
  String get featuresAdvancedDetail =>
      'Adds Tallies, Sessions, Frogs, Topics, the format bar and roles in Shared Areas.';

  @override
  String get helpAreaName => 'Old Brain Fix';

  @override
  String get helpQuickStartTitle => 'Quick start';

  @override
  String get helpQuickStart1 =>
      'Tap Text on the Dashboard, type a thought and tap 1 h.';

  @override
  String get helpQuickStart2 =>
      'On the Agenda, tap \"1 Unsorted\", then the folder with an arrow under the Note, and pick an Area.';

  @override
  String get helpQuickStart3 =>
      'Tap Reminder on the Dashboard, type a task, set its time and tap Save.';

  @override
  String get helpQuickStart4 =>
      'Tap Reminder on the Dashboard, type a habit, pick Every …, set when, and Save.';

  @override
  String get helpQuickStart5 =>
      'Tap the box in front of this Line to tick it: that is how a Checklist works.';

  @override
  String get helpQuickStart6 =>
      'Tap Areas on the Dashboard, or swipe left on the Agenda, to search all Notes and open your Areas.';

  @override
  String get helpQuickStart7 =>
      'Tap Profile on the Dashboard, then \"Back up this Device\" and \"Set up Backups\".';

  @override
  String get helpQuickStart8 =>
      'Tap Profile on the Dashboard, then \"Sync with another Device\", and scan the code your other Device shows.';

  @override
  String get helpQuickStartDesktopTitle =>
      'On the desktop (Cmd for Ctrl on macOS):';

  @override
  String get helpQuickStartDesktop1 =>
      'Capture: File ▸ New Note or Ctrl+N, type, then Ctrl+Enter.';

  @override
  String get helpQuickStartDesktop2 =>
      'File: in Unsorted in the sidebar, drag the card onto an Area, or right-click it, File into…, and pick the Area.';

  @override
  String get helpQuickStartDesktop3 =>
      'Reminder: click Reminder on the Dashboard, type, set its time and click Save.';

  @override
  String get helpQuickStartDesktop4 =>
      'Routine: the same, then Every … and when it repeats.';

  @override
  String get helpQuickStartDesktop5 =>
      'Tick: click the box in front of a Line.';

  @override
  String get helpQuickStartDesktop6 =>
      'Search and browse: click an Area in the sidebar, or Edit ▸ Find (Ctrl+F).';

  @override
  String get helpQuickStartDesktop7 =>
      'Backup: Sync ▸ Backups…, then \"Set up Backups\".';

  @override
  String get helpQuickStartDesktop8 => 'Sync: Sync ▸ Pair a Device.';

  @override
  String get helpQuickStartPlacesTitle => 'Go where each step is done:';

  @override
  String get helpQuickStartPlaceHere => 'Here, in this Checklist.';

  @override
  String get helpIconsGuide => 'Everything else is in the user guide.';

  @override
  String get helpIconsTitle => 'What the icons mean';

  @override
  String get helpIconsBadges => 'In a Note\'s badges';

  @override
  String get helpIconsAgenda => 'On the Agenda';

  @override
  String get helpIconsCard => 'On a Note card';

  @override
  String get helpIconKind => 'Kind';

  @override
  String get helpIconKindMeans =>
      'a plain Note, Checklist or Shopping List; in Advanced also a Tally or Session.';

  @override
  String get helpIconImportance => 'Importance';

  @override
  String get helpIconImportanceMeans => 'how important the Note is.';

  @override
  String get helpIconPlace => 'Area and Topic';

  @override
  String get helpIconPlaceMeans =>
      'where the Note is filed; new Topics are made in Advanced.';

  @override
  String get helpIconCaptured => 'Captured';

  @override
  String get helpIconCapturedMeans => 'when you captured the Note.';

  @override
  String get helpIconReminder => 'Reminder';

  @override
  String get helpIconReminderMeans => 'rings once at its time.';

  @override
  String get helpIconRoutine => 'Routine';

  @override
  String get helpIconRoutineMeans => 'rings again on its days.';

  @override
  String get helpIconFrog => 'Frog';

  @override
  String get helpIconFrogMeans =>
      'the Note\'s Frog, open or just eaten; made in Advanced.';

  @override
  String get helpIconAdd => 'Add';

  @override
  String get helpIconAddMeans =>
      'gives the Note a Routine or Reminder, in Advanced also a Frog or Session.';

  @override
  String get helpIconAllRoutines => 'All Routines and Reminders';

  @override
  String get helpIconAllRoutinesMeans => 'lists every Routine and Reminder.';

  @override
  String get helpIconNewReminder => 'New Reminder';

  @override
  String get helpIconNewReminderMeans => 'makes a Reminder with a new Note.';

  @override
  String get helpIconNewRoutine => 'New Routine';

  @override
  String get helpIconNewRoutineMeans => 'makes a Routine with a new Note.';

  @override
  String get helpIconNewSession => 'New Session';

  @override
  String get helpIconNewSessionMeans =>
      'makes a Session with a new Note, in Advanced.';

  @override
  String get helpIconUnsorted => 'Unsorted';

  @override
  String get helpIconUnsortedMeans => 'Notes still to file into an Area.';

  @override
  String get helpIconFileInto => 'File into…';

  @override
  String get helpIconFileIntoMeans => 'moves the Note into an Area or Topic.';

  @override
  String get helpIconAlarm => 'Routine or Reminder';

  @override
  String get helpIconAlarmMeans =>
      'gives the card\'s Note one, in Advanced also a Frog or Session.';

  @override
  String get helpIconMerge => 'Merge into…';

  @override
  String get helpIconMergeMeans => 'joins the Note with another one.';

  @override
  String get helpIconMore => 'More';

  @override
  String get helpIconMoreMeans =>
      'the card\'s other actions, in Advanced also Make it a Tally.';

  @override
  String helpWhatsNewTitle(String version) {
    return 'What\'s new in $version';
  }

  @override
  String get helpWhatsNewGuide => 'In the guide';

  @override
  String get exportAsPack => 'Export as Pack…';

  @override
  String get exportAsAxt => 'Export as AXT file…';

  @override
  String get axtNotSent => 'The AXT file was not shared.';

  @override
  String get axtNotSentTitle => 'AXT file not shared';

  @override
  String get axtNotWrittenCause => 'The AXT file could not be written.';

  @override
  String get axtNoNotes => 'There are no Notes here to put in an AXT file.';

  @override
  String get axtTitle => 'AXT file';

  @override
  String get axtFromOwnDevice => 'From your own Device';

  @override
  String axtFromApp(String app) {
    return 'From $app';
  }

  @override
  String get axtFromNoName => 'From an app without a name';

  @override
  String axtKey(String fingerprint) {
    return 'Key $fingerprint';
  }

  @override
  String get axtTypeNote => 'Note';

  @override
  String get axtTypeTask => 'Task';

  @override
  String get axtTypeAppointment => 'Appointment';

  @override
  String get axtNoType => 'A record without a type, such as a deletion';

  @override
  String get axtNotTakenHeading => 'Not taken';

  @override
  String get axtInto => 'Take them into';

  @override
  String get axtTake => 'Take it';

  @override
  String get axtNothingToTake => 'Nothing in this file can be taken.';

  @override
  String axtTaken(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notes taken',
      one: '1 Note taken',
    );
    return '$_temp0';
  }

  @override
  String get axtNotOpened => 'The AXT file was not opened.';

  @override
  String get axtNotOpenedTitle => 'AXT file not opened';

  @override
  String get axtUnreadable =>
      'This file is no AXT file this app can read, or it was changed after it was signed.';

  @override
  String get axtSendAgainFix =>
      'Ask for the file again, or write it again in the other app.';

  @override
  String get axtNotTaken => 'The records were not taken.';

  @override
  String get axtNotTakenTitle => 'Records not taken';

  @override
  String get axtPlaceRefused => 'This Device may not put them there.';

  @override
  String get axtPickAnotherFix =>
      'Pick another place, such as Unsorted, and take them again. Nothing was changed.';

  @override
  String axtUpdates(String note) {
    return 'Updates “$note”';
  }

  @override
  String axtDeletes(String note) {
    return 'Moves “$note” to the trash';
  }

  @override
  String get axtKeptChange => 'Kept your change';

  @override
  String axtRefusedRecord(String note) {
    return 'May not change “$note”';
  }

  @override
  String axtStaleRecord(String note) {
    return '“$note” has this already';
  }

  @override
  String axtRecordsTaken(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count records taken',
      one: '1 record taken',
    );
    return '$_temp0';
  }

  @override
  String get axtNothingChanged =>
      'Nothing changed: these records were taken before.';

  @override
  String get axtChangeRefused =>
      'This Device may not put them there, or may not change a Note they update.';

  @override
  String get packExportTitle => 'Export as Pack';

  @override
  String get packTickAll => 'Tick all';

  @override
  String get packUntickAll => 'Untick all';

  @override
  String packSize(String size) {
    return 'Size: $size';
  }

  @override
  String get packAddProfile => 'Add my Profile';

  @override
  String get packAddProfileHint =>
      'The receiver sees your name and picture, and can tell nobody changed the Pack.';

  @override
  String get packShare => 'Share…';

  @override
  String get packNothingTicked => 'Tick at least one Note.';

  @override
  String packPhoto(String size) {
    return 'Photo · $size';
  }

  @override
  String packRecording(String size) {
    return 'Recording · $size';
  }

  @override
  String packPhotoText(String text) {
    return 'Photo Text: $text';
  }

  @override
  String packTranscript(String text) {
    return 'Transcript: $text';
  }

  @override
  String packRoutine(String when) {
    return 'Routine: $when';
  }

  @override
  String packReminder(String when) {
    return 'Reminder: $when';
  }

  @override
  String get packFrog => 'Frog';

  @override
  String get packTitle => 'Pack';

  @override
  String packFrom(String name) {
    return 'From $name';
  }

  @override
  String packAddPerson(String name) {
    return 'Add $name to People';
  }

  @override
  String get packClaim => 'Claim as mine';

  @override
  String get packClaimHint =>
      'Unticked, each Note shows who it came from until you remove it.';

  @override
  String get packAdd => 'Add';

  @override
  String packAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notes added',
      one: '1 Note added',
    );
    return '$_temp0';
  }

  @override
  String get packSuffix => 'Pack';

  @override
  String get packNoArea => 'From a Pack';

  @override
  String get packNotSent => 'The Pack was not shared.';

  @override
  String get packNotSentTitle => 'Pack not shared';

  @override
  String get packNotWrittenCause =>
      'The file for the Pack could not be written.';

  @override
  String get packNotOpened => 'The Pack was not opened.';

  @override
  String get packNotOpenedTitle => 'Pack not opened';

  @override
  String get packUnreadable =>
      'This file is no Pack, or it was changed after it was made.';

  @override
  String get packFromBlocked => 'This Pack is from a person you blocked.';

  @override
  String get packAskAgainFix => 'Ask the person to send it again.';

  @override
  String removePackFrom(String name) {
    return 'Remove “From $name”';
  }

  @override
  String get feedbackTitle => 'Send feedback';

  @override
  String get feedbackSettingsDetail =>
      'Tell the developer what happened or what could be better. You see everything before it is sent.';

  @override
  String get feedbackTextLabel => 'What happened / what could be better';

  @override
  String get feedbackGoesAlong => 'What goes along';

  @override
  String get feedbackVersion => 'Version';

  @override
  String get feedbackSystem => 'OS and device';

  @override
  String get feedbackInstall => 'Install method';

  @override
  String get feedbackCrash => 'The last crash report';

  @override
  String get feedbackCrashNone => 'This phone keeps none.';

  @override
  String feedbackCrashFrom(String date) {
    return 'From $date';
  }

  @override
  String get feedbackTaps => 'The last notification taps';

  @override
  String get feedbackTapsNone => 'None so far.';

  @override
  String feedbackTapsKept(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count taps, without the Notes\' text',
      one: '1 tap, without the Notes\' text',
    );
    return '$_temp0';
  }

  @override
  String get feedbackNotes => 'Notes as a Pack';

  @override
  String get feedbackNotesHint => 'Pick them in the Pack\'s tree.';

  @override
  String feedbackNotesPicked(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notes',
      one: '1 Note',
    );
    return '$_temp0, $size';
  }

  @override
  String get feedbackPickNotes => 'Pick the Notes…';

  @override
  String get feedbackNotesTitle => 'Notes for the feedback';

  @override
  String get feedbackPreview => 'Preview: exactly this is sent';

  @override
  String feedbackPackAlong(String notes) {
    return 'With it, as a file: a Pack of $notes';
  }

  @override
  String get feedbackMail => 'Mail';

  @override
  String get feedbackShare => 'Share…';

  @override
  String get feedbackTextFirst => 'Write what happened first.';

  @override
  String get feedbackTooLongForMail =>
      'Too long for a mail link. Share sends all of it.';

  @override
  String get feedbackPackNotInMail =>
      'A mail link cannot carry the Pack. Share sends it along: pick your mail app there.';

  @override
  String get feedbackNotSent => 'The feedback was not shared.';

  @override
  String get feedbackNotSentTitle => 'Feedback not shared';

  @override
  String get undo => 'Undo';

  @override
  String get undoNoteTrashed => 'Moved to the trash';

  @override
  String get undoLineDeleted => 'Line deleted';

  @override
  String get undoEntryDeleted => 'Entry deleted';

  @override
  String get undoFrogTrashed => 'Frog moved to the trash';

  @override
  String get undoRoutineTrashed => 'Routine moved to the trash';

  @override
  String get undoReminderTrashed => 'Reminder moved to the trash';

  @override
  String get undoPackFromRemoved => '“From” label removed';

  @override
  String get undoSkipped => 'Skipped';

  @override
  String get undoTomorrow => 'The day after instead';

  @override
  String get linesRemoved => 'Removed Lines';

  @override
  String get selectNotes => 'Select';

  @override
  String get selectNote => 'Select this Note';

  @override
  String get stopSelecting => 'Stop selecting';

  @override
  String get selectAll => 'Select all';

  @override
  String get selectNone => 'Select none';

  @override
  String notesSelected(int count) {
    return '$count selected';
  }

  @override
  String get leaveDiscardTitle => 'Discard changes?';

  @override
  String get leaveDiscardBody =>
      'It can\'t be saved as it is, so leaving drops it.';

  @override
  String get leaveDiscard => 'Discard';

  @override
  String get leaveKeepEditing => 'Keep editing';

  @override
  String get backupOpenTitle => 'Take Notes back';

  @override
  String get backupOpenIntro =>
      'Open a Backup to bring Notes back from it, such as a Note deleted for good or an earlier version of a list. They come back as copies in new Areas; nothing else changes.';

  @override
  String get backupOpen => 'Open a Backup…';

  @override
  String get backupOpenPageTitle => 'Open a Backup';

  @override
  String get backupOpenUnlockIntro =>
      'Open it with your passphrase or with the recovery key from the Recovery Sheet. Nothing is restored: you pick the Notes to take back.';

  @override
  String get backupOpenStart => 'Open';

  @override
  String get backupOpenWorking => 'Opening… this takes a moment.';

  @override
  String get backupNotOpened => 'The Backup was not opened.';

  @override
  String get backupNotOpenedTitle => 'Backup not opened';

  @override
  String get backupOpenDamagedFix =>
      'Nothing was changed; try an older Backup.';

  @override
  String get backupNotesHint =>
      'Tick the Notes to take back. Each comes back as a copy in a new Area, with its files; the Notes on this Device stay as they are.';

  @override
  String backupNotesLocked(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'The Notes of $count locked Areas are left out until you unlock them.',
      one: 'The Notes of a locked Area are left out until you unlock it.',
    );
    return '$_temp0';
  }

  @override
  String get backupNotesUnlock => 'Unlock and show them';

  @override
  String get backupNotesUnlockTitle => 'Show the Notes of locked Areas';

  @override
  String get backupNoteTrashed => 'In the Trash';

  @override
  String get backupSuffix => 'Backup';

  @override
  String get backupNoArea => 'From a Backup';

  @override
  String get backupNotesNotAdded => 'The Notes were not added.';

  @override
  String get backupNotesNotAddedTitle => 'Notes not added';

  @override
  String get backupAddDamagedCause =>
      'The Backup file changed or could not be read again since it was opened.';

  @override
  String get backupAddDamagedFix => 'Nothing was added; open the Backup again.';

  @override
  String get tagsTitle => 'Tags';

  @override
  String get tagsNone =>
      'No tags yet. A word with # in front in a Note, such as #garden or #life/health, shows here.';

  @override
  String tagNotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notes',
      one: '1 Note',
    );
    return '$_temp0';
  }

  @override
  String get tagUnfold => 'Show the tags below';

  @override
  String get tagFold => 'Hide the tags below';

  @override
  String get allTags => 'All tags…';

  @override
  String get hiddenFromAi => 'Hidden from AI';

  @override
  String get hiddenFromAiByArea => 'Off, hidden by its Area';

  @override
  String get hiddenFromAiRefusedTitle => 'Hidden from AI';

  @override
  String hiddenFromAiRefusedBody(String names) {
    return '$names: hidden from AI. What is hidden from AI is not given to other people. Show it to the AI first.';
  }

  @override
  String get hiddenFromAiShow => 'Show to the AI';

  @override
  String get file => 'File';

  @override
  String get attachFile => 'Attach a file…';

  @override
  String get attachmentTextFromComputer =>
      'The text follows from the computer.';

  @override
  String attachmentPages(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pages',
      one: '1 page',
    );
    return '$_temp0';
  }

  @override
  String openFile(String name) {
    return 'Open $name';
  }

  @override
  String get fileRiskTitle => 'Open this file?';

  @override
  String fileRiskQuestion(String file) {
    return '\"$file\" could run a program. Open it anyway?';
  }

  @override
  String fileRiskAppQuestion(String file) {
    return '\"$file\" could install an app. Open it anyway?';
  }

  @override
  String fileRiskAddedBy(String person) {
    return '$person added it.';
  }

  @override
  String get fileRiskOpen => 'Open anyway';

  @override
  String get fileNotOpened => 'An Attachment was not opened.';

  @override
  String get fileNotOpenedTitle => 'Attachment not opened';

  @override
  String get fileNotHereCause => 'The Attachment is not on this Device yet.';

  @override
  String get fileNotHereFix => 'It comes with the next sync; nothing is lost.';

  @override
  String get fileNoAppCause =>
      'No app on this Device opens files of this kind.';

  @override
  String get fileNoAppFix =>
      'Install an app for it, or open the Attachment on the computer.';

  @override
  String get fileNotAttached => 'A file was not attached.';

  @override
  String get fileNotAttachedTitle => 'File not attached';

  @override
  String get fileTooLargeCause =>
      'It is larger than 256 MB, the most a file can be.';

  @override
  String get fileUnreadableCause => 'It could not be read on this Device.';

  @override
  String get fileNotAttachedFix =>
      'Nothing was written; the file is still where it was.';

  @override
  String get removeFileKeepText => 'Remove Attachment';

  @override
  String get removeFileQuestion => 'Remove this Attachment?';

  @override
  String get fileReadAgainFailed =>
      'The text of an Attachment could not be read.';

  @override
  String get fileReadAgainFailedTitle => 'Attachment not read';

  @override
  String get fileReadAgainCause =>
      'This Attachment could not be read on this Device.';

  @override
  String get attachment => 'Attachment';

  @override
  String hiddenFromAiAreaFirst(String names) {
    return '$names: hidden from AI. A Note in an Area hidden from AI is not given to other people. Take the mark off in the Area\'s menu in the Areas list first.';
  }

  @override
  String get captureNotFiledHidden => 'A Note was not filed.';

  @override
  String get captureNotFiledHiddenTitle => 'Note not filed';

  @override
  String get captureNotFiledHiddenCause =>
      'It is hidden from AI, and what is hidden from AI does not go into a Shared Area.';

  @override
  String get captureNotFiledHiddenFix =>
      'It stays where it was; take the mark off, then file it.';

  @override
  String get phoneAskTitle => 'Ask';

  @override
  String get phoneAskHint => 'Ask about your Notes';

  @override
  String get phoneAskButton => 'Ask';

  @override
  String get phoneAskEarlier => 'Earlier questions';

  @override
  String get phoneAskStartOver => 'Start over';

  @override
  String phoneAskAsking(String provider) {
    return 'Asking $provider…';
  }

  @override
  String phoneAskAskingReading(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notes read',
      one: '1 Note read',
    );
    return 'Asking $provider… $_temp0';
  }

  @override
  String get phoneAskStop => 'Stop';

  @override
  String get phoneAskFailureDetails => 'Details';

  @override
  String get phoneAskUnreadyModelCause =>
      'No model is named for Ask on this phone.';

  @override
  String phoneAskUnreadyKeyCause(String provider) {
    return '$provider has no API key on this phone.';
  }

  @override
  String phoneAskUnreadyUrlCause(String provider) {
    return 'This phone may not ask $provider at its address.';
  }

  @override
  String phoneAskSends(String provider, String model) {
    return 'Questions go from this phone to $provider, model $model. Only what the model finds and reads in your Notes is sent there, never what is Hidden from AI.';
  }

  @override
  String get phoneAskFromNotes => 'From these Notes';

  @override
  String get phoneAskAlsoRead => 'Also read';

  @override
  String get phoneAskKeep => 'Keep as Note';

  @override
  String get phoneAskKept => 'Kept as a Note';

  @override
  String phoneAskAddedTo(String title) {
    return 'Added to “$title”';
  }

  @override
  String get phoneAskNotShared => 'The answer was not shared.';

  @override
  String get phoneAskNotSharedTitle => 'Answer not shared';

  @override
  String get phoneAskShareNoApp => 'No app here can take the answer.';

  @override
  String get phoneAskReport => 'Report answer';

  @override
  String get phoneAskNotReported => 'The answer was not reported.';

  @override
  String get phoneAskNotReportedTitle => 'Answer not reported';

  @override
  String get phoneAskReportNoApp => 'No mail app here can take the report.';

  @override
  String get phoneAskReportNoAppFix =>
      'Install a mail app, then report the answer again.';

  @override
  String get phoneAskCut => 'The answer was cut off at its length limit.';

  @override
  String get phoneAskUnchecked => 'A source could not be checked.';

  @override
  String phoneAskUnreadyCause(String provider) {
    return '$provider is not set up on this phone yet.';
  }

  @override
  String get phoneAskUnreadyFix =>
      'Set it up under Provider, the gear at the top of Ask.';

  @override
  String get phoneAskUnreadyModel =>
      'Name a model under Provider, the gear at the top of Ask.';

  @override
  String get phoneAskUnreadyKey =>
      'Enter the API key under Provider, the gear at the top of Ask.';

  @override
  String get phoneAskUnreadyUrl =>
      'Use an https:// address under Provider, the gear at the top of Ask; http:// only on this phone or the home network.';

  @override
  String get phoneAskSwitch => 'Ask (experimental)';

  @override
  String get phoneAskSwitchDetail =>
      'Ask on the Dashboard, which asks the provider you enter here about your Notes, and Address by hand on the Sync page. An address typed before stays, and sync still tries it.';

  @override
  String get phoneAskProvider => 'Provider';

  @override
  String get phoneAskSetUp => 'Set up provider';

  @override
  String get phoneAskBotIntro =>
      'Ask asks a provider of your choice about your Notes, with your own API key. Old Brain Fix provides no model and no account.';

  @override
  String get phoneAskBotAnthropic => 'Anthropic (Claude)';

  @override
  String get phoneAskBotOpenai =>
      'OpenAI-compatible: DeepSeek, OpenRouter, Ollama, LM Studio and others';

  @override
  String get phoneAskBotUrl => 'Base URL';

  @override
  String get phoneAskBotUrlDetail =>
      'Empty asks Ollama on this phone. A model on your computer is reached by its address on the home network, such as http://192.168.1.20:11434/v1.';

  @override
  String get phoneAskBotUrlBad =>
      'Use an https:// address; http:// only on this phone or the home network.';

  @override
  String get phoneAskBotModel => 'Model';

  @override
  String get phoneAskBotModelHint => 'Such as deepseek-chat or llama3.2';

  @override
  String get phoneAskBotKey => 'API key';

  @override
  String get phoneAskBotKeyNone =>
      'None needed for a model on your home network';

  @override
  String get phoneAskBotKeyShow => 'Show the key';

  @override
  String get phoneAskBotKeyHide => 'Hide the key';

  @override
  String get phoneAskBotKeyStays =>
      'The key stays on this phone, in its secure storage: it is not synced and is in no Backup.';

  @override
  String get phoneAskBotThinks => 'Let the model think';

  @override
  String get phoneAskBotThinksDetail =>
      'Off asks the model to answer without thinking first. A model that always thinks, such as qwen3:4b, thinks anyway.';

  @override
  String get phoneAskBotChangesContext =>
      'Changes need a context of 16384 tokens or more. For Ollama, start it with OLLAMA_CONTEXT_LENGTH=16384: its default of 4096 cuts the request, and the model then gets nothing done.';

  @override
  String get phoneAskReadOnly => 'Read only';

  @override
  String get phoneAskMayChange => 'May change Notes';

  @override
  String get phoneAskModelOther => 'Other model…';

  @override
  String get phoneAskModelNoneYet => 'None';

  @override
  String get phoneAskChangesWaiting => 'Other changes by Ask wait in this chat';

  @override
  String get phoneAskChangesShow => 'Show';

  @override
  String phoneAskChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes, kept once you accept them',
      one: '1 change, kept once you accept it',
    );
    return '$_temp0';
  }

  @override
  String get phoneAskInspect => 'Inspect';

  @override
  String get phoneAskInspectClose => 'Close';

  @override
  String phoneAskShowAll(int count) {
    return 'Show all ($count more lines)';
  }

  @override
  String phoneAskFolded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unchanged lines',
      one: '1 unchanged line',
    );
    return '… $_temp0';
  }

  @override
  String get phoneAskEditStays =>
      'You changed this yourself after Ask did. Your edit stays.';

  @override
  String phoneAskAlsoAccepts(String names) {
    return 'Accept also keeps: $names';
  }

  @override
  String phoneAskAlsoRejects(String names) {
    return 'Reject also drops: $names';
  }

  @override
  String get phoneAskOtherChanges => 'Other changes by Ask that wait';

  @override
  String get phoneAskReviewAccept => 'Accept';

  @override
  String get phoneAskReviewReject => 'Reject';

  @override
  String get phoneAskAccepted => 'The changes by Ask were kept.';

  @override
  String get phoneAskRejected =>
      'The changes by Ask were rejected; nothing was kept.';

  @override
  String get phoneAskFieldPlace => 'Area or Topic';

  @override
  String get phoneAskFieldMerged => 'Merged into';

  @override
  String get phoneAskReviewLocked => 'In a locked Area';

  @override
  String get phoneAskKindNoteAdded => 'Notes added';

  @override
  String get phoneAskKindNoteFiled => 'Notes filed';

  @override
  String get phoneAskKindNoteMerged => 'Notes merged';

  @override
  String get phoneAskKindNoteTrashed => 'Notes moved to the trash';

  @override
  String get phoneAskKindNoteRestored => 'Notes restored';

  @override
  String get phoneAskKindNoteText => 'Texts changed';

  @override
  String get phoneAskKindNoteImportance => 'Importance changed';

  @override
  String get phoneAskKindList => 'Checklists and Shopping Lists changed';

  @override
  String get phoneAskKindLogin => 'Logins changed';

  @override
  String get phoneAskKindFrog => 'Frogs changed';

  @override
  String get phoneAskKindRoutine => 'Routines and Reminders changed';

  @override
  String get phoneAskKindPlace => 'Areas and Topics changed';

  @override
  String get phoneAskKindOther => 'Other changes';

  @override
  String get phoneAskBotNotSaved =>
      'The provider could not be kept on this phone.';

  @override
  String get phoneAskConsentTitle => 'Before your first question';

  @override
  String phoneAskConsentIntro(String provider, String model, String url) {
    return 'Your questions go from this phone to $provider, model $model, at $url.';
  }

  @override
  String phoneAskConsentWhat(String provider) {
    return 'What $provider receives:';
  }

  @override
  String get phoneAskConsentQuestion =>
      'Your question, and the questions and answers before it when you ask on.';

  @override
  String get phoneAskConsentNames =>
      'The names of your Areas, Topics and tags.';

  @override
  String get phoneAskConsentRoutines =>
      'Your Routines and Reminders with their check-offs, when the model lists them.';

  @override
  String get phoneAskConsentFound =>
      'The titles and short excerpts of the Notes its searches find.';

  @override
  String get phoneAskConsentRead =>
      'The Notes it reads in full, with their Sections, Transcripts, Photo Texts, Attachment Texts and Capture Context (when and where a Note was captured, the calendar event and the Bluetooth device).';

  @override
  String phoneAskConsentNever(String provider) {
    return 'Nothing Hidden from AI is sent, not even as a count. $provider handles what it receives under its own terms; Old Brain Fix and its developer receive nothing.';
  }

  @override
  String get phoneAskConsentAgain =>
      'Nothing is sent until you allow it. When you enter another provider, address or model, this phone asks you again.';

  @override
  String get phoneAskAllow => 'Allow';

  @override
  String get phoneAskFailedTitle => 'Not answered';

  @override
  String phoneAskKeyRefused(String provider) {
    return '$provider refused the API key.';
  }

  @override
  String get phoneAskKeyFix =>
      'Check the API key under Provider, the gear at the top of Ask.';

  @override
  String phoneAskProviderFailed(String provider) {
    return '$provider answered with an error.';
  }

  @override
  String get phoneAskProviderFix =>
      'Check the model\'s name under Provider, the gear at the top of Ask, or ask again later.';

  @override
  String phoneAskNoReply(String provider) {
    return 'No answer came from $provider.';
  }

  @override
  String get phoneAskNoReplyFix =>
      'Check this phone\'s network and the provider\'s address under Provider, the gear at the top of Ask, then ask again.';

  @override
  String phoneAskUnreadable(String provider) {
    return 'The answer from $provider could not be read.';
  }

  @override
  String get phoneAskUnreadableFix =>
      'Check that the base URL under Provider, the gear at the top of Ask, leads to an OpenAI-compatible API.';

  @override
  String get phoneAskTooManyRounds =>
      'The model searched too long without answering.';

  @override
  String get phoneAskNarrowerFix => 'Ask a narrower question.';

  @override
  String get phoneAskRefused => 'The model declined to answer this question.';

  @override
  String get phoneAskOtherWordsFix => 'Ask it in other words.';

  @override
  String get phoneAskStopped => 'The question was stopped.';

  @override
  String get phoneAskAgainFix => 'Ask again.';

  @override
  String get phoneAskUnknown => 'The question broke off without an answer.';

  @override
  String get handAddressLabel => 'Address by hand';

  @override
  String get handAddressHelp =>
      'For a VPN such as Tailscale: its name or address there, such as desk.tail1234.ts.net, with :port if needed. Tried when this network does not find it.';

  @override
  String get handAddressInvalid =>
      'Not an address. Type a name or an IP address, with :port if needed.';

  @override
  String get handAddressBadPort => 'The port must be a number from 1 to 65535.';

  @override
  String pdfPageOf(int page, int pages) {
    return 'Page $page of $pages';
  }

  @override
  String get openInOtherApp => 'Open in another app';

  @override
  String get grammarsTitle => 'Code languages';

  @override
  String get grammarsOpen => 'Code languages…';

  @override
  String get grammarsHint =>
      'Add a Sublime syntax file (.sublime-syntax) to colour code in another language. It colours code on all your Devices, only for you.';

  @override
  String get grammarAdd => 'Add grammar…';

  @override
  String grammarInPlaceOf(String name) {
    return 'Replaces the built-in grammar for $name';
  }

  @override
  String get grammarRemove => 'Remove';

  @override
  String grammarRefused(String file, String reason) {
    return '$file was not added: $reason';
  }

  @override
  String get spotNext => 'Next';

  @override
  String get spotSkip => 'Skip';

  @override
  String get spotDone => 'Got it';

  @override
  String get spotNoMoreTips => 'No more tips';

  @override
  String get settingsShowTips => 'Show tips again';

  @override
  String get settingsShowTipsDone => 'Each screen shows its tips again.';

  @override
  String get settingsTips => 'Tips';

  @override
  String get settingsTipsSwitch => 'Show tips';

  @override
  String get settingsTipsSwitchDetail =>
      'Each screen explains its buttons once.';

  @override
  String get spotAgendaToday =>
      'Today lists what is due; tick each one off once it is done.';

  @override
  String get spotAgendaUnsorted =>
      'Notes not filed yet wait here as Unsorted, to be sorted later.';

  @override
  String get spotAgendaAdd =>
      '+ makes a new Reminder or Routine, in Advanced a Session too.';

  @override
  String get spotAgendaQuiet =>
      'Quiet today: nothing rings until midnight, and everything still shows.';

  @override
  String get spotAgendaFold =>
      'Tap a day\'s heading to fold or unfold it; later days start folded.';

  @override
  String get spotAgendaProfile =>
      'Your picture opens your Profile, with Settings, Sync and Backups.';

  @override
  String get spotCaptureNudge =>
      'Each button saves the Note, and a Nudge reminds you to sort it then.';

  @override
  String get spotCaptureMore =>
      'Open in the editor saves the Note and opens it in the full editor.';

  @override
  String get captureOpenInEditor => 'Open in the editor';

  @override
  String get spotEditorKind =>
      'The kind makes this Note a Checklist, a Shopping List and more.';

  @override
  String get spotEditorPlace =>
      'Here you file the Note into an Area or a Topic.';

  @override
  String get spotEditorRemind =>
      'In +, Remind me… sets up a Reminder or a Routine for this Note.';

  @override
  String get spotEditorCodeLanguage =>
      'Here you also pick the language that colours this Code text.';

  @override
  String get spotEditorLinkedFrom =>
      'Linked from lists the Notes whose links lead to this one.';

  @override
  String get spotEditorAddPart =>
      'Add a part puts something new under the Note, with its own time.';

  @override
  String get spotAreaSearch => 'Search finds the Notes filed here.';

  @override
  String get spotAreaAdd => '+ makes a new Note or list, filed right here.';

  @override
  String get spotCardsView =>
      'This switches the cards between the compact and the detailed view.';

  @override
  String get spotUnsortedCard =>
      'Sort each Note: file it into an Area, merge it or set a Reminder.';

  @override
  String get spotRoutineSentence =>
      'Type when it is due, such as “every Monday at 08:00”.';

  @override
  String get spotRoutineTimes =>
      'Add a time of day; without one it is due all day.';

  @override
  String get spotRoutineHeadsUps =>
      'A heads-up tells you ahead of time, such as 20 min before.';

  @override
  String get spotRoutineRing =>
      'The sound it rings with on Android and the desktop; iPhones keep theirs for now.';

  @override
  String get spotRoutineOwnSound =>
      'A sound file or recording under 30 seconds for this Routine to ring with.';

  @override
  String get spotRoutineSave =>
      'Save keeps the schedule; going back saves it too.';

  @override
  String get spotSettingsSearch => 'Search finds any setting by a word in it.';

  @override
  String get spotSettingsShowTips =>
      'Show tips again brings back every tip on this Device.';

  @override
  String get spotSettingsFeatures =>
      'Simple or Advanced: Advanced also makes Tallies, Sessions, Frogs and Topics.';

  @override
  String get spotSettingsGrammar =>
      'Add grammar… colours code in one more language, on all your Devices.';

  @override
  String get spotSettingsTipsSwitch =>
      'Switched off, no screen shows a tip; No more tips does the same.';

  @override
  String get spotEditorFavourite =>
      'With Favourite on, this Note shows in Favourites on the Dashboard.';

  @override
  String get spotEditorFormatBar =>
      'While you type, the Format bar above the keyboard colours, covers, draws and adds images.';

  @override
  String get spotEditorLoginCode =>
      'Scan the site\'s QR code here; the current one-time code then shows, ready to copy.';

  @override
  String get spotSelectionAll =>
      'Select all selects every card this list shows, to act on them at once.';

  @override
  String get spotSettingsPasswords =>
      'Here your Logins fill passwords in other apps, and sites save passkeys in them.';

  @override
  String get spotSettingsPasswordsSave =>
      'After a sign-in in another app, Save puts its password into a Login.';

  @override
  String get spotSettingsDateStyle =>
      'Writes every date in numbers your way, on all your Devices.';

  @override
  String get spotSettingsSnoozeLevel =>
      'Put something off until the evening? Longer Snooze choices spare you snoozing it every hour.';

  @override
  String get spotCalendarAgenda =>
      'Shows your calendar\'s appointments among your Routines on the Agenda.';

  @override
  String get spotEditorShowFormatted =>
      'Shows the text read out of a document with its headings, bold and lists.';

  @override
  String get spotEditorRichPaste =>
      'Pasted from Word, Teams or a web page, text keeps headings, bold, lists and tables.';

  @override
  String get editorUndo => 'Undo';

  @override
  String get editorRedo => 'Redo';

  @override
  String get revertAllChanges => 'Revert all changes';

  @override
  String get revertAllQuestion => 'Revert all changes?';

  @override
  String get revertAllBody =>
      'The Note goes back to how it was when it was opened. Redo brings the changes back one by one.';

  @override
  String get revertAllConfirm => 'Revert';

  @override
  String get recordingPause => 'End a recording after a pause';

  @override
  String get recordingPauseDetail =>
      'Ends a voice recording on its own once you have said nothing this long, and keeps it as Stop does. Off: pauses are ignored.';

  @override
  String get recordingPauseOff => 'Off';

  @override
  String recordingPauseSeconds(int seconds) {
    return '$seconds s';
  }

  @override
  String get jobsTitle => 'Running';

  @override
  String get jobsNone => 'Nothing runs in the background.';

  @override
  String jobsSince(String time) {
    return 'Since $time';
  }

  @override
  String get jobsAbort => 'Abort';

  @override
  String get jobsStopping => 'Stopping…';

  @override
  String get jobsPause => 'Pause';

  @override
  String get jobsResume => 'Resume';

  @override
  String get jobsPaused => 'Paused';

  @override
  String get jobsPausing => 'Pausing…';

  @override
  String get jobsStopped => 'Stopped';

  @override
  String get jobsSync => 'Sync with a Device';

  @override
  String jobsSyncWith(String who) {
    return 'Sync · $who';
  }

  @override
  String get jobsSyncAbort =>
      'The sync under way ends first. Then there is no sync with it until Sync now or the next start.';

  @override
  String get jobsSyncStopped =>
      'Stopped: no sync with it until Sync now or the next start.';

  @override
  String jobsImport(String name) {
    return 'Import of $name';
  }

  @override
  String get jobsImportAbort => 'The Notes imported so far stay.';

  @override
  String jobsImportStopped(int done, int count) {
    return 'Stopped: $done of $count imported';
  }

  @override
  String get jobsImportEnded => 'Import stopped.';

  @override
  String get jobsTranscripts => 'Transcribing recordings';

  @override
  String get jobsPhotoTexts => 'Reading the text in photos';

  @override
  String get jobsAttachmentTexts => 'Reading attached files';

  @override
  String jobsRead(int done, int count) {
    return '$done of $count';
  }

  @override
  String get jobsReadAbort =>
      'The one being read ends first. The others wait until the next start.';

  @override
  String get jobsReadStopped =>
      'Stopped: the others wait until the next start.';

  @override
  String get jobsModelDownload => 'Downloading the speech model';

  @override
  String get jobsModelCopy => 'Copying the speech model';

  @override
  String get jobsModelStopped =>
      'Stopped. The Settings offer the speech model again.';

  @override
  String jobsAreaDeletion(String name) {
    return 'Deleting the Area $name';
  }

  @override
  String get jobsAreaAbort =>
      'The Notes moved so far stay where they went. The Area stays with the others.';

  @override
  String jobsAreaStopped(int moved, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Stopped: $moved of $count Notes moved',
      one: 'Stopped: $moved of 1 Note moved',
    );
    return '$_temp0';
  }

  @override
  String get jobsTrashEmptying => 'Emptying the trash';

  @override
  String get jobsMail => 'Fetching Mail';

  @override
  String jobsMailFetched(int done, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$done of $count Mails',
      one: '$done of 1 Mail',
    );
    return '$_temp0';
  }

  @override
  String get jobsMailAbort =>
      'The Mails taken so far stay Notes; the others stay in the Mailbox for the next fetch.';

  @override
  String jobsMailStopped(int done, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Stopped: $done of $count Mails fetched',
      one: 'Stopped: $done of 1 Mail fetched',
    );
    return '$_temp0';
  }

  @override
  String get loginCover => 'cover';

  @override
  String get loginAddresses => 'Addresses';

  @override
  String get loginAddressesHint =>
      'One a line: a web address, a domain or an app as androidapp:// and its package.';

  @override
  String get loginUsername => 'Username';

  @override
  String get loginPassword => 'Password';

  @override
  String get loginOneTimeCode => 'One-time code';

  @override
  String get loginOneTimeCodeNotSet => 'Not set up';

  @override
  String loginCodeLeft(int seconds) {
    return '$seconds s left';
  }

  @override
  String get loginCodeUnusable =>
      'Set up, but no code can be computed from it.';

  @override
  String get loginCodeScan => 'Scan QR code';

  @override
  String get loginCodePicture => 'QR code from a picture';

  @override
  String get loginCodePaste => 'Paste link';

  @override
  String get loginCodeHint =>
      'The otpauth:// link the site gives, or the secret alone as it shows it.';

  @override
  String get loginCodeRemoveTitle => 'Remove the one-time code?';

  @override
  String get loginCodeRemoveText =>
      'This Login no longer shows codes. The site still asks for one when you sign in until two-step sign-in is switched off there. The Note\'s History keeps the old secret.';

  @override
  String get loginCodeNotALink =>
      'This is neither an otpauth:// link nor a secret.';

  @override
  String get loginCodeCounterBased =>
      'This is a counter-based code (HOTP). Only codes that change with the time (TOTP) are supported.';

  @override
  String get loginCodeUnknownKind =>
      'This otpauth:// link is of a kind no code is computed of.';

  @override
  String get loginCodeSecret =>
      'The secret is missing or is not base32: letters A to Z and digits 2 to 7.';

  @override
  String get loginCodeAlgorithm =>
      'The link names a hash other than SHA1, SHA256 and SHA512.';

  @override
  String get loginCodeDigits =>
      'The link asks for codes of other than 6 or 8 digits.';

  @override
  String get loginCodePeriod =>
      'The link asks for a code to hold other than 1 to 300 seconds.';

  @override
  String get loginHasPasskey => 'Has a passkey';

  @override
  String get loginEmpty => 'Empty';

  @override
  String get loginCopy => 'Copy';

  @override
  String get loginChange => 'Change';

  @override
  String loginCopiedClears(int seconds) {
    return 'Copied. The clipboard is cleared in $seconds seconds.';
  }

  @override
  String get loginShowPassword => 'Show password';

  @override
  String get loginHidePassword => 'Hide password';

  @override
  String get loginGenerate => 'Make a password';

  @override
  String get loginGenerateLength => 'Length';

  @override
  String get loginGenerateLetters => 'Letters';

  @override
  String get loginGenerateDigits => 'Digits';

  @override
  String get loginGenerateSigns => 'Symbols';

  @override
  String get loginGenerateKept =>
      'Using it replaces the password. The old one stays in the Note\'s History.';

  @override
  String get loginGenerateAgain => 'Make another';

  @override
  String get loginGenerateUse => 'Use this password';

  @override
  String get makeLogin => 'Make a Login…';

  @override
  String get makeLoginTitle => 'Make a Login';

  @override
  String get makeLoginText =>
      'Each field offers the lines of this Note. Pick one or type.';

  @override
  String get makeLoginAddress => 'Web address';

  @override
  String get makeLoginLines => 'Lines of the Note';

  @override
  String get passwordsAreaName => 'Passwords';

  @override
  String get passwordsAreaOfferTitle => 'An Area for your passwords?';

  @override
  String get passwordsAreaOfferText =>
      'An Area named Passwords keeps your Logins together, locked with the Area Lock and hidden from AI. This Login moves into it.';

  @override
  String get passwordsAreaMake => 'Make Passwords Area';

  @override
  String get passwordsAreaLocked => 'The Area Passwords is made and locked.';

  @override
  String get passwordsAreaMadeTitle => 'Area Passwords made';

  @override
  String get passwordsAreaNotLocked =>
      'It is hidden from AI but not locked, as no PIN is set yet. To lock it, switch it on under Settings, Privacy, Area Locks: that asks for a new PIN first.';

  @override
  String get importPasswords => 'Import passwords';

  @override
  String get importPasswordsDetail =>
      'Each row of a CSV export of Chrome, Google Password Manager, Apple Passwords, Firefox, Bitwarden or KeePass becomes a Login in a new Area.';

  @override
  String get importMail => 'Mail';

  @override
  String get importMailDetail =>
      'Mails you forward to a mailbox of your own come in as Notes in the Area Mail.';

  @override
  String get mailboxMenu => 'Mailbox…';

  @override
  String get mailboxTitle => 'Mailbox';

  @override
  String get mailboxIntro =>
      'Forward the Mails you want to keep to a mailbox with IMAP or POP3. Each Mail fetched becomes a Note in the Area Mail. The setup goes to all your own Devices; each fetches for itself.';

  @override
  String get mailboxProtocol => 'How the Mailbox is reached';

  @override
  String get mailboxImap => 'IMAP';

  @override
  String get mailboxPop3 => 'POP3';

  @override
  String get mailboxPop3Deletes =>
      'Each Mail fetched is deleted from the Mailbox once its Note is kept.';

  @override
  String get mailboxAfterFetch => 'After fetching';

  @override
  String get mailboxAfterMove => 'Move into Old Brain Fix';

  @override
  String get mailboxAfterDelete => 'Delete';

  @override
  String get mailboxHost => 'Server';

  @override
  String get mailboxHostHint => 'imap.example.org';

  @override
  String get mailboxPort => 'Port';

  @override
  String get mailboxUsername => 'Username';

  @override
  String get mailboxPassword => 'Password';

  @override
  String get mailboxPasswordHelp =>
      'An app password, where your provider offers one.';

  @override
  String get mailboxPasswordKept =>
      'A password is kept. Leave this empty to keep it.';

  @override
  String get mailboxRefused =>
      'Fill in the server and the username; the port is a number from 1 to 65535.';

  @override
  String get mailboxSaved => 'Saved.';

  @override
  String get mailboxFetchNow => 'Fetch now';

  @override
  String get mailboxFetching => 'Fetching…';

  @override
  String get mailboxRemove => 'Remove the Mailbox…';

  @override
  String get mailboxRemoveTitle => 'Remove the Mailbox?';

  @override
  String get mailboxRemoveAsk =>
      'No Device of yours fetches from it any more, and its password is forgotten. The Area Mail, its Notes and the Mails in the Mailbox stay.';

  @override
  String mailboxLast(String time) {
    return 'Last fetch at $time';
  }

  @override
  String get mailFetchedNone => 'No new Mails.';

  @override
  String mailFetchedTaken(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Mails became Notes.',
      one: '1 Mail became a Note.',
    );
    return '$_temp0';
  }

  @override
  String mailFetchedHeld(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Mails were Notes already.',
      one: '1 Mail was a Note already.',
    );
    return '$_temp0';
  }

  @override
  String mailFetchedTooLarge(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Mails are too large and stay in the Mailbox.',
      one: '1 Mail is too large and stays in the Mailbox.',
    );
    return '$_temp0';
  }

  @override
  String mailFetchedFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Mails could not be read and stay in the Mailbox.',
      one: '1 Mail could not be read and stays in the Mailbox.',
    );
    return '$_temp0';
  }

  @override
  String mailFetchedLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Mails wait for the next fetch.',
      one: '1 Mail waits for the next fetch.',
    );
    return '$_temp0';
  }

  @override
  String get mailFetchFailed =>
      'The fetch failed. The Mails stay in the Mailbox for the next one.';

  @override
  String get mailProblemNotSetUp => 'No Mailbox with a password is set up.';

  @override
  String get mailProblemArea => 'This Device may not write in the Area Mail.';

  @override
  String get mailProblemUnreachable =>
      'Cannot reach the server. Check the server, the port and the connection.';

  @override
  String get mailProblemCertificate =>
      'The server\'s certificate is not trusted.';

  @override
  String get mailProblemLogin => 'The server refused the username or password.';

  @override
  String get mailProblemServer => 'The server refused a command.';

  @override
  String mailServerSaid(String said) {
    return 'The server says: $said';
  }

  @override
  String get secretShow => 'Show what is typed';

  @override
  String get secretHide => 'Hide what is typed';

  @override
  String get importPasswordsReading => 'Reading the passwords…';

  @override
  String importPasswordsSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rows were skipped:',
      one: '1 row was skipped:',
    );
    return '$_temp0';
  }

  @override
  String importPasswordsSkippedDetails(int noSecret, int notLogin) {
    return 'No password and no address: $noSecret\nNot a login, such as a note: $notLogin';
  }

  @override
  String get importPasswordsNothing => 'No password found to import.';

  @override
  String get importPasswordsNothingCause =>
      'The file holds no row with a password or an address; rows of another kind, such as notes, are skipped.';

  @override
  String get importPasswordsNothingFix =>
      'Export the passwords again and pick that file. Nothing was changed.';

  @override
  String get importPasswordsNotExport => 'This file is no password export.';

  @override
  String get importPasswordsNotExportCause =>
      'Its first row names none of the columns that Chrome, Google Password Manager, Apple Passwords, Firefox, Bitwarden, KeePassXC or KeePass write, or it is larger than 16 MB.';

  @override
  String get importPasswordsNotExportFix =>
      'Export the passwords as a CSV file from one of them and pick that file. Nothing was changed.';

  @override
  String get importPasswordsFailed => 'The passwords could not be imported.';

  @override
  String get importPasswordsFailedCause => 'The file could not be read.';

  @override
  String get importPasswordsFailedFix =>
      'Nothing was imported. Save the file on the phone and import it from there.';

  @override
  String get passwordsImportOfferTitle => 'Lock this Area and hide it from AI?';

  @override
  String passwordsImportOfferText(String area) {
    return 'The Area $area holds the imported Logins. With the Area Lock it opens only with the PIN, and no AI reads it.';
  }

  @override
  String get passwordsImportOfferMake => 'Lock and hide';

  @override
  String get passwordsImportLocked => 'The Area is locked and hidden from AI.';

  @override
  String get passwordsImportHiddenTitle => 'Area hidden from AI';

  @override
  String loginSecretsTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Include the passwords and one-time codes of $count Logins?',
      one: 'Include the password and one-time code of 1 Login?',
    );
    return '$_temp0';
  }

  @override
  String get loginSecretsText =>
      'Without them, a Login goes with its name, username and addresses.';

  @override
  String get loginSecretsNo => 'No';

  @override
  String get loginSecretsInclude => 'Include them';

  @override
  String get legacyTitle => 'Legacy Contacts';

  @override
  String get backupLegacyIntro =>
      'People you trust can open your Backups once you are gone, each with a Legacy Sheet of their own and their Device together.';

  @override
  String backupLegacyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Legacy Contacts named.',
      one: '1 Legacy Contact named.',
      zero: 'No Legacy Contact named yet.',
    );
    return '$_temp0';
  }

  @override
  String get backupLegacyOpen => 'Show Legacy Contacts';

  @override
  String get legacyIntro =>
      'A Legacy Contact is a Device of another person. Whenever it syncs with one of your Devices, it receives your newest Backup, sealed again for it, and keeps only the newest. It opens it only together with that person\'s Legacy Sheet, every lock included; neither opens anything alone.';

  @override
  String get legacyNoBackups =>
      'A Legacy copy is made with each Backup, and Backups are not set up yet. Without them, a Legacy Contact receives nothing.';

  @override
  String get legacySetUpBackups => 'Set up Backups';

  @override
  String get legacyStale =>
      'The last Legacy copy was made for other Legacy Contacts than those named now. The next Backup makes a new one.';

  @override
  String get legacyNameTitle => 'Name a Legacy Contact';

  @override
  String get legacyNameText =>
      'Their Device receives your newest Backup at every sync and opens it only with the Legacy Sheet you give them.';

  @override
  String legacyDevice(String name) {
    return 'Device: $name';
  }

  @override
  String get legacyPersonUnknown => 'Unknown person';

  @override
  String legacyRemoveTitle(String name) {
    return 'Remove $name as a Legacy Contact?';
  }

  @override
  String get legacyRemoveText =>
      'Their Legacy Sheet then opens no Backup made after this. Their Device is told to delete the copy it holds.';

  @override
  String get legacyWaitingForBackup => 'Waiting for the next Backup.';

  @override
  String get legacyWaitingToMeet =>
      'Waiting to meet: the copy goes over at the next sync with their Device.';

  @override
  String legacySent(String date) {
    return 'Copy sent: the Backup of $date.';
  }

  @override
  String get legacySheetTitle => 'Legacy Sheet';

  @override
  String get legacySheetIntro =>
      'Print it for this person, or save it somewhere safe for them. Its key opens their copy only on their Device.';

  @override
  String get legacyNoCandidates =>
      'Only the Devices of people you share an Area with can be named.';

  @override
  String get legacySheetNotOut => 'The Legacy Sheet was not printed or shared.';

  @override
  String get legacySheetNotOutTitle => 'Legacy Sheet not handed over';

  @override
  String get legacySheetNoApp => 'No app here can take the Legacy Sheet.';

  @override
  String get legacySheetFailedCause =>
      'The file for the Legacy Sheet could not be written.';

  @override
  String get legacySheetPdfTitle => 'Old Brain Fix: Legacy Sheet';

  @override
  String legacySheetFrom(String name) {
    return 'From: $name';
  }

  @override
  String legacySheetFor(String person, String device) {
    return 'For: $person, Device $device';
  }

  @override
  String legacySheetPdfIntro(String owner) {
    return '$owner named you a Legacy Contact. Your Device receives the newest Backup of $owner whenever it syncs with one of their Devices. This key and that Device together open it, every lock included; neither opens anything alone. Keep this sheet apart from the Device.';
  }

  @override
  String get legacySheetKey => 'Legacy key';

  @override
  String legacySheetStepOpen(String owner) {
    return 'When the time comes, open the Legacy copy of $owner in Old Brain Fix on that Device, and type this key or scan the QR code.';
  }

  @override
  String legacySheetStepRemoved(String owner) {
    return 'Should $owner remove you as a Legacy Contact, this key opens no Backup made after that.';
  }

  @override
  String get legacyHeldTitle => 'Legacies you hold';

  @override
  String get legacyHeldIntro =>
      'Copies of other people\'s Backups that this Device holds as their Legacy Contact. Each opens with the key on the Legacy Sheet they gave you, into a space of its own beside your Notes.';

  @override
  String legacyHeldBackup(String date) {
    return 'Backup of $date';
  }

  @override
  String get legacyOpen => 'Open';

  @override
  String legacySpaceName(String name) {
    return 'Legacy of $name';
  }

  @override
  String legacySpaceOpenedOn(String date) {
    return 'Opened on $date';
  }

  @override
  String legacySpaceCloseTitle(String space) {
    return 'Close $space?';
  }

  @override
  String get legacySpaceCloseText =>
      'It is deleted from this Device. Areas you took over stay in your Notes, and the copy you hold opens again with the Legacy Sheet.';

  @override
  String get legacySpaceNotClosed => 'The Legacy was not closed.';

  @override
  String get legacySpaceNotClosedTitle => 'Legacy not closed';

  @override
  String get legacySpaceNotClosedCause =>
      'Its files on this Device could not be deleted.';

  @override
  String legacyOpenTitle(String person) {
    return 'Open the Legacy of $person';
  }

  @override
  String legacyOpenIntro(String person) {
    return 'Type the Legacy key from the Legacy Sheet of $person, or scan its QR code. The key opens the copy only on this Device.';
  }

  @override
  String get legacyOpenScan => 'Scan the Legacy Sheet';

  @override
  String get legacyOpening => 'Opening… this takes a moment.';

  @override
  String get legacyOpenNotAKey =>
      'That is not a Legacy key. Check it against the Legacy Sheet.';

  @override
  String get legacyOpenWrong =>
      'This key does not open the copy on this Device. Check it against the Legacy Sheet of this person.';

  @override
  String get legacyOpenNoKey =>
      'No Legacy key was found in the picture. Try again a little closer, or type the key.';

  @override
  String get legacyNotOpened => 'The Legacy was not opened.';

  @override
  String get legacyNotOpenedTitle => 'Legacy not opened';

  @override
  String get legacyDamagedCause => 'The Legacy copy is damaged or incomplete.';

  @override
  String get legacyDamagedFix =>
      'Nothing was changed. A new copy comes only with a Backup of this person.';

  @override
  String get legacyOpenFailedCause =>
      'The Legacy copy could not be read into a space of its own.';

  @override
  String get legacySpaceUnreadable =>
      'Its files on this Device could not be read.';

  @override
  String get legacySpaceUnreadableFix =>
      'Close it, and open the copy you hold again with the Legacy Sheet.';

  @override
  String legacySpaceBand(String space) {
    return '$space: nothing here syncs or rings.';
  }

  @override
  String get legacySpaceIntro =>
      'Take an Area over to keep its Notes, Logins and files in your own Notes. Routines, Reminders and Frogs stay here.';

  @override
  String get legacySpaceEmpty => 'There are no Notes in it.';

  @override
  String legacyAreaNotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notes',
      one: '1 Note',
      zero: 'No Notes',
    );
    return '$_temp0';
  }

  @override
  String get legacyShowNotes => 'Show Notes';

  @override
  String get legacyTakeOver => 'Take over into my Notes';

  @override
  String legacyTakenOver(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notes taken over',
      one: '1 Note taken over',
    );
    return '$_temp0';
  }

  @override
  String get legacyNotTakenOver => 'The Area was not taken over.';

  @override
  String get legacyNotTakenOverTitle => 'Area not taken over';

  @override
  String get legacyNotTakenOverCause =>
      'A photo, recording or file of it is missing in the Legacy.';

  @override
  String get legacySuffix => 'Legacy';

  @override
  String get legacyNoArea => 'From a Legacy';

  @override
  String get legacyNotesReadOnly =>
      'Read here. To change these Notes, take their Area over into your own Notes.';

  @override
  String get favouritesTitle => 'Favourites';

  @override
  String get favourite => 'Favourite';

  @override
  String get addToFavourites => 'Add to Favourites';

  @override
  String get removeFromFavourites => 'Remove from Favourites';

  @override
  String get favouritesEmpty =>
      'Star Areas, Topics and Notes to find them here.';

  @override
  String get favouritesAreas => 'Areas';

  @override
  String get favouritesTopics => 'Topics';

  @override
  String get favouritesNotes => 'Notes';

  @override
  String get areaTopicsHeading => 'Topics';

  @override
  String get areaNotesHeading => 'Notes';

  @override
  String favouritesLocked(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Favourites in locked Areas',
      one: '1 Favourite in locked Areas',
    );
    return '$_temp0';
  }

  @override
  String get favouritesUnlock => 'Show the Favourites in locked Areas';

  @override
  String get areaExport => 'Export';

  @override
  String get groomingTitle => 'Grooming';

  @override
  String get groomingUnlock => 'Search the locked Areas too';

  @override
  String groomingSection(String section) {
    String _temp0 = intl.Intl.selectLogic(section, {
      'duplicates': 'Same content',
      'junk': 'Junk',
      'importAreas': 'Import Areas',
      'versions': 'Versions',
      'subjects': 'One subject',
      'samePerson': 'Same Person',
      'sameNames': 'Same name',
      'other': 'Empty places',
    });
    return '$_temp0';
  }

  @override
  String get groomingSearching => 'Searching…';

  @override
  String get groomingNothing => 'Nothing to tidy up.';

  @override
  String get groomingFailed =>
      'The search did not finish. Open Grooming again to search anew.';

  @override
  String groomingDuplicates(int count) {
    return '$count Notes with the same content';
  }

  @override
  String groomingDuplicatesProposal(int others) {
    String _temp0 = intl.Intl.pluralLogic(
      others,
      locale: localeName,
      other: 'Do it keeps the first and moves the other $others to the trash.',
      one: 'Do it keeps the first and moves the other one to the trash.',
    );
    return '$_temp0 Their Routines, Reminders and links go to the one kept.';
  }

  @override
  String groomingEmpty(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count empty Notes',
      one: '1 empty Note',
    );
    return '$_temp0';
  }

  @override
  String get groomingEmptyNote => 'Empty Note';

  @override
  String groomingAllChecked(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Checklists with every Line checked',
      one: '1 Checklist with every Line checked',
    );
    return '$_temp0';
  }

  @override
  String groomingJunkProposal(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Do it moves them to the trash.',
      one: 'Do it moves it to the trash.',
    );
    return '$_temp0';
  }

  @override
  String groomingImportArea(String area, int count, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notes',
      one: '1 Note',
    );
    return '$area: $_temp0 since $date';
  }

  @override
  String get groomingImportProposal =>
      'Do it opens the Area, where its Notes can be filed or deleted. Nothing is moved by itself.';

  @override
  String get groomingDoIt => 'Do it';

  @override
  String get groomingLater => 'Later';

  @override
  String groomingVersions(int count) {
    return '$count versions of one Note';
  }

  @override
  String groomingVersionsProposal(String why, int others) {
    String _temp0 = intl.Intl.selectLogic(why, {
      'copyName':
          'One is named as a copy of another, as “(conflicted copy)” or “(1)”.',
      'lines': 'One holds at least 80 % of the lines of another.',
      'other': 'They are versions of one Note.',
    });
    String _temp1 = intl.Intl.pluralLogic(
      others,
      locale: localeName,
      other:
          'Do it merges the other $others into the first, where they become Sections.',
      one: 'Do it merges the other one into the first, where it becomes a Section.',
    );
    return '$_temp0 $_temp1 Their Routines and Reminders show under the one kept, and links go to it.';
  }

  @override
  String groomingSubject(int count) {
    return '$count Notes about one subject';
  }

  @override
  String groomingSubjectProposal(String why, int others) {
    String _temp0 = intl.Intl.selectLogic(why, {
      'title': 'They have the same title.',
      'tags': 'They have the same tags.',
      'words': 'They have many rare words in common.',
      'other': 'They are about one subject.',
    });
    String _temp1 = intl.Intl.pluralLogic(
      others,
      locale: localeName,
      other:
          'Do it merges the other $others into the first, where they become Sections.',
      one: 'Do it merges the other one into the first, where it becomes a Section.',
    );
    return '$_temp0 $_temp1 Their Routines and Reminders show under the one kept, and links go to it.';
  }

  @override
  String groomingSamePerson(int count) {
    return '$count Persons that are one';
  }

  @override
  String groomingSamePersonProposal(int others) {
    String _temp0 = intl.Intl.pluralLogic(
      others,
      locale: localeName,
      other: 'Do it joins the second into the first, asking where they differ; the others follow one at a time.',
      one: 'Do it joins the second into the first, asking where they differ.',
    );
    return 'Same name, and a phone number or email address in common or none at all. $_temp0';
  }

  @override
  String deskGroomingSamePerson(int others) {
    String _temp0 = intl.Intl.pluralLogic(
      others,
      locale: localeName,
      other: 'Join the second Person into the first, then the others one at a time: same name, and a phone number or email address in common or none at all',
      one: 'Join the second Person into the first: same name, and a phone number or email address in common or none at all',
    );
    return '$_temp0';
  }

  @override
  String groomingMerged(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notes merged into $name',
      one: '1 Note merged into $name',
    );
    return '$_temp0';
  }

  @override
  String groomingSameAreas(String name) {
    return 'Two Areas named $name';
  }

  @override
  String groomingSameTopics(String name, String area) {
    return 'Two Topics named $name in $area';
  }

  @override
  String get groomingSameAreasProposal =>
      'Do it merges the second Area into the first: its Notes and Topics move there, a Topic named as one of the first merges into that one, and the second Area is gone. The first keeps its name, colour and icon. This cannot be undone.';

  @override
  String get groomingSameTopicsProposal =>
      'Do it merges the second Topic into the first: its Notes move there, and the second Topic is gone. The first keeps its name and icon. This cannot be undone.';

  @override
  String get groomingSameApart =>
      'These two cannot be merged here: they are shared differently, one is locked, or this Device does not manage them. A new name tells them apart.';

  @override
  String groomingSameFirst(String kind, String what) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'area': 'The first Area',
      'other': 'The first Topic',
    });
    return '$_temp0: $what';
  }

  @override
  String groomingSameSecond(String kind, String what) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'area': 'The second Area',
      'other': 'The second Topic',
    });
    return '$_temp0: $what';
  }

  @override
  String groomingSameAreaHolds(int notes, int topics) {
    String _temp0 = intl.Intl.pluralLogic(
      notes,
      locale: localeName,
      other: '$notes Notes',
      one: '1 Note',
      zero: 'no Note',
    );
    String _temp1 = intl.Intl.pluralLogic(
      topics,
      locale: localeName,
      other: '$topics Topics',
      one: '1 Topic',
      zero: 'no Topic',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String groomingSameTopicHolds(int notes) {
    String _temp0 = intl.Intl.pluralLogic(
      notes,
      locale: localeName,
      other: '$notes Notes',
      one: '1 Note',
      zero: 'no Note',
    );
    return '$_temp0';
  }

  @override
  String get groomingSameTurn => 'Turn round';

  @override
  String groomingSameRename(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'area': 'Rename the second',
      'other': 'Rename the second',
    });
    return '$_temp0';
  }

  @override
  String groomingSameRenameFirst(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'area': 'Rename the first',
      'other': 'Rename the first',
    });
    return '$_temp0';
  }

  @override
  String get splitToOwnNote => 'Split to own Note';

  @override
  String get splitDone => 'Moved to its own Note';

  @override
  String get splitOpen => 'Open';

  @override
  String get sectionTextFormat => 'Text format of this Section';

  @override
  String get spotEditorSplit =>
      'Mark text, then Split to own Note makes it a Note of its own.';

  @override
  String get relateTo => 'Relate to…';

  @override
  String get relations => 'Related';

  @override
  String get relateHow => 'How is it related?';

  @override
  String get relate => 'Relate';

  @override
  String get relationNoteHint => 'About this Relation (optional)';

  @override
  String get relationNoteTooLong =>
      'Too long for a Relation. Shorten the text.';

  @override
  String get removeRelation => 'Remove Relation';

  @override
  String get undoRelationRemoved => 'Relation removed';

  @override
  String get noNoteToRelateTo => 'There is no other Note to relate to.';

  @override
  String relationLine(String kind, String note) {
    return '$kind: $note';
  }

  @override
  String get relationRelated => 'Related to';

  @override
  String get relationPartOf => 'Part of';

  @override
  String get relationHasPart => 'Has part';

  @override
  String get relationAbout => 'About';

  @override
  String get relationWrittenAboutIn => 'Written about in';

  @override
  String get relationMet => 'Met';

  @override
  String get relationFollows => 'Follows';

  @override
  String get relationFollowedBy => 'Followed by';

  @override
  String get spotEditorRelate =>
      'Relate this Note to another, such as a day to its trip.';

  @override
  String get spotEditorMakeLogin =>
      'Make a Login of this Note\'s lines, each field picked or typed.';

  @override
  String get partTakeOut => 'Take out of this document';

  @override
  String get spotEditorParts =>
      'A Note\'s parts show below it. Drag one by its handle to move it.';

  @override
  String get spotEditorPerson =>
      'A Person keeps names, birthday, phone numbers and addresses; Search finds it by them.';

  @override
  String get spotEditorPersonBirthday =>
      'A birthday reminds you every year, all day; you can delete its Routine.';

  @override
  String get spotEditorAccount =>
      'Balance and monthly sums of transactions in one currency; record a transfer in both accounts.';

  @override
  String get readPageBack => 'Back';

  @override
  String get readPageNext => 'Next';

  @override
  String readPageOf(int page, int pages) {
    return 'Page $page of $pages';
  }

  @override
  String get readWholeNote => 'Whole Note';

  @override
  String get readInPages => 'Read in pages';

  @override
  String get spotReadPages =>
      'A long Note reads in pages. Whole Note shows it all at once.';

  @override
  String get importPeople => 'People';

  @override
  String get importPeopleReading => 'Making the Persons…';

  @override
  String get importContacts => 'Import contacts';

  @override
  String get importContactsDetail =>
      'Pick people from this phone\'s contacts. Each becomes a Person in the Area People; nothing stays linked.';

  @override
  String get importVcards => 'Import a vCard file';

  @override
  String get importVcardsDetail =>
      'Each contact of a .vcf file becomes a Person in the Area People.';

  @override
  String get exportVcards => 'Export people as vCard';

  @override
  String get exportVcardsDetail =>
      'All your Persons in one .vcf file, for an address book.';

  @override
  String get writeAllToPhone => 'Write all to phone';

  @override
  String get writeAllToPhoneDetail =>
      'Adds every Person to this phone\'s contacts, as new contacts each time.';

  @override
  String get writeToPhone => 'Write to phone';

  @override
  String get contactsNone => 'This phone has no contacts.';

  @override
  String get contactsNoName => '(no name)';

  @override
  String contactsImport(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Import $count people',
      one: 'Import 1 person',
      zero: 'Import',
    );
    return '$_temp0';
  }

  @override
  String get contactsNotAllowed => 'The contacts could not be read.';

  @override
  String get contactsNotAllowedCause =>
      'Old Brain Fix may not use this phone\'s contacts.';

  @override
  String get contactsNotAllowedFix =>
      'Allow Contacts for Old Brain Fix in the phone\'s settings, then try again.';

  @override
  String get contactsWriteNotAllowed =>
      'Nothing was written to the phone\'s contacts.';

  @override
  String get contactsWriteFailed => 'The contacts could not be written.';

  @override
  String get contactsWriteFailedCause =>
      'The phone\'s contacts did not take them.';

  @override
  String contactsWritten(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Persons were added to this phone\'s contacts.',
      one: '1 Person was added to this phone\'s contacts.',
    );
    return '$_temp0';
  }

  @override
  String peopleAdded(int count, String area) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Persons went into the Area $area.',
      one: '1 Person went into the Area $area.',
    );
    return '$_temp0';
  }

  @override
  String peopleUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Persons already there got new details.',
      one: '1 Person already there got new details.',
    );
    return '$_temp0';
  }

  @override
  String peopleSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cards named nobody and were skipped.',
      one: '1 card named nobody and was skipped.',
      zero: 'No card was skipped.',
    );
    return '$_temp0';
  }

  @override
  String get peopleNothing => 'No person found to import.';

  @override
  String get peopleNothingCause =>
      'The file holds no vCard that names a person.';

  @override
  String get peopleNothingFix =>
      'Pick a .vcf file an address book exported. Nothing was changed.';

  @override
  String get vcardsFailed => 'The vCard file could not be read.';

  @override
  String get vcardsFailedCause =>
      'It could not be read, or it is larger than 32 MB.';

  @override
  String get vcardsFailedFix =>
      'Nothing was imported. Export the contacts again and import the new file.';

  @override
  String get peopleFailed => 'The Persons could not all be made.';

  @override
  String get peopleFailedCause => 'Writing them on this Device failed.';

  @override
  String get peopleFailedFix =>
      'The Persons made before stay. Import the rest again.';

  @override
  String get vcardsNoPeople => 'There is no Person to write.';

  @override
  String get vcardsNotSent => 'The vCard file was not sent.';

  @override
  String get vcardsNotSentCause =>
      'The file could not be written on this phone.';

  @override
  String get spotImportsPeople =>
      'People come from this phone\'s contacts or a vCard file into the Area People.';

  @override
  String get contactsWrittenDone => 'Written to the phone\'s contacts.';

  @override
  String get categoryIncome => 'Income';

  @override
  String get categoryRent => 'Rent';

  @override
  String get categoryFood => 'Food';

  @override
  String get categoryTransport => 'Transport';

  @override
  String get categoryHealth => 'Health';

  @override
  String get categoryInsurance => 'Insurance';

  @override
  String get categoryLeisure => 'Leisure';

  @override
  String get categoryShopping => 'Shopping';

  @override
  String get settingsCategories => 'Categories';

  @override
  String get categoriesHint =>
      'The categories your transactions are summed by, the same on all your Devices. A new name shows on every transaction of the category.';

  @override
  String get categoryAdd => 'Add category';

  @override
  String get categoryRenameTitle => 'Rename category';

  @override
  String get categoryTransferBuiltIn =>
      'Built in: money between your own accounts';

  @override
  String get categoryNameTaken => 'Another category already has this name.';

  @override
  String get categoryNameReserved => 'A name can\'t start with “oldbrainfix.”.';

  @override
  String categoryRemoveTitle(String name) {
    return 'Remove $name?';
  }

  @override
  String get categoryRemoveText =>
      'Its transactions keep it. Its payee rules are removed.';

  @override
  String get payeeRulesHeading => 'Payee rules';

  @override
  String get payeeRulesHint =>
      'When you save a transaction with a payee and a category, every later transaction of that payee gets that category.';

  @override
  String get payeeRulesNone => 'No payee rules yet.';

  @override
  String get payeeRuleRemoved => 'Payee rule removed';

  @override
  String get spotSettingsCategories =>
      'Rename, add or remove the categories of your transactions; payee rules fill them in.';

  @override
  String get accountImportStatement => 'Import statement';

  @override
  String get statementColumnsTitle => 'Import columns';

  @override
  String get statementColumnsHint =>
      'Pick the columns of the file. They are remembered for this account.';

  @override
  String get statementColumnChoose => 'Choose a column';

  @override
  String get statementColumnNone => 'None';

  @override
  String get statementFirstRow => 'First row';

  @override
  String get statementNoRow => 'No row can be read with these columns.';

  @override
  String get statementImport => 'Import';

  @override
  String statementImported(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count transactions imported',
      one: '1 transaction imported',
    );
    return '$_temp0';
  }

  @override
  String statementThere(int count) {
    return '$count already there';
  }

  @override
  String statementNotRead(int count) {
    return '$count not read';
  }

  @override
  String statementPending(int count) {
    return '$count pending, left out';
  }

  @override
  String get statementColumnPayeeOut => 'Payee for money out';

  @override
  String get statementColumnPayeeIn => 'Payee for money in';

  @override
  String get statementColumnStatus => 'Status';

  @override
  String get statementColumnReference => 'Bank reference';

  @override
  String get statementColumnTextAdd => 'Add a text column';

  @override
  String get transactionDetails => 'Bank details';

  @override
  String get financesAiReadsDetails => 'AI reads the bank details';

  @override
  String get financesAiReadsDetailsDetail =>
      'Ask and the AI see the IBAN, mandate and the other columns of your statements. Off: only the day, amount, payee, category and text.';

  @override
  String statementNothing(String details) {
    return 'Nothing imported: $details.';
  }

  @override
  String get statementNoneRead =>
      'Nothing imported: no row of the statement could be read.';

  @override
  String statementOtherCurrency(String statement, String account) {
    return 'Nothing imported: the statement is in $statement, the account keeps $account.';
  }

  @override
  String get statementNone => 'This file is no bank statement (CAMT or CSV).';

  @override
  String get statementUnreadable => 'The file could not be read.';

  @override
  String get spotEditorImportStatement =>
      'Import your bank\'s CAMT or CSV statement; transactions already there are skipped.';

  @override
  String get phoneAskModelsNone =>
      'No list from the provider. Type the model\'s name.';

  @override
  String phoneAskModelRemove(String model) {
    return 'Remove $model from the list';
  }

  @override
  String get spotAskModel =>
      'Pick the model from the provider\'s list or type its name; it stays picked.';

  @override
  String get phoneAskNewChat => 'New chat';

  @override
  String get phoneAskChats => 'Chats';

  @override
  String get spotAskNewChat =>
      'New chat keeps this chat under Chats, where you open it again later.';

  @override
  String get spotAskReview =>
      'Under its answer, Ask shows what it changed; nothing is kept until you accept it.';

  @override
  String get spotOwnEmoji =>
      'Type or paste an emoji here, and it becomes the icon.';

  @override
  String get spotSyncNow =>
      'Each Device shows if it is reachable; Sync now syncs with that one at once.';

  @override
  String get spotRunningPause =>
      'Pause holds a job where it is; Resume goes on from there.';

  @override
  String groomingEmptyPlaces(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count empty Areas and Topics',
      one: '1 empty Area or Topic',
    );
    return '$_temp0';
  }

  @override
  String get groomingEmptyPlacesProposal =>
      'Do it deletes the ticked ones. A Note in the trash stays there.';

  @override
  String get spotGroomingEmptyPlaces =>
      'Areas and Topics that hold no Note show here; Do it deletes the ticked ones.';

  @override
  String groomingEmptyDeleteQuestion(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $count empty Areas and Topics?',
      one: 'Delete 1 empty Area or Topic?',
    );
    return '$_temp0';
  }

  @override
  String get groomingEmptyDeleteBody => 'This cannot be undone.';

  @override
  String get axtTypePerson => 'Person';

  @override
  String get axtRemember => 'Always take from this sender';

  @override
  String get axtAccept => 'Accept';

  @override
  String get axtDecline => 'Decline';

  @override
  String axtTakenFrom(int count, String app) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count records taken from $app',
      one: '1 record taken from $app',
    );
    return '$_temp0';
  }

  @override
  String axtTakenFromNoName(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count records taken from an app without a name',
      one: '1 record taken from an app without a name',
    );
    return '$_temp0';
  }

  @override
  String get nearbyHeading => 'Apps nearby';

  @override
  String get nearbyTake => 'Take from an app nearby';

  @override
  String get nearbyTakeDetail =>
      'Another app on the same Wi-Fi scans a code and sends its records here.';

  @override
  String get nearbyTakeHint =>
      'Scan this code in the other app; its records come into Unsorted.';

  @override
  String nearbyTakenCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count records taken',
      one: '1 record taken',
      zero: 'No records taken yet',
    );
    return '$_temp0';
  }

  @override
  String nearbyAskTitle(String app) {
    return 'Take records from $app?';
  }

  @override
  String get nearbyAskTitleNoName => 'Take records from an app without a name?';

  @override
  String nearbyAskText(String fingerprint) {
    return 'Its key is $fingerprint. Accepted, its records come in without asking from now on.';
  }

  @override
  String get nearbyOwnDevice => 'That was your own Device: nothing was taken.';

  @override
  String get nearbyNotListening => 'Apps nearby cannot send here now.';

  @override
  String get nearbyNotListeningTitle => 'Not listening';

  @override
  String get nearbyNotListeningCause =>
      'This phone could not listen on its local network.';

  @override
  String get nearbyNotListeningFix =>
      'Connect to a Wi-Fi network and open the page again.';

  @override
  String get nearbySend => 'Send to an app nearby…';

  @override
  String get nearbySendTitle => 'Send to an app nearby';

  @override
  String get nearbySendHint =>
      'Open “Take from an app nearby” in the other app and scan its code.';

  @override
  String get nearbyScan => 'Scan its code';

  @override
  String nearbySending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sending… $count records sent',
      one: 'Sending… 1 record sent',
      zero: 'Sending…',
    );
    return '$_temp0';
  }

  @override
  String nearbySent(int count, int answered) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count records sent, $answered answered',
      one: '1 record sent, $answered answered',
    );
    return '$_temp0';
  }

  @override
  String get nearbyNotSent => 'The Notes were not sent.';

  @override
  String get nearbyNotSentTitle => 'Notes not sent';

  @override
  String get nearbyNoCode => 'The picture holds no code of an app nearby.';

  @override
  String get nearbyNoCodeFix =>
      'Scan the code the other app shows under “Take from an app nearby”.';

  @override
  String get nearbyOwnCode =>
      'That code is one of your own Devices; the Notes are there already.';

  @override
  String get nearbyOwnCodeFix => 'Scan the code of the other app instead.';

  @override
  String get nearbyDeclined => 'The other app took none of them.';

  @override
  String get nearbyDeclinedFix =>
      'Check what the other app takes, or send an AXT file instead.';

  @override
  String get nearbyNotConnected => 'The other app could not be reached.';

  @override
  String get nearbyNotConnectedFix =>
      'Both on the same Wi-Fi? Keep its page open and scan again.';

  @override
  String get nearbyBrokeOff => 'Sending broke off.';

  @override
  String get spotImportsNearby =>
      'Another app on the same Wi-Fi sends its records here by a code.';

  @override
  String get spotImportsMail =>
      'Forward Mails to a mailbox of your own, and they come in as Notes.';

  @override
  String get spotAxtRemember =>
      'Ticked, this app\'s later files come in without asking.';

  @override
  String get dashboardTitle => 'Dashboard';

  @override
  String get dashboardNavigation => 'Go to';

  @override
  String get dashboardPeople => 'People';

  @override
  String get dashboardFinances => 'Finances';

  @override
  String get dashboardImports => 'Imports';

  @override
  String dashboardDueToday(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count due today',
      one: '1 due today',
    );
    return '$_temp0';
  }

  @override
  String dashboardUnsorted(int count) {
    return '$count Unsorted';
  }

  @override
  String dashboardPersons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count People',
      one: '1 Person',
    );
    return '$_temp0';
  }

  @override
  String dashboardAccounts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Accounts',
      one: '1 Account',
    );
    return '$_temp0';
  }

  @override
  String get spotDashboardButtons =>
      'Every place of the app starts here; the numbers say what waits.';

  @override
  String get dashboardQuick => 'Quick';

  @override
  String get spotDashboardQuick =>
      'Each button captures a Note at once; Reminder sets one up.';

  @override
  String get spotDashboardFavourites =>
      'Add to Favourites, in the ⋮ of an Area, Topic or card, lists it here.';

  @override
  String get spotDashboardPlaceWidget =>
      'A home screen widget opens an Area, Topic or Note with one tap.';

  @override
  String get spotAskSideBySide =>
      'Side by side shows the old and the new text next to each other.';

  @override
  String get spotEditorTurn =>
      'Turn a wide table, code or PDF sideways here, however you hold the phone.';

  @override
  String get spotAskWidget =>
      'Put the Ask widget on your home screen to ask with one tap.';

  @override
  String get dashboardLogins => 'Logins';

  @override
  String get dashboardTallies => 'Tallies';

  @override
  String get dashboardShoppingLists => 'Shopping Lists';

  @override
  String get dashboardChecklists => 'Checklists';

  @override
  String dashboardLoginCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Logins',
      one: '1 Login',
    );
    return '$_temp0';
  }

  @override
  String dashboardTallyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Tallies',
      one: '1 Tally',
    );
    return '$_temp0';
  }

  @override
  String dashboardShoppingListCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Shopping Lists',
      one: '1 Shopping List',
    );
    return '$_temp0';
  }

  @override
  String dashboardChecklistCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Checklists',
      one: '1 Checklist',
    );
    return '$_temp0';
  }

  @override
  String get dashboardKindUnlock => 'Show those in locked Areas too';

  @override
  String get spotDashboardKinds =>
      'Logins, Tallies and lists each open the search, showing only that Kind.';

  @override
  String get peopleSearchHint => 'Search People';

  @override
  String get peopleAll => 'All';

  @override
  String get peopleNew => 'New Person';

  @override
  String get peopleNoneYet =>
      'No People yet. Import them or make a New Person.';

  @override
  String get peopleNothingFound => 'No Person matches.';

  @override
  String get peopleJoin => 'Join two Persons';

  @override
  String get peopleJoinSelect =>
      'Tick the two Persons to join, then tap Join two Persons.';

  @override
  String get deskPeopleJoinSelect =>
      'Select the two Persons to join with Ctrl+click, then click Join two Persons.';

  @override
  String peopleJoinKeeps(String keep, String other) {
    return '$keep stays and takes what you pick; $other goes to the trash. The phone numbers, email and postal addresses of both stay, each once.';
  }

  @override
  String get peopleJoinLeft => 'Left';

  @override
  String get peopleJoinRight => 'Right';

  @override
  String get peopleJoinBoth => 'Both';

  @override
  String get peopleJoinDo => 'Join';

  @override
  String get peopleJoined => 'Persons joined';

  @override
  String get peopleJoinRefusedSame =>
      'These two cannot be joined: it is the same Person twice.';

  @override
  String get peopleJoinRefusedMayNotChange =>
      'These two cannot be joined: you may not change one of them here.';

  @override
  String get peopleJoinRefusedSharedArea =>
      'These two cannot be joined: they are in different Areas, one of them a Shared Area. File them in the same Area first.';

  @override
  String get peopleJoinRefusedHiddenFromAi =>
      'These two cannot be joined: one is Hidden from AI and the other is shared. Show it to the AI first.';

  @override
  String get spotPeopleActions =>
      'Make a Person or import them here; Select acts on several cards at once.';

  @override
  String get spotGroomingSamePerson =>
      'Persons that are one show here; Do it joins them.';

  @override
  String get spotPeopleJoin =>
      'Select two Persons that are one; Join two Persons makes one of them.';

  @override
  String get financesSearchHint => 'Search Accounts';

  @override
  String get financesNewAccount => 'New Account';

  @override
  String get financesImportInto => 'Import into which Account?';

  @override
  String get financesThisMonth => 'This month';

  @override
  String get financesIn => 'In';

  @override
  String get financesOut => 'Out';

  @override
  String get financesLeft => 'Left';

  @override
  String get financesMostSpent => 'Most spent on';

  @override
  String get financesNoCurrency => 'No currency';

  @override
  String get financesNoneYet => 'No Accounts yet. Make a New Account.';

  @override
  String get financesNothingFound => 'No Account matches.';

  @override
  String get spotFinancesActions =>
      'Import a statement, sort by categories or make a New Account here.';

  @override
  String get editRelation => 'Change Relation';

  @override
  String get relationOpenNote => 'Open the other Note';

  @override
  String get routinePause => 'Pause…';

  @override
  String get routinePauseTitle => 'Pause this Routine';

  @override
  String get routinePauseBackOnAsk => 'Come back by itself on a day?';

  @override
  String get routinePauseBackOnHint =>
      'Pick the first day it runs again, or none to pause it until you unpause it.';

  @override
  String get routinePaused => 'Paused';

  @override
  String routineBackOn(String day) {
    return 'Back on $day';
  }

  @override
  String get routineUnpause => 'Unpause';

  @override
  String get relationHolds => 'Holds';

  @override
  String get relationHeldBy => 'Held by';

  @override
  String get bankAccounts => 'Bank accounts';

  @override
  String get bankAccountAdd => 'Add bank account…';

  @override
  String get bankAccountNew => 'New bank account';

  @override
  String get bankAccountBank => 'Bank';

  @override
  String get bankAccountIban => 'IBAN';

  @override
  String get bankAccountBic => 'BIC';

  @override
  String get bankAccountHolder => 'Account holder';

  @override
  String get bankAccountIbanInvalid =>
      'Check this IBAN: its check digits do not match.';

  @override
  String get bankAccountNothing => 'Type an IBAN, a BIC, a holder or a bank.';

  @override
  String bankAccountHeldBy(String names) {
    return 'Held by $names';
  }

  @override
  String get bankAccountCopyIban => 'Copy IBAN';

  @override
  String get bankAccountIbanCopied => 'IBAN copied';

  @override
  String get accountMine => 'Mine';

  @override
  String get accountMineDetail => 'Count it in Finances and its totals';

  @override
  String get accountDetails => 'Account details';

  @override
  String get accountCard => 'Card';

  @override
  String get cardAdd => 'Add card…';

  @override
  String get cardNew => 'New card';

  @override
  String get cardTitle => 'Name';

  @override
  String get cardNumber => 'Card number';

  @override
  String get cardExpiry => 'Valid until (MM/YY)';

  @override
  String get cardNameOnCard => 'Name on card';

  @override
  String get cardCode => 'Security code';

  @override
  String get cardNumberInvalid =>
      'Check this number: its check digit does not match.';

  @override
  String get cardNumberBad => 'A card number has 12 to 19 digits.';

  @override
  String get cardExpiryBad => 'Type the month and year, such as 08/27.';

  @override
  String get cardExpired => 'Expired';

  @override
  String get cardNothing => 'Type a card number or a name.';

  @override
  String get cardShowNumber => 'Show card number';

  @override
  String get cardHideNumber => 'Hide card number';

  @override
  String get cardShowCode => 'Show security code';

  @override
  String get cardHideCode => 'Hide security code';

  @override
  String get cardCopyNumber => 'Copy card number';

  @override
  String get cardCopyExpiry => 'Copy expiry';

  @override
  String get cardCopyName => 'Copy name on card';

  @override
  String get cardCopyCode => 'Copy security code';

  @override
  String get spotSettingsFirstDay =>
      'Pick the day your weeks start on, for the Agenda, Routines and the Month calendar.';

  @override
  String get spotSettingsPictograms =>
      'Switch on Pictograms: every button shows a large symbol with its text small underneath.';

  @override
  String get spotRoutinePause =>
      'On vacation? Pause… stops this Routine until a day you pick or until Unpause.';

  @override
  String get spotPersonBankAccounts =>
      'Keep this Person\'s bank accounts here, with IBAN, BIC and holder.';

  @override
  String get spotFinancesAddCard =>
      'Add card… keeps a payment card in an Account, its number and code hidden.';

  @override
  String attachmentMenu(String name) {
    return 'More for $name';
  }

  @override
  String get attachmentOpen => 'Open';

  @override
  String get attachmentSaveAs => 'Save as…';

  @override
  String get attachmentSaveTitle => 'Save Attachment';

  @override
  String get attachmentNotShared => 'An Attachment was not shared.';

  @override
  String get attachmentNotSharedTitle => 'Attachment not shared';

  @override
  String get attachmentNotWrittenCause =>
      'The file could not be written for the other app.';

  @override
  String get attachmentNoAppCause => 'No app here can take the file.';

  @override
  String get attachmentNotSaved => 'An Attachment was not saved.';

  @override
  String get attachmentNotSavedTitle => 'Attachment not saved';

  @override
  String get attachmentNotSavedCause => 'The file could not be written there.';

  @override
  String get attachmentNotSavedFix =>
      'Pick another folder and save it again; the Attachment itself is untouched.';

  @override
  String get spotAttachmentMenu =>
      'The ⋮ of an attached file hands out a copy or moves it to another Note.';

  @override
  String get attachmentReadNow => 'Read text now';

  @override
  String get attachmentMoveTo => 'Move to another Note…';

  @override
  String get attachmentMakeNote => 'Make a Note of it';

  @override
  String attachmentMoved(String title) {
    return 'Moved to “$title”';
  }

  @override
  String get attachmentImport => 'Import…';

  @override
  String get attachmentNoText => 'No text was found in the Attachment.';

  @override
  String get attachmentReadingNow => 'Reading the text…';

  @override
  String get attachmentNotMoved => 'An Attachment was not moved.';

  @override
  String get attachmentNotMovedTitle => 'Attachment not moved';

  @override
  String get attachmentNotMovedCause =>
      'The Attachment or one of the Notes was changed meanwhile.';

  @override
  String get attachmentImportPeopleTitle => 'Import these contacts?';

  @override
  String attachmentImportPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'The file holds $count contacts. Each becomes a Person.',
      one: 'The file holds 1 contact. It becomes a Person.',
    );
    return '$_temp0';
  }

  @override
  String get attachmentImportNoPeople => 'The file holds no contact.';

  @override
  String get attachmentImportEventsTitle => 'Import these events?';

  @override
  String get attachmentImportEventsBecome => 'Each becomes a Reminder.';

  @override
  String get attachmentImportEventsSkipped => 'Not imported';

  @override
  String get attachmentImportNoEvents =>
      'The file holds no event that can be imported.';

  @override
  String attachmentImportedEvents(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Reminders made.',
      one: '1 Reminder made.',
    );
    return '$_temp0';
  }

  @override
  String get calendarSkipCancelled => 'Cancelled';

  @override
  String get calendarSkipNoStart => 'Has no date';

  @override
  String get calendarSkipNoTitle => 'Has no title';

  @override
  String get calendarSkipRepetition =>
      'Repeats in a way Old Brain Fix cannot repeat';

  @override
  String get calendarSkipPast => 'Is already over';

  @override
  String get calendarSkipAlready => 'Is already here';

  @override
  String calendarEventZone(String zone) {
    return 'Time as written for $zone, not converted';
  }

  @override
  String get calendarNotRead =>
      'The file is not a calendar file Old Brain Fix can read.';
}
