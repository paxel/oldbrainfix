// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get appTitle => 'Old Brain Fix';

  @override
  String get noNotesYet => 'Noch nichts erfasst.';

  @override
  String get captureTooltip => 'Notiz erfassen';

  @override
  String get captureHint => 'Was geht dir durch den Kopf?';

  @override
  String get capturePhotoHint => 'Ein paar Worte dazu (freiwillig)';

  @override
  String get photo => 'Foto';

  @override
  String get voice => 'Sprache';

  @override
  String get gallery => 'Galerie';

  @override
  String get paste => 'Einfügen';

  @override
  String get pasteEmpty =>
      'Nichts zum Einfügen: Die Zwischenablage enthält weder Text noch Bild.';

  @override
  String get text => 'Text';

  @override
  String get captureFanEditor => 'Editor';

  @override
  String get captureFanClose => 'Schließen';

  @override
  String get captureLongPressHint => 'sofort eine Notiz schreiben';

  @override
  String get captureLongPressAction => 'Sofort eine Notiz schreiben';

  @override
  String get photoMissing => 'Foto nicht auf diesem Gerät';

  @override
  String morePhotos(int count) {
    return '+$count';
  }

  @override
  String get save => 'Speichern';

  @override
  String get dismissAnnouncement => 'Ausblenden';

  @override
  String get areasTitle => 'Bereiche';

  @override
  String get noAreasYet =>
      'Noch keine Bereiche. Tippe auf +, um einen anzulegen.';

  @override
  String get noTopicsYet =>
      'Noch keine Themen. Notizen können direkt im Bereich liegen, oder tippe auf +, um ein Thema anzulegen.';

  @override
  String get newArea => 'Neuer Bereich';

  @override
  String get rearrangeAreas => 'Neu anordnen';

  @override
  String get rearrangeDone => 'Fertig';

  @override
  String get newTopic => 'Neues Thema';

  @override
  String get nameHint => 'Name';

  @override
  String get cancel => 'Abbrechen';

  @override
  String get create => 'Anlegen';

  @override
  String get rename => 'Umbenennen';

  @override
  String get areaNameTaken => 'Ein anderer Bereich heißt schon so.';

  @override
  String get topicNameTaken =>
      'Ein anderes Thema dieses Bereichs heißt schon so.';

  @override
  String get delete => 'Löschen';

  @override
  String get areaLook => 'Farbe und Symbol';

  @override
  String get topicLook => 'Symbol';

  @override
  String get colourHeading => 'Farbe';

  @override
  String get iconHeading => 'Symbol';

  @override
  String get noColour => 'Keine Farbe';

  @override
  String get noIcon => 'Kein Symbol';

  @override
  String areaColourName(String colour) {
    String _temp0 = intl.Intl.selectLogic(colour, {
      'c620E1C': 'Dunkles Weinrot',
      'cC62828': 'Rot',
      'cFF8A65': 'Lachs',
      'cFF9999': 'Hellrosa',
      'c993300': 'Rostrot',
      'cEF6C00': 'Orange',
      'cF9A825': 'Bernstein',
      'cD1B275': 'Sand',
      'c544B1C': 'Dunkles Oliv',
      'c9E9D24': 'Oliv',
      'cD9D4BF': 'Creme',
      'c669900': 'Grasgrün',
      'cAED581': 'Hellgrün',
      'c1B5E20': 'Dunkelgrün',
      'c2E7D32': 'Grün',
      'c33E600': 'Leuchtendes Grün',
      'c2A4633': 'Tannengrün',
      'c8CBAAB': 'Salbeigrün',
      'c00838F': 'Petrol',
      'c00EBC4': 'Türkis',
      'c1565C0': 'Blau',
      'c4FC3F7': 'Hellblau',
      'c283593': 'Dunkelblau',
      'c8C75FF': 'Blauviolett',
      'cB2A6F2': 'Lavendel',
      'c6A1B9A': 'Lila',
      'cC8BFD9': 'Blasses Flieder',
      'c462A46': 'Aubergine',
      'cFF1AD9': 'Leuchtendes Pink',
      'cBA68C8': 'Orchidee',
      'cAD1457': 'Himbeere',
      'cF06292': 'Rosa',
      'cF2A6CC': 'Blassrosa',
      'c202020': 'Schwarz',
      'c8D6E63': 'Braun',
      'c546E7A': 'Blaugrau',
      'other': 'Farbe',
    });
    return '$_temp0';
  }

  @override
  String get ownEmoji => 'Eigenes Emoji';

  @override
  String get ownEmojiHint => 'Ein Emoji eintippen oder einfügen';

  @override
  String get ownEmojiRefused => 'Nur ein einzelnes Emoji kann das Symbol sein.';

  @override
  String iconName(String icon) {
    String _temp0 = intl.Intl.selectLogic(icon, {
      'home': 'Haus',
      'kitchen': 'Kühlschrank',
      'cleaning': 'Besen',
      'laundry': 'Waschmaschine',
      'bed': 'Bett',
      'repairs': 'Schraubenschlüssel',
      'garden': 'Garten',
      'sofa': 'Sofa',
      'chair': 'Stuhl',
      'bath': 'Badewanne',
      'shower': 'Dusche',
      'toilet': 'Toilette',
      'door': 'Tür',
      'window': 'Fenster',
      'stairs': 'Treppe',
      'heating': 'Thermometer',
      'water': 'Wasser',
      'plug': 'Stecker',
      'recycling': 'Recycling',
      'tools': 'Werkzeug',
      'painting': 'Farbrolle',
      'ironing': 'Bügeleisen',
      'tv': 'Fernseher',
      'flats': 'Wohnhaus',
      'lock': 'Schloss',
      'boxes': 'Kiste',
      'food': 'Besteck',
      'coffee': 'Tasse',
      'cake': 'Kuchen',
      'pizza': 'Pizza',
      'burger': 'Burger',
      'icecream': 'Eis',
      'bread': 'Croissant',
      'egg': 'Ei',
      'wine': 'Weinglas',
      'beer': 'Bier',
      'soup': 'Suppe',
      'grill': 'Grill',
      'cookie': 'Keks',
      'health': 'Herz',
      'doctor': 'Medizinisches Kreuz',
      'medication': 'Medikamente',
      'relax': 'Lotusblüte',
      'sport': 'Hantel',
      'running': 'Laufen',
      'cycling': 'Radfahren',
      'heartbeat': 'Herzschlag',
      'vaccine': 'Impfung',
      'wheelchair': 'Rollstuhl',
      'walking': 'Gehen',
      'sleep': 'Mond',
      'eye': 'Auge',
      'ear': 'Ohr',
      'plaster': 'Pflaster',
      'hands': 'Hände waschen',
      'meditation': 'Meditation',
      'money': 'Sparschwein',
      'shopping': 'Einkaufswagen',
      'bank': 'Bank',
      'receipt': 'Kassenbon',
      'gift': 'Geschenk',
      'card': 'Bankkarte',
      'cash': 'Geldscheine',
      'wallet': 'Geldbörse',
      'bag': 'Einkaufstasche',
      'shop': 'Laden',
      'growth': 'Steigende Linie',
      'percent': 'Prozent',
      'insurance': 'Schutzschild',
      'contract': 'Handschlag',
      'diamond': 'Diamant',
      'clothes': 'Kleiderbügel',
      'ticket': 'Ticket',
      'family': 'Familie',
      'kids': 'Kind',
      'meetings': 'Gruppe',
      'party': 'Feier',
      'phone': 'Handy',
      'mail': 'Briefumschlag',
      'person': 'Person',
      'friends': 'Zwei Personen',
      'oldpeople': 'Alter Mensch',
      'pram': 'Kinderwagen',
      'chat': 'Sprechblase',
      'call': 'Telefonhörer',
      'smile': 'Lächelndes Gesicht',
      'help': 'Hand mit Herz',
      'church': 'Kirche',
      'mosque': 'Moschee',
      'synagogue': 'Synagoge',
      'temple': 'Tempel',
      'globe': 'Weltkugel',
      'pets': 'Pfote',
      'plants': 'Blume',
      'sun': 'Sonne',
      'beetle': 'Käfer',
      'bird': 'Vogel',
      'rabbit': 'Hase',
      'fish': 'Fisch',
      'tree': 'Baum',
      'grass': 'Gras',
      'leaf': 'Blatt',
      'farm': 'Traktor',
      'mountain': 'Berge',
      'sea': 'Wellen',
      'snow': 'Schneeflocke',
      'cloud': 'Wolke',
      'storm': 'Gewitter',
      'volcano': 'Vulkan',
      'car': 'Auto',
      'travel': 'Flugzeug',
      'bus': 'Bus',
      'train': 'Zug',
      'boat': 'Schiff',
      'beach': 'Sonnenschirm',
      'map': 'Landkarte',
      'hotel': 'Hotelbett',
      'motorbike': 'Motorrad',
      'scooter': 'Roller',
      'lorry': 'Lastwagen',
      'campervan': 'Kleinbus',
      'rocket': 'Rakete',
      'luggage': 'Koffer',
      'rucksack': 'Rucksack',
      'compass': 'Kompass',
      'pin': 'Ortsmarke',
      'signpost': 'Wegweiser',
      'fuel': 'Zapfsäule',
      'parking': 'Parkplatz',
      'anchor': 'Anker',
      'castle': 'Burg',
      'idcard': 'Ausweis',
      'lights': 'Ampel',
      'work': 'Aktentasche',
      'school': 'Doktorhut',
      'computer': 'Laptop',
      'book': 'Buch',
      'science': 'Laborkolben',
      'idea': 'Glühbirne',
      'code': 'Code',
      'document': 'Dokument',
      'event': 'Kalenderblatt',
      'folder': 'Ordner',
      'clip': 'Büroklammer',
      'pencil': 'Stift',
      'calculator': 'Taschenrechner',
      'printer': 'Drucker',
      'clock': 'Uhr',
      'chart': 'Balkendiagramm',
      'factory': 'Fabrik',
      'law': 'Richterhammer',
      'microscope': 'Mikroskop',
      'megaphone': 'Megafon',
      'languages': 'Sprachen',
      'maths': 'Summenzeichen',
      'robot': 'Roboter',
      'music': 'Musiknote',
      'photo': 'Kamera',
      'movie': 'Filmklappe',
      'games': 'Spielcontroller',
      'art': 'Farbpalette',
      'crafts': 'Pinsel',
      'hiking': 'Wandern',
      'football': 'Fußball',
      'piano': 'Klavier',
      'headphones': 'Kopfhörer',
      'microphone': 'Mikrofon',
      'radio': 'Radio',
      'theatre': 'Theatermasken',
      'museum': 'Museum',
      'puzzle': 'Puzzleteil',
      'dice': 'Würfel',
      'scissors': 'Schere',
      'basketball': 'Basketball',
      'tennis': 'Tennis',
      'volleyball': 'Volleyball',
      'golf': 'Golf',
      'swimming': 'Schwimmen',
      'sailing': 'Segelboot',
      'surfing': 'Surfen',
      'skiing': 'Skifahren',
      'martialarts': 'Kampfsport',
      'fishing': 'Angelhaken',
      'nightout': 'Getränk und Musik',
      'trophy': 'Pokal',
      'racing': 'Zielflagge',
      'star': 'Stern',
      'flag': 'Flagge',
      'bolt': 'Blitz',
      'key': 'Schlüssel',
      'brain': 'Kopf mit Zahnrad',
      'bell': 'Glocke',
      'warning': 'Warnung',
      'question': 'Fragezeichen',
      'magic': 'Funkeln',
      'hourglass': 'Sanduhr',
      'bookmark': 'Lesezeichen',
      'fire': 'Feuer',
      'heartbroken': 'Gebrochenes Herz',
      'award': 'Auszeichnung',
      'pushpin': 'Reißzwecke',
      'other': 'Symbol',
    });
    return '$_temp0';
  }

  @override
  String get iconThemeHome => 'Zuhause';

  @override
  String get iconThemeFood => 'Essen und Trinken';

  @override
  String get iconThemeHealth => 'Gesundheit und Fitness';

  @override
  String get iconThemeMoney => 'Geld und Einkaufen';

  @override
  String get iconThemePeople => 'Menschen';

  @override
  String get iconThemeAnimals => 'Tiere und Natur';

  @override
  String get iconThemeTravel => 'Reisen und Verkehr';

  @override
  String get iconThemeWork => 'Arbeit und Schule';

  @override
  String get iconThemeHobby => 'Hobbys';

  @override
  String get iconThemeSigns => 'Zeichen';

  @override
  String deleteAreaQuestion(String name) {
    return 'Den Bereich „$name“ löschen?';
  }

  @override
  String deleteTopicQuestion(String name) {
    return 'Das Thema „$name“ löschen?';
  }

  @override
  String get topicsGoToo => 'Seine Themen werden mitgelöscht.';

  @override
  String notesInside(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notizen darin.',
      one: '1 Notiz darin.',
    );
    return '$_temp0';
  }

  @override
  String get whereNotesGo => 'Wohin sollen sie verschoben werden?';

  @override
  String get areaDeletingStarted => 'Wird gelöscht …';

  @override
  String areaDeleting(int moved, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Wird gelöscht: $moved von $count Notizen verschoben',
      one: 'Wird gelöscht: $moved von 1 Notiz verschoben',
    );
    return '$_temp0';
  }

  @override
  String get areaDeleteFailed => 'Der Bereich konnte nicht gelöscht werden.';

  @override
  String get areaDeleteFailedTitle => 'Bereich nicht gelöscht';

  @override
  String get areaDeleteFailedCause =>
      'Nicht alle seine Notizen ließen sich verschieben.';

  @override
  String get areaDeleteFailedFix =>
      'Die schon verschobenen Notizen bleiben, wo sie hingekommen sind. Lösche den Bereich noch einmal, um die übrigen zu verschieben.';

  @override
  String get moveToUnsorted => 'Nach Unsortiert verschieben';

  @override
  String moveToArea(String area) {
    return 'Nach „$area“ verschieben';
  }

  @override
  String get unsorted => 'Unsortiert';

  @override
  String get fileInto => 'Ablegen in …';

  @override
  String get fileIntoFilterHint => 'Bereiche und Themen filtern';

  @override
  String get fileIntoRecent => 'Zuletzt abgelegt in';

  @override
  String get fileIntoNewArea => 'Neuer Bereich …';

  @override
  String get fileIntoNewTopic => 'Neues Thema …';

  @override
  String get fileIntoUnfold => 'Themen darin zeigen';

  @override
  String get fileIntoFold => 'Themen darin ausblenden';

  @override
  String get mergeIntoUnfold => 'Notizen darin zeigen';

  @override
  String get mergeIntoFold => 'Notizen darin ausblenden';

  @override
  String get fileIntoNoMatch => 'Kein Bereich und kein Thema passt.';

  @override
  String get firstStartTitle => 'Willkommen bei Old Brain Fix';

  @override
  String get firstStartIntro => 'Wie beginnt Old Brain Fix auf diesem Gerät?';

  @override
  String get firstStartNew => 'Neu bei Old Brain Fix';

  @override
  String get firstStartNewDetail => 'Mit einer Auswahl an Bereichen beginnen.';

  @override
  String get firstStartDevice => 'Ein Gerät von mir hinzufügen';

  @override
  String get firstStartDeviceDetail =>
      'Old Brain Fix läuft schon auf einem anderen Gerät von dir. Kopple es, und alles kommt herüber.';

  @override
  String get hostContinue => 'Weiter';

  @override
  String get starterSetTitle => 'Wähle deine Bereiche';

  @override
  String get starterSetIntro =>
      'Hier ist ein Anfang. Nimm die Haken weg bei allem, was du nicht brauchst – du kannst später alles ändern.';

  @override
  String get starterSetDone => 'Los geht\'s';

  @override
  String get starterHousehold => 'Haushalt';

  @override
  String get starterKitchen => 'Küche';

  @override
  String get starterGarden => 'Garten';

  @override
  String get starterCleaning => 'Putzen';

  @override
  String get starterWork => 'Arbeit';

  @override
  String get starterMeetings => 'Besprechungen';

  @override
  String get starterToSortOut => 'Zu klären';

  @override
  String get starterCar => 'Auto';

  @override
  String get starterService => 'Wartung';

  @override
  String get starterRepairs => 'Reparaturen';

  @override
  String get starterHealth => 'Gesundheit';

  @override
  String get starterDoctor => 'Arzt';

  @override
  String get starterMedication => 'Medikamente';

  @override
  String get searchAllHint => 'Alle Notizen durchsuchen';

  @override
  String get searchAreaHint => 'Diesen Bereich durchsuchen';

  @override
  String get searchTopicHint => 'Dieses Thema durchsuchen';

  @override
  String get clearSearch => 'Suche leeren';

  @override
  String searchFilterKeep(String filter) {
    return 'Behalten: $filter';
  }

  @override
  String searchFilterLeaveOut(String filter) {
    return 'Weglassen: $filter';
  }

  @override
  String get searchFilterKind => 'Art';

  @override
  String get searchFilterArea => 'Bereich';

  @override
  String get searchFilterTopic => 'Thema';

  @override
  String get searchFilterTag => '#Wort';

  @override
  String get searchFilterSuggestions => 'Suchfilter';

  @override
  String get nothingFound => 'Keine Notiz passt.';

  @override
  String findingsMore(int count) {
    return '+$count weitere';
  }

  @override
  String get sideBySide => 'Nebeneinander';

  @override
  String get sideBySideOff => 'Untereinander';

  @override
  String get sideBySideNow => 'Jetzt';

  @override
  String get pageTurnSideways => 'Quer drehen';

  @override
  String get pageTurnUpright => 'Aufrecht drehen';

  @override
  String get findInNote => 'In der Notiz suchen';

  @override
  String findCount(int at, int count) {
    return '$at von $count';
  }

  @override
  String get findNone => 'Nicht in dieser Notiz';

  @override
  String get findPrevious => 'Vorherige Stelle';

  @override
  String get findNext => 'Nächste Stelle';

  @override
  String get findClose => 'Suchleiste schließen';

  @override
  String get noNotesHere =>
      'Hier gibt es noch keine Notizen. Tippe auf +, um eine hinzuzufügen.';

  @override
  String get noteTitle => 'Notiz';

  @override
  String get importance => 'Wichtigkeit';

  @override
  String get importanceUnimportant => 'Unwichtig';

  @override
  String get importanceNormal => 'Normal';

  @override
  String get importanceImportant => 'Wichtig';

  @override
  String get capturedHeading => 'Erfasst';

  @override
  String get amend => 'Zur Notiz hinzufügen';

  @override
  String get amendHint => 'Was gibt es Neues?';

  @override
  String get addAPart => 'Teil hinzufügen';

  @override
  String get add => 'Hinzufügen';

  @override
  String get editorGroupThisNote => 'Diese Notiz';

  @override
  String get editorGroupTidy => 'Aufräumen';

  @override
  String get moveToTrash => 'In den Papierkorb';

  @override
  String get trashTitle => 'Papierkorb';

  @override
  String get trashEmpty => 'Der Papierkorb ist leer.';

  @override
  String get trashEmptyNow => 'Papierkorb jetzt leeren';

  @override
  String trashEmptyNotes(int notes) {
    String _temp0 = intl.Intl.pluralLogic(
      notes,
      locale: localeName,
      other:
          '$notes Notizen endgültig löschen? Sie lassen sich nicht zurückholen.',
      one: '1 Notiz endgültig löschen? Sie lässt sich nicht zurückholen.',
    );
    return '$_temp0';
  }

  @override
  String trashEmptyRoutines(int routines) {
    String _temp0 = intl.Intl.pluralLogic(
      routines,
      locale: localeName,
      other:
          '$routines Routinen endgültig löschen? Sie lassen sich nicht zurückholen.',
      one: '1 Routine endgültig löschen? Sie lässt sich nicht zurückholen.',
    );
    return '$_temp0';
  }

  @override
  String trashEmptyBoth(int notes, int routines) {
    String _temp0 = intl.Intl.pluralLogic(
      notes,
      locale: localeName,
      other: '$notes Notizen',
      one: '1 Notiz',
    );
    String _temp1 = intl.Intl.pluralLogic(
      routines,
      locale: localeName,
      other: '$routines Routinen',
      one: '1 Routine',
    );
    return '$_temp0 und $_temp1 endgültig löschen? Sie lassen sich nicht zurückholen.';
  }

  @override
  String get deleteForGood => 'Endgültig löschen';

  @override
  String get trashEmptyFailed => 'Der Papierkorb konnte nicht geleert werden.';

  @override
  String get trashEmptyFailedTitle => 'Papierkorb nicht geleert';

  @override
  String get trashEmptyFailedCause =>
      'Die Notizen im Papierkorb ließen sich nicht endgültig löschen.';

  @override
  String get trashEmptyFailedFix =>
      'Was nicht gelöscht wurde, bleibt im Papierkorb. Versuche es noch einmal.';

  @override
  String get restore => 'Wiederherstellen';

  @override
  String goneIn(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Wird in $count Tagen endgültig gelöscht',
      one: 'Wird in 1 Tag endgültig gelöscht',
      zero: 'Wird innerhalb eines Tages endgültig gelöscht',
    );
    return '$_temp0';
  }

  @override
  String get trashThem => 'In den Papierkorb';

  @override
  String get orderByImportance => 'Nach Wichtigkeit ordnen';

  @override
  String get orderByTime => 'Nach Zeit ordnen';

  @override
  String get hideUnimportant => 'Unwichtige Notizen ausblenden';

  @override
  String get showUnimportant => 'Unwichtige Notizen einblenden';

  @override
  String get addHere => 'Hier hinzufügen';

  @override
  String get addFanNote => 'Notiz';

  @override
  String get newChecklist => 'Neue Checkliste';

  @override
  String get newShoppingList => 'Neue Einkaufsliste';

  @override
  String get newTally => 'Neue Strichliste';

  @override
  String get newFrog => 'Neuer Frosch';

  @override
  String get kindName => 'Name';

  @override
  String get kindNameMissing => 'Gib einen Namen ein.';

  @override
  String get topicChoice => 'Thema';

  @override
  String get mergeInto => 'Zusammenführen mit …';

  @override
  String get noOtherNotes => 'Es gibt keine andere Notiz zum Zusammenführen.';

  @override
  String get addToNote => 'Zu einer Notiz hinzufügen …';

  @override
  String get addToNoteRecent => 'Zuletzt hinzugefügt zu';

  @override
  String get noNoteToAddTo => 'Es gibt keine Notiz zum Hinzufügen.';

  @override
  String get locationExplainTitle => 'Merken, wo du warst?';

  @override
  String get locationExplainBody =>
      'Old Brain Fix kann notieren, wo du bist, wenn du eine Notiz erfasst – damit „mehr soße kaufn“ auch Tage später noch Sinn ergibt. Gib deinen Orten eigene Namen wie Zuhause oder Arbeit, dann steht bei einer Notiz „Zuhause“ statt Koordinaten. Der Ort geht nur dorthin, wohin seine Notiz geht: auf deine eigenen Geräte und zu den Menschen eines geteilten Bereichs, in dem du die Notiz ablegst. Sonst zu niemandem.';

  @override
  String get notNow => 'Jetzt nicht';

  @override
  String get allowLocation => 'Erlauben';

  @override
  String get locationNotAllowed =>
      'Old Brain Fix darf deinen Standort nicht verwenden und weiß daher nicht, wo du bist.';

  @override
  String get locationUnknown =>
      'Das Telefon konnte nicht herausfinden, wo du bist.';

  @override
  String get namedPlacesTitle => 'Benannte Orte';

  @override
  String get noNamedPlacesYet =>
      'Noch keine benannten Orte. Geh an einen Ort wie Zuhause oder Arbeit und tippe auf +, um ihn zu benennen.';

  @override
  String get newNamedPlace => 'Diesen Ort benennen';

  @override
  String get editNamedPlace => 'Umbenennen oder Größe ändern';

  @override
  String get namedPlaceHint => 'Name, z. B. Zuhause';

  @override
  String get radiusHeading => 'Zählt im Umkreis von';

  @override
  String radiusMetres(int metres) {
    return '$metres m';
  }

  @override
  String deleteNamedPlaceQuestion(String name) {
    return 'Den benannten Ort „$name“ löschen?';
  }

  @override
  String get deleteNamedPlaceDetail =>
      'Notizen, die dort erfasst wurden, zeigen wieder ihre Koordinaten.';

  @override
  String get agendaToday => 'Heute';

  @override
  String get agendaTomorrow => 'Morgen';

  @override
  String get nothingToday =>
      'Heute steht nichts an. Halte einen Gedanken auf der Startseite fest.';

  @override
  String agendaDay(DateTime day) {
    final intl.DateFormat dayDateFormat = intl.DateFormat(
      'EEEE, d. MMM',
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
  String get nothingPlanned => 'Nichts geplant';

  @override
  String get justCaptured => 'Gerade erfasst';

  @override
  String get allNotesTitle => 'Alle Notizen';

  @override
  String get sidebarAgenda => 'Agenda';

  @override
  String get newRoutineTooltip => 'Neue Routine oder Erinnerung';

  @override
  String get routineOrReminder => 'Routine, Erinnerung, Frosch oder Einheit';

  @override
  String get routine => 'Routine';

  @override
  String get reminder => 'Erinnerung';

  @override
  String get remindMe => 'Erinnere mich …';

  @override
  String get spawnSession => 'Einheit …';

  @override
  String get newRoutine => 'Neue Routine';

  @override
  String get newReminder => 'Neue Erinnerung';

  @override
  String get routineWhatHint => 'Was ist zu tun?';

  @override
  String get fromNote => 'Aus der Notiz';

  @override
  String get noteGone => 'Die Notiz gibt es nicht mehr';

  @override
  String get scheduleSentenceLabel => 'Wann';

  @override
  String get scheduleSentenceHint => 'Jeden Tag um 08:00';

  @override
  String get scheduleSentenceUnknown =>
      'Markierte Wörter werden nicht verstanden und ändern nichts.';

  @override
  String get scheduleSentenceAdvanced => 'Wechsle zu Einfach, um zu tippen.';

  @override
  String quickInAnHour(String time) {
    return 'In 1 Std., $time';
  }

  @override
  String quickTonight(String time) {
    return 'Heute Abend $time';
  }

  @override
  String quickTomorrow(String time) {
    return 'Morgen $time';
  }

  @override
  String quickInAWeek(String time) {
    return 'In einer Woche, $time';
  }

  @override
  String get scheduleSimple => 'Einfach';

  @override
  String get scheduleAdvanced => 'Erweitert';

  @override
  String get repeatOnce => 'Einmal';

  @override
  String get repeatEvery => 'Alle …';

  @override
  String get repeatWeekdays => 'Wochentage';

  @override
  String get repeatMonthDay => 'Monatlich an einem Tag';

  @override
  String get repeatMonthWeekday => 'Monatlich an einem Wochentag';

  @override
  String get dayOfMonthLabel => 'Tag im Monat';

  @override
  String get monthDaySkipped => 'Monate ohne diesen Tag werden übersprungen.';

  @override
  String get whichInMonthLabel => 'Welcher im Monat';

  @override
  String nthOption(String which) {
    String _temp0 = intl.Intl.selectLogic(which, {
      '1': 'Erster',
      '2': 'Zweiter',
      '3': 'Dritter',
      '4': 'Vierter',
      'other': 'Letzter',
    });
    return '$_temp0';
  }

  @override
  String get weekdayLabel => 'Wochentag';

  @override
  String get endsLabel => 'Endet';

  @override
  String get endNever => 'Nie';

  @override
  String get endOnDay => 'An einem Tag';

  @override
  String get endAfterCount => 'Nach einer bestimmten Anzahl';

  @override
  String get endLastDay => 'Letzter Tag';

  @override
  String get endCountLabel => 'Wie oft';

  @override
  String get endCountExplain => 'Jede Uhrzeit zählt einzeln.';

  @override
  String unitTimes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Mal',
      one: 'Mal',
    );
    return '$_temp0';
  }

  @override
  String get everyLabel => 'Alle';

  @override
  String get fewer => 'Weniger';

  @override
  String get more => 'Mehr';

  @override
  String unitMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Minuten',
      one: 'Minute',
    );
    return '$_temp0';
  }

  @override
  String unitHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Stunden',
      one: 'Stunde',
    );
    return '$_temp0';
  }

  @override
  String unitDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tage',
      one: 'Tag',
    );
    return '$_temp0';
  }

  @override
  String unitWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Wochen',
      one: 'Woche',
    );
    return '$_temp0';
  }

  @override
  String unitMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Monate',
      one: 'Monat',
    );
    return '$_temp0';
  }

  @override
  String unitYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Jahre',
      one: 'Jahr',
    );
    return '$_temp0';
  }

  @override
  String get startsOn => 'Ab';

  @override
  String get onDay => 'Am';

  @override
  String get timesHeading => 'Uhrzeiten';

  @override
  String get allDay => 'Ganztägig';

  @override
  String get addTime => 'Uhrzeit hinzufügen';

  @override
  String removeTime(String time) {
    return '$time entfernen';
  }

  @override
  String get rruleLabel => 'Wiederholregel (RRULE)';

  @override
  String get rruleHelper =>
      'Leer lassen für einmal. Beispiel: FREQ=MONTHLY;BYDAY=1MO';

  @override
  String rruleInvalid(String detail) {
    return 'Keine Regel, die die App versteht: $detail';
  }

  @override
  String get nextOccurrences => 'Als Nächstes';

  @override
  String get neverDue => 'Das kommt nie vor.';

  @override
  String get deleteRoutineQuestion =>
      'Diese Routine löschen? Sie bleibt 30 Tage im Papierkorb. Ihre Notiz bleibt.';

  @override
  String get deleteReminderQuestion =>
      'Diese Erinnerung löschen? Sie bleibt 30 Tage im Papierkorb. Ihre Notiz bleibt.';

  @override
  String get routinesHeading => 'Routinen und Erinnerungen';

  @override
  String everyNDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle $count Tage',
      one: 'Jeden Tag',
    );
    return '$_temp0';
  }

  @override
  String everyNWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle $count Wochen',
      one: 'Jede Woche',
    );
    return '$_temp0';
  }

  @override
  String everyNMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle $count Monate',
      one: 'Jeden Monat',
    );
    return '$_temp0';
  }

  @override
  String everyNYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle $count Jahre',
      one: 'Jedes Jahr',
    );
    return '$_temp0';
  }

  @override
  String onWeekdays(String days) {
    return 'Immer $days';
  }

  @override
  String onceOn(String date) {
    return 'Einmal, $date';
  }

  @override
  String ruleSummary(String rule) {
    return 'Regel: $rule';
  }

  @override
  String everyMonthOnDay(int count, int day) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle $count Monate am $day.',
      one: 'Jeden Monat am $day.',
    );
    return '$_temp0';
  }

  @override
  String everyMonthOnNth(int count, String nth, String weekday) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle $count Monate am $nth $weekday',
      one: 'Jeden Monat am $nth $weekday',
    );
    return '$_temp0';
  }

  @override
  String nthWord(String which) {
    String _temp0 = intl.Intl.selectLogic(which, {
      '1': 'ersten',
      '2': 'zweiten',
      '3': 'dritten',
      '4': 'vierten',
      'other': 'letzten',
    });
    return '$_temp0';
  }

  @override
  String repeatUntil(String repeat, String date) {
    return '$repeat, bis $date';
  }

  @override
  String repeatCount(int count, String repeat) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$repeat, $count-mal',
      one: '$repeat, einmal',
    );
    return '$_temp0';
  }

  @override
  String get markDone => 'Erledigt';

  @override
  String get notFiled => 'Nicht abgelegt';

  @override
  String get alarmChannel => 'Routinen und Erinnerungen';

  @override
  String get snooze => 'Später';

  @override
  String get snoozeQuestion => 'Erinnere mich wieder in …';

  @override
  String get snooze10 => '10 Min.';

  @override
  String get snooze30 => '30 Min.';

  @override
  String get snooze60 => '1 Std.';

  @override
  String snoozeHours(int hours) {
    return '$hours Std.';
  }

  @override
  String get snoozeLevel => 'Später-Zeiten';

  @override
  String get snoozeLevelDetail =>
      'Wie lange Später wartet. Längere Zeiten helfen, wenn du etwas auf den Abend verschiebst.';

  @override
  String get snoozeLevelNormal => 'Normal';

  @override
  String get snoozeLevelLazy => 'Faul';

  @override
  String get snoozeLevelDepression => 'Depression';

  @override
  String snoozeLevelChoice(String level, String choices) {
    return '$level: $choices';
  }

  @override
  String get notToday => 'Nicht heute';

  @override
  String get editSchedule => 'Plan bearbeiten';

  @override
  String get notTodayQuestion => 'Auslassen oder morgen zur selben Zeit?';

  @override
  String get skip => 'Auslassen';

  @override
  String get notTodayTomorrow => 'Morgen';

  @override
  String get occurrenceSkipped => 'Ausgelassen';

  @override
  String get occurrenceTomorrowInstead => 'Stattdessen am Tag danach';

  @override
  String get occurrenceFromDayBefore => 'Vom Vortag';

  @override
  String get notificationAlreadyDone => 'Schon erledigt';

  @override
  String get notificationSkipped => 'Ausgelassen';

  @override
  String get alarmsBanner =>
      'Alarme kommen vielleicht zu spät oder gar nicht: Eine Erlaubnis fehlt. Tippe hier, um das zu beheben.';

  @override
  String get setupTitle => 'Alarme einrichten';

  @override
  String setupStep(int step, int count) {
    return 'Schritt $step von $count';
  }

  @override
  String get setupAllow => 'Erlauben';

  @override
  String get setupGranted => 'Erlaubt';

  @override
  String get setupNext => 'Weiter';

  @override
  String get setupDone => 'Fertig';

  @override
  String get permNotifications => 'Benachrichtigungen';

  @override
  String get permNotificationsWhy =>
      'Routinen und Erinnerungen erscheinen als Benachrichtigung. Dort hakst du sie als erledigt ab oder verschiebst sie auf später – auch auf dem Sperrbildschirm.';

  @override
  String get permExactAlarms => 'Alarme auf die Minute';

  @override
  String get permExactAlarmsWhy =>
      'Ohne diese Erlaubnis kann Android einen Alarm bis zu einer Viertelstunde zu spät bringen. Schalte sie auf der Seite, die sich öffnet, für Old Brain Fix ein.';

  @override
  String get permFullScreen => 'Vollbild-Alarme';

  @override
  String get permFullScreenWhy =>
      'Damit kann eine Routine, die du immer wieder übergehst, zu einem Vollbild-Alarm werden, den du nicht übersiehst – wenn du das für sie einschaltest. Schalte es auf der Seite, die sich öffnet, für Old Brain Fix ein.';

  @override
  String get permAlarms => 'Alarme';

  @override
  String get permAlarmsWhy =>
      'Damit kann eine Routine, die du immer wieder übergehst, zu einem Alarm werden, der auch im Stummmodus und im Fokus klingelt – wenn du das für sie einschaltest. Erlaube es im Dialog, der sich öffnet, oder für Old Brain Fix in den Einstellungen.';

  @override
  String get catchUpTitle => 'Verpasst, während das Handy aus war';

  @override
  String get catchUpOne =>
      'Ein Alarm wurde verpasst. Öffne die App, um ihn zu sehen.';

  @override
  String catchUpMany(String count) {
    return '$count Alarme wurden verpasst. Öffne die App, um sie zu sehen.';
  }

  @override
  String get missedTitle => 'Verpasst';

  @override
  String missedTimes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count-mal',
      one: 'einmal',
    );
    return '$_temp0';
  }

  @override
  String missedMore(int count) {
    return 'und $count weitere';
  }

  @override
  String get missedSeen => 'Gesehen';

  @override
  String get renagHeading => 'Erneut erinnern';

  @override
  String renagSummary(int minutes) {
    return 'Klingelt alle $minutes Min. wieder, bis es erledigt ist';
  }

  @override
  String get renagExplain =>
      'Ein unbeachteter Alarm klingelt in diesem Abstand wieder, bis er erledigt oder verschoben ist oder der nächste fällig wird; dann gilt er als verpasst. Eine Erinnerung hört um Mitternacht auf.';

  @override
  String get renagThis => 'Für diese';

  @override
  String get renagDevice => 'Standard auf diesem Handy';

  @override
  String renagDeviceDefault(int minutes) {
    return 'Standard ($minutes Min.)';
  }

  @override
  String renagMinutes(int minutes) {
    return '$minutes Min.';
  }

  @override
  String get ringChannel => 'Vollbild-Alarme';

  @override
  String get escalatedChannel => 'Eskalierte Alarme';

  @override
  String get quietChannel => 'Routinen und Erinnerungen in der Ruhezeit';

  @override
  String get quietToday => 'Heute ruhig';

  @override
  String get quietDayLine => 'Ruhiger Tag bis Mitternacht';

  @override
  String get endQuietDay => 'Ruhigen Tag beenden';

  @override
  String get agendaPlus => 'Neue Erinnerung, Routine oder Einheit';

  @override
  String get quietDayEnd => 'Beenden';

  @override
  String get headsUpChannel => 'Vorwarnungen';

  @override
  String get headsUpsHeading => 'Vorwarnungen';

  @override
  String get addHeadsUp => 'Vorwarnung hinzufügen';

  @override
  String get removeHeadsUp => 'Vorwarnung entfernen';

  @override
  String get headsUpCustom => 'Eigene…';

  @override
  String get headsUpCustomTitle => 'Eigene Vorwarnung';

  @override
  String get headsUpCustomCount => 'Wie lange vorher';

  @override
  String headsUpCustomRange(int most) {
    return 'Von 1 bis $most.';
  }

  @override
  String headsUpMinutesBefore(int minutes) {
    return '$minutes Min. vorher';
  }

  @override
  String headsUpHoursBefore(int hours) {
    return '$hours Std. vorher';
  }

  @override
  String headsUpHoursMinutesBefore(int hours, int minutes) {
    return '$hours Std. $minutes Min. vorher';
  }

  @override
  String headsUpDaysBefore(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days Tage vorher',
      one: '1 Tag vorher',
    );
    return '$_temp0';
  }

  @override
  String headsUpWeeksBefore(int weeks) {
    String _temp0 = intl.Intl.pluralLogic(
      weeks,
      locale: localeName,
      other: '$weeks Wochen vorher',
      one: '1 Woche vorher',
    );
    return '$_temp0';
  }

  @override
  String headsUpInMinutes(int minutes) {
    return 'in $minutes Min.';
  }

  @override
  String headsUpInHours(int hours) {
    return 'in $hours Std.';
  }

  @override
  String headsUpInHoursMinutes(int hours, int minutes) {
    return 'in $hours Std. $minutes Min.';
  }

  @override
  String headsUpInDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'in $days Tagen',
      one: 'in 1 Tag',
    );
    return '$_temp0';
  }

  @override
  String headsUpInWeeks(int weeks) {
    String _temp0 = intl.Intl.pluralLogic(
      weeks,
      locale: localeName,
      other: 'in $weeks Wochen',
      one: 'in 1 Woche',
    );
    return '$_temp0';
  }

  @override
  String get escalationHeading => 'Eskalation';

  @override
  String get escalationOff => 'Aus: klingelt nur wieder';

  @override
  String escalationSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Vollbild-Alarm, nachdem es $count-mal unbeachtet wieder geklingelt hat',
      one: 'Vollbild-Alarm, nachdem es einmal unbeachtet wieder geklingelt hat',
    );
    return '$_temp0';
  }

  @override
  String get escalationExplain =>
      'Wird diese immer wieder übergangen, wird sie zu einem Vollbild-Alarm mit Ton, auch über dem Sperrbildschirm. Er klingelt bis zu 5 Minuten lang und klingelt danach in gewohntem Abstand wieder, bis sie erledigt oder verschoben ist.';

  @override
  String get escalationSwitch => 'Zum Vollbild-Alarm eskalieren';

  @override
  String get escalationSwitchIphone => 'Zu einem iPhone-Alarm eskalieren';

  @override
  String escalationSummaryIphone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'iPhone-Alarm, nachdem es $count-mal unbeachtet wieder geklingelt hat',
      one: 'iPhone-Alarm, nachdem es einmal unbeachtet wieder geklingelt hat',
    );
    return '$_temp0';
  }

  @override
  String get escalationExplainIphone =>
      'Wird diese immer wieder übergangen, klingelt sie als iPhone-Alarm, auch im Stummmodus und im Fokus und auf dem Sperrbildschirm. Stopp zählt als erledigt; Später lässt sie in 10 Min. wieder klingeln.';

  @override
  String get escalationAfter => 'Nach so oft unbeachtetem Wiederklingeln';

  @override
  String get ringHeading => 'Klingeln';

  @override
  String get ringExplain =>
      'Android-Telefone und der Desktop klingeln diese Routine mit diesem Ton statt mit ihrem eigenen; ein iPhone behält vorerst seinen eigenen Ton. Ein Gerät mit ausgeschalteten Benachrichtigungen oder in seiner Ruhezeit bleibt still, und die Eskalation klingelt mit dem Alarmton des Systems.';

  @override
  String get ringSound => 'Ton';

  @override
  String get ringDeviceSound => 'Ton dieses Geräts';

  @override
  String get ringListen => 'Anhören';

  @override
  String get ringSoundChime => 'Gong';

  @override
  String get ringSoundBell => 'Glocke';

  @override
  String get ringSoundMarimba => 'Marimba';

  @override
  String get ringSoundPulse => 'Puls';

  @override
  String get ringSoundRising => 'Steigende Töne';

  @override
  String get ringSoundUrgent => 'Dringend';

  @override
  String get ringOwnSound => 'Eigener Ton';

  @override
  String get ringOwnRecording => 'Aufnahme';

  @override
  String get ringOwnPick => 'Datei wählen …';

  @override
  String get ringOwnRecord => 'Aufnehmen';

  @override
  String get ringOwnStop => 'Stopp';

  @override
  String ringOwnTooLong(String length) {
    return 'Dieser Ton dauert $length. Ein eigener Ton muss kürzer als 30 Sekunden sein.';
  }

  @override
  String get ringOwnNoSound =>
      'Diese Datei enthält keinen Ton, den Old Brain Fix abspielen kann.';

  @override
  String get ringOwnNoMicrophone => 'Kein Mikrofon zum Aufnehmen.';

  @override
  String get ringOwnShared =>
      'Alle in diesem geteilten Bereich hören diesen Ton, und er wird auf ihre Geräte synchronisiert.';

  @override
  String get ringOwnIphone =>
      'Dieses iPhone klingelt weiterhin mit seinem eigenen Benachrichtigungston.';

  @override
  String get nudgeHeading => 'Erinnere mich ans Einsortieren in';

  @override
  String unsortedBanner(int count) {
    return '$count unsortiert';
  }

  @override
  String get noUnsorted => 'Nichts ist unsortiert. Gut gemacht!';

  @override
  String get nudgeScreenTitle => 'Warten aufs Einsortieren';

  @override
  String nudgeMore(int count) {
    return '+$count';
  }

  @override
  String get nudgeMoreTooltip => 'Alle unsortierten Notizen';

  @override
  String get nudgeChannel => 'Stupser';

  @override
  String nudgeTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notizen sind unsortiert',
      one: '1 Notiz ist unsortiert',
    );
    return '$_temp0';
  }

  @override
  String get nudgeBody => 'Tippe, um sie einzusortieren.';

  @override
  String get nudgeSettingsExplain =>
      'Solange etwas unsortiert ist, kommt ein unbeachteter Stupser nach dieser Zeit wieder. In der Ruhezeit warten Stupser, bis sie endet; Routinen und Erinnerungen erscheinen pünktlich, aber ohne Ton, außer mit Eskalation; nur eine ganztägige wartet, bis sie endet.';

  @override
  String get nudgeRepeat => 'Erneut stupsen nach';

  @override
  String get quietHours => 'Ruhezeit';

  @override
  String get quietFrom => 'Von';

  @override
  String get quietUntil => 'Bis';

  @override
  String get yes => 'Ja';

  @override
  String get no => 'Nein';

  @override
  String get deleteNoteLinkedDetail =>
      'Sie bleiben mit ihr 30 Tage im Papierkorb und kommen zurück, wenn du sie wiederherstellst.';

  @override
  String get noteInTrash => 'Die Notiz liegt im Papierkorb';

  @override
  String get noteDeleted => 'Die Notiz wurde gelöscht';

  @override
  String get allowAccess => 'Erlauben';

  @override
  String get captureContextTitle => 'Erfassungskontext';

  @override
  String get captureContextIntro =>
      'Außer wann und wo kann eine Notiz noch mehr darüber festhalten, was gerade los war. Das ist aus, bis du es einschaltest, und bleibt in der Notiz auf deinen eigenen Geräten.';

  @override
  String get calendarContextSwitch => 'Laufenden Termin notieren';

  @override
  String get calendarContextDetail =>
      'Der Termin, der läuft, wenn du eine Notiz erfasst, etwa „während: Zahnarzt“.';

  @override
  String get bluetoothContextSwitch => 'Bluetooth-Gerät';

  @override
  String get bluetoothContextDetail =>
      'Das Gerät, das verbunden ist, wenn du eine Notiz erfasst, etwa dein Auto oder deine Kopfhörer.';

  @override
  String get calendarExplainTitle => 'Deinen Termin merken?';

  @override
  String get calendarExplainBody =>
      'Old Brain Fix kann notieren, welcher Termin in deinem Kalender gerade läuft, wenn du eine Notiz erfasst – dann steht dort auch Tage später noch „während: Zahnarzt“. Dein Kalender wird nur in diesem Moment gelesen. Der Termin geht nur dorthin, wohin seine Notiz geht: auf deine eigenen Geräte und zu den Menschen eines geteilten Bereichs, in dem du die Notiz ablegst. Sonst zu niemandem.';

  @override
  String get bluetoothExplainTitle => 'Merken, was verbunden war?';

  @override
  String get bluetoothExplainBody =>
      'Old Brain Fix kann notieren, welches Bluetooth-Gerät verbunden ist, wenn du eine Notiz erfasst, etwa dein Auto oder deine Kopfhörer. Android nennt das „Geräte in der Nähe“; Old Brain Fix liest nur die Namen verbundener Geräte und sucht nie nach anderen. Der Name geht nur dorthin, wohin seine Notiz geht: auf deine eigenen Geräte und zu den Menschen eines geteilten Bereichs, in dem du die Notiz ablegst. Sonst zu niemandem.';

  @override
  String get bluetoothExplainBodyIphone =>
      'Old Brain Fix kann notieren, über welches Bluetooth-Gerät das iPhone den Ton spielt, wenn du eine Notiz erfasst, etwa dein Auto oder deine Kopfhörer. Es liest nur den Namen dieses Geräts und sucht nie nach anderen. Der Name geht nur dorthin, wohin seine Notiz geht: auf deine eigenen Geräte und zu den Menschen eines geteilten Bereichs, in dem du die Notiz ablegst. Sonst zu niemandem.';

  @override
  String get bluetoothNotAllowed =>
      'Old Brain Fix darf deine Bluetooth-Geräte nicht sehen.';

  @override
  String contextSourceApp(String app) {
    return 'Geteilt aus $app';
  }

  @override
  String contextDuring(String events) {
    return 'Während: $events';
  }

  @override
  String contextBluetooth(String devices) {
    return 'Verbunden: $devices';
  }

  @override
  String get copyText => 'Text kopieren';

  @override
  String sectionEdited(String when) {
    return 'Bearbeitet $when';
  }

  @override
  String sectionEditedBy(String when, String name) {
    return 'Bearbeitet $when von $name';
  }

  @override
  String get moreCaptureContext => 'Mehr zur Erfassung';

  @override
  String get recording => 'Aufnahme läuft …';

  @override
  String get stopRecording => 'Beenden';

  @override
  String get voiceRecording => 'Sprachaufnahme';

  @override
  String get playRecording => 'Sprachaufnahme abspielen';

  @override
  String get stopPlaying => 'Anhalten';

  @override
  String get privateRecording => 'Private Aufnahme';

  @override
  String get microphoneExplainTitle => 'Mikrofon verwenden?';

  @override
  String get microphoneExplainBody =>
      'Sprachnotizen nehmen auf, was du sagst – so bleibt ein Gedanke erhalten, bevor er weg ist. Old Brain Fix nutzt das Mikrofon nur, während du aufnimmst. Die Aufnahme geht nur dorthin, wohin ihre Notiz geht: auf deine eigenen Geräte und zu den Menschen eines geteilten Bereichs, in dem du die Notiz ablegst. Sonst zu niemandem.';

  @override
  String get microphoneMissing => 'Sprachnotizen brauchen das Mikrofon.';

  @override
  String get typeInstead => 'Lieber tippen';

  @override
  String get widgetNothingToday => 'Heute steht nichts an.';

  @override
  String get speechModelTitle => 'Sprachmodell';

  @override
  String get speechModelIntro =>
      'Sprachnotizen bekommen ein Transkript, das du lesen und durchsuchen kannst. Whisper schreibt es auf diesem Telefon, auf Deutsch oder Englisch, mit einem Sprachmodell, das es einmal braucht. Die Aufnahme bleibt immer erhalten.';

  @override
  String speechModelSource(int megabytes) {
    return 'Der Download ist etwa $megabytes MB groß, kommt nur aus dem eigenen Release von Old Brain Fix auf GitHub und wird vor der Verwendung mit einer festen Prüfsumme geprüft. Am besten im WLAN. Sonst wird nie etwas gesendet oder geladen.';
  }

  @override
  String get speechModelCredit =>
      'Das Sprachmodell ist das Basismodell von Whisper von OpenAI, Copyright (c) 2022 OpenAI, unter der MIT-Lizenz.';

  @override
  String get speechModelChecking => 'Sprachmodell wird geprüft …';

  @override
  String get speechModelUnsupported =>
      'Auf diesem Gerät gibt es keine Transkripte. Sprachaufnahmen bleiben, wie sie sind.';

  @override
  String get speechModelReady =>
      'Das Sprachmodell ist bereit. Sprachnotizen werden auf diesem Telefon transkribiert.';

  @override
  String get speechModelMissing => 'Noch kein Sprachmodell';

  @override
  String speechModelDownload(int megabytes) {
    return 'Herunterladen ($megabytes MB)';
  }

  @override
  String get speechModelPick => 'Eigene Datei verwenden';

  @override
  String get speechModelPickDetail =>
      'Es muss die mehrsprachige ggml-base.bin von whisper.cpp sein; jede andere Datei wird abgelehnt.';

  @override
  String speechModelDownloading(String received, String total) {
    return 'Wird geladen: $received von $total MB';
  }

  @override
  String get speechModelFailed =>
      'Der Download wurde nicht fertig, und nichts wurde behalten. Versuch es später noch einmal.';

  @override
  String get speechModelMismatch =>
      'Das ist nicht das erwartete Sprachmodell, deshalb wurde es nicht behalten.';

  @override
  String get speechModelSourceModels =>
      'Jeder Download kommt nur aus dem eigenen Release von Old Brain Fix auf GitHub und wird vor der Verwendung mit einer festen Prüfsumme geprüft. Am besten im WLAN. Sonst wird nie etwas gesendet oder geladen.';

  @override
  String get speechModelCreditModels =>
      'Die Sprachmodelle sind das Basismodell und das kleine Modell von Whisper von OpenAI, Copyright (c) 2022 OpenAI, unter der MIT-Lizenz.';

  @override
  String get speechModelChoice => 'Modell';

  @override
  String speechModelBase(int megabytes) {
    return 'Basis, $megabytes MB';
  }

  @override
  String get speechModelBaseDetail =>
      'Schneller und genug für Deutsch oder Englisch allein.';

  @override
  String speechModelSmall(int megabytes) {
    return 'Klein, $megabytes MB';
  }

  @override
  String get speechModelSmallDetail =>
      'Besser mit englischen Wörtern in deutscher Sprache, aber langsamer, und es braucht mehr Arbeitsspeicher.';

  @override
  String get speechModelKeepsOne =>
      'Wenn du ein Modell wählst, wird es heruntergeladen. Nur das gewählte Modell wird behalten: Das vorige wird gelöscht, sobald das neue bereit ist.';

  @override
  String get speechModelPickEither =>
      'Es muss die mehrsprachige ggml-base.bin oder ggml-small.bin von whisper.cpp sein; jede andere Datei wird abgelehnt.';

  @override
  String get agenda => 'Agenda';

  @override
  String get speechOfferQuestion =>
      'Sprachnotizen auf dem Telefon transkribieren?';

  @override
  String speechOfferDetail(int megabytes) {
    return 'Lade dafür einmal das Sprachmodell herunter ($megabytes MB). Es lädt im Hintergrund, während du weitermachst, und die Einstellungen bieten es jederzeit später an.';
  }

  @override
  String speechOfferMobileData(int megabytes) {
    return 'Du bist mit mobilen Daten online. Der Download verbraucht davon $megabytes MB.';
  }

  @override
  String speechOfferRestored(String model) {
    return 'Die Sicherung nennt das zuvor verwendete Sprachmodell: $model. Lade es einmal herunter. Es lädt im Hintergrund, während du weitermachst, und die Einstellungen bieten es jederzeit später an.';
  }

  @override
  String speechOfferRestoredFile(String model) {
    return 'Die Sicherung nennt das zuvor verwendete Sprachmodell: $model. Es kam aus einer eigenen Datei: Wähle diese Datei noch einmal. Die Einstellungen bieten es jederzeit später an.';
  }

  @override
  String get speechOfferPickAgain => 'Datei noch einmal wählen';

  @override
  String get speechRestoredDownload =>
      'Das Sprachmodell aus der Sicherung ist noch nicht auf diesem Telefon. Herunterladen';

  @override
  String get speechRestoredPick =>
      'Das Sprachmodell aus der Sicherung ist noch nicht auf diesem Telefon. Datei wählen';

  @override
  String get transcribing => 'Wird transkribiert …';

  @override
  String get historyTitle => 'Verlauf';

  @override
  String get streakHeading => 'Serie';

  @override
  String get streakNow => 'Aktuell';

  @override
  String get streakLongest => 'Längste';

  @override
  String get lastSevenDays => 'Letzte 7 Tage';

  @override
  String dayAllDone(String day) {
    return '$day: alles erledigt';
  }

  @override
  String dayPartlyDone(String day) {
    return '$day: teils erledigt, teils verpasst';
  }

  @override
  String dayMissed(String day) {
    return '$day: verpasst';
  }

  @override
  String dayOpen(String day) {
    return '$day: steht noch an';
  }

  @override
  String dayNothing(String day) {
    return '$day: nichts fällig';
  }

  @override
  String get adherenceHeading => 'Einhaltung';

  @override
  String get adherenceThisWeek => 'Diese Woche';

  @override
  String get adherenceThisMonth => 'Diesen Monat';

  @override
  String get adherenceLast30Days => 'Letzte 30 Tage';

  @override
  String adherenceOf(int done, int total) {
    return '$done von $total erledigt';
  }

  @override
  String get adherenceNone => 'Noch nichts';

  @override
  String get showStreaks => 'Serien auf diesem Telefon zeigen';

  @override
  String get showStreaksDetail => 'Die Einhaltung wird immer gezeigt.';

  @override
  String get historyLog => 'Protokoll';

  @override
  String get historyEmpty => 'Bisher war nichts fällig.';

  @override
  String get snoozesHere =>
      'Verschobenes ist nur auf diesem Telefon festgehalten, und nur für etwa den letzten Monat.';

  @override
  String logDone(String time) {
    return 'Erledigt: $time';
  }

  @override
  String logDoneEarly(String time) {
    return 'Früh erledigt: $time';
  }

  @override
  String logDoneLate(String time) {
    return 'Spät erledigt: $time';
  }

  @override
  String get logMissed => 'Verpasst';

  @override
  String get logOpen => 'Fällig, noch nicht erledigt';

  @override
  String daySkipped(String day) {
    return '$day: ausgelassen';
  }

  @override
  String adherenceSkipped(int count) {
    return '$count ausgelassen';
  }

  @override
  String get logSkipped => 'Ausgelassen';

  @override
  String get logSkippedTomorrow => 'Ausgelassen, stattdessen am Tag danach';

  @override
  String get logComing => 'Kommt noch';

  @override
  String logSnoozed(String time) {
    return 'Verschoben bis $time';
  }

  @override
  String get calendarTooltip => 'Kalender';

  @override
  String get addNoteToCalendar => 'In den Kalender, Zeit selbst wählen';

  @override
  String addToCalendarAt(String when) {
    return 'In den Kalender: $when';
  }

  @override
  String get shareCalendarFile => 'Als Kalenderdatei teilen';

  @override
  String get noCalendarApp =>
      'Es gibt keine Kalender-App, die es aufnehmen kann.';

  @override
  String get nothingTakesCalendarFile =>
      'Keine App kann die Kalenderdatei annehmen.';

  @override
  String get share => 'Teilen';

  @override
  String get exportCalendarFile => 'Exportieren';

  @override
  String get allRoutinesTitle => 'Alle Routinen und Erinnerungen';

  @override
  String get allRoutinesEmpty => 'Noch keine Routinen oder Erinnerungen.';

  @override
  String get calendarPageTitle => 'Kalender';

  @override
  String get monthCalendarTitle => 'Monatskalender';

  @override
  String get monthPrevious => 'Vorheriger Monat';

  @override
  String get monthNext => 'Nächster Monat';

  @override
  String monthDayPlanned(DateTime day) {
    final intl.DateFormat dayDateFormat = intl.DateFormat(
      'EEEE, d MMMM',
      localeName,
    );
    final String dayString = dayDateFormat.format(day);

    return '$dayString, etwas geplant';
  }

  @override
  String get calendarReadHeading => 'Aus deinem Kalender lesen';

  @override
  String get calendarWriteHeading => 'In deinen Kalender schreiben';

  @override
  String get calendarMirrorSwitch =>
      'Routinen und Erinnerungen in einen Kalender schreiben';

  @override
  String get calendarMirrorDetail =>
      'Deine Routinen und Erinnerungen erscheinen in einem Kalender deiner Wahl auf diesem Gerät und folgen jeder Änderung.';

  @override
  String calendarMirrorIn(String calendar) {
    return 'In „$calendar“. Tippen, um einen anderen Kalender zu wählen.';
  }

  @override
  String get calendarMirrorExplainTitle => 'In deinen Kalender schreiben?';

  @override
  String get calendarMirrorExplainBody =>
      'Old Brain Fix kann deine Routinen und Erinnerungen in einen Kalender deiner Wahl schreiben und aktuell halten. Es ändert oder entfernt nur Termine, die es selbst geschrieben hat, und wenn du das ausschaltest, entfernt es sie wieder. Wohin dieser Kalender synchronisiert, dort erscheinen sie auch.';

  @override
  String get calendarMirrorNotAllowed =>
      'Old Brain Fix darf nicht in deinen Kalender schreiben.';

  @override
  String get calendarMirrorNoCalendar =>
      'Auf diesem Gerät gibt es keinen Kalender, in den geschrieben werden kann.';

  @override
  String get calendarMirrorNotRemoved =>
      'Old Brain Fix konnte die Termine, die es geschrieben hat, nicht aus dem Kalender entfernen.';

  @override
  String get agendaCalendarSwitch =>
      'Termine meines Kalenders in der Agenda zeigen';

  @override
  String get agendaCalendarDetail =>
      'Die Termine der Kalender, die du auswählst, stehen neben deinen Routinen und Erinnerungen. Nichts wird kopiert.';

  @override
  String get agendaCalendarNonePicked =>
      'Noch kein Kalender ausgewählt. Tippen, um Kalender auszuwählen.';

  @override
  String agendaCalendarShows(String calendars) {
    return 'Aus $calendars. Tippen, um andere Kalender auszuwählen.';
  }

  @override
  String get agendaCalendarExplainTitle => 'Deine Termine zeigen?';

  @override
  String get agendaCalendarExplainBody =>
      'Old Brain Fix kann die Termine der Kalender, die du auswählst, in der Agenda zeigen. Es liest sie, wann immer die Agenda sie zeigt, behält keine Kopie und schickt nichts weiter.';

  @override
  String get agendaCalendarNoCalendar =>
      'Auf diesem Gerät gibt es keinen Kalender zum Lesen.';

  @override
  String get agendaCalendarsTitle => 'Kalender in der Agenda';

  @override
  String get agendaCalendarsHint =>
      'Die Agenda zeigt die Termine der hier ausgewählten Kalender.';

  @override
  String appointmentFromCalendar(String calendar) {
    return 'Aus dem Kalender „$calendar“';
  }

  @override
  String get appointmentCopy => 'In eine Notiz kopieren';

  @override
  String get appointmentNoTitle => 'Termin ohne Titel';

  @override
  String appointmentSince(String time) {
    return 'ab $time';
  }

  @override
  String appointmentUntil(String time) {
    return 'bis $time';
  }

  @override
  String appointmentPlace(String place) {
    return 'Ort: $place';
  }

  @override
  String get settingsTitle => 'Einstellungen';

  @override
  String get settingsIntro =>
      'Einfach oder Erweitert und die Papierkorb-Einstellung werden mit deinen eigenen Geräten synchronisiert; die anderen Einstellungen gelten nur für dieses Handy.';

  @override
  String get settingsSearchHint => 'Einstellungen durchsuchen';

  @override
  String settingsSearchNothing(String query) {
    return 'Keine Einstellung passt zu „$query“.';
  }

  @override
  String get settingsPageAgenda => 'Agenda und Alarme';

  @override
  String get settingsPageOther => 'Weitere Funktionen';

  @override
  String get settingsPageHelp => 'Hilfe';

  @override
  String get settingsLook => 'Aussehen';

  @override
  String get dateStyle => 'Datumsformat';

  @override
  String get dateStyleDetail =>
      'Wie Daten auf allen deinen Geräten erscheinen.';

  @override
  String dateStyleRegion(String date) {
    return 'Wie die Region des Telefons: $date';
  }

  @override
  String get firstDay => 'Erster Tag der Woche';

  @override
  String get firstDayDetail =>
      'Mit welchem Tag Wochen beginnen, auf allen deinen Geräten.';

  @override
  String firstDayRegion(String day) {
    return 'Wie die Region des Telefons: $day';
  }

  @override
  String get firstDayMonday => 'Montag';

  @override
  String get firstDaySunday => 'Sonntag';

  @override
  String get firstDaySaturday => 'Samstag';

  @override
  String get themeSystem => 'Wie das System';

  @override
  String get themeLight => 'Hell';

  @override
  String get themeDark => 'Dunkel';

  @override
  String get pictograms => 'Piktogramme';

  @override
  String get pictogramsDetail =>
      'Jeder Knopf und jeder Menüeintrag zeigt ein großes Symbol, der Text steht klein darunter.';

  @override
  String get fatFingers => 'Dicke Finger';

  @override
  String get fatFingersDetail =>
      'Schrift, Symbole und Knöpfe erscheinen 1,3-mal so groß, zusätzlich zur Schriftgröße des Systems, auch im Widget der Agenda.';

  @override
  String get tapMarks => 'Tippen zeigen';

  @override
  String get tapMarksDetail =>
      'Ein grünes „!“ erscheint kurz über dem Finger, wenn ein Tippen etwas bewirkt. Dauert die Aktion länger, erscheint ein zweites, wenn sie fertig ist, ein rotes, wenn sie fehlschlug.';

  @override
  String get textSize => 'Textgröße';

  @override
  String get textSizeDetail =>
      'Wie groß der Text von Notizen, Zeilen, der Agenda und den Antworten von Fragen erscheint, zusätzlich zur Schriftgröße des Systems und zu „Dicke Finger“.';

  @override
  String get textSizeNormal => 'Normal';

  @override
  String get textSizeLarger => 'Größer';

  @override
  String get textSizeLargest => 'Am größten';

  @override
  String get settingsAlarms => 'Alarme';

  @override
  String get notificationsHere => 'Benachrichtigungen auf diesem Handy';

  @override
  String get notificationsHereDetail =>
      'Routinen, Erinnerungen, Vorwarnungen und Stupser klingeln hier. Aus bleibt dieses Handy still, und die Agenda zeigt weiter alles.';

  @override
  String get settingsAlarmSetupDetail =>
      'Die Berechtigungen, die Alarme brauchen, um pünktlich zu klingeln.';

  @override
  String get settingsRenagDetail =>
      'Wie oft ein unbeachteter Alarm erneut klingelt, wenn seine Routine keinen eigenen Abstand hat.';

  @override
  String get allDayFrom => 'Ganztägiges erinnert ab';

  @override
  String get allDayFromDetail =>
      'Vorher steht eine ganztägige Routine oder Erinnerung nur auf der Agenda. Ab dieser Uhrzeit klingelt sie und erinnert erneut. Die Ruhezeit geht vor: Die Routine oder Erinnerung wartet, bis sie endet, und erinnert darin ohne Ton erneut, außer mit Eskalation.';

  @override
  String get alarmSound => 'Alarmton';

  @override
  String get alarmSoundOwn =>
      'Der eigene Klang von Old Brain Fix. Tippen, um einen anderen Ton des Telefons zu wählen.';

  @override
  String get alarmSoundChosen =>
      'Ein Ton des Telefons. Tippen, um einen anderen oder den eigenen Klang von Old Brain Fix zu wählen.';

  @override
  String get settingsNudges => 'Stupser';

  @override
  String get settingsCapture => 'Erfassen';

  @override
  String get settingsNamedPlacesDetail =>
      '„Zuhause“ oder „Arbeit“ statt Koordinaten. Sie gehören zu deinen Notizen, nicht nur zu diesem Handy.';

  @override
  String get settingsCaptureContextDetail => 'Bluetooth-Gerät zu jeder Notiz.';

  @override
  String get settingsSpeechModelDetail => 'Für Transkripte von Sprachnotizen.';

  @override
  String get printService => 'An Old Brain Fix drucken';

  @override
  String get printServiceOn =>
      'Ein. Drucke in einer beliebigen App und wähle Old Brain Fix als Drucker, um die Seiten als PDF zu erfassen.';

  @override
  String get printServiceOff =>
      'Aus. Schalte Old Brain Fix in den Druckeinstellungen von Android ein, um Seiten in eine Notiz zu drucken.';

  @override
  String get printServiceUnknown =>
      'Schalte Old Brain Fix in den Druckeinstellungen von Android ein. Dann drucke in einer beliebigen App und wähle Old Brain Fix als Drucker, um die Seiten als PDF zu erfassen.';

  @override
  String get printServiceOpen => 'Druckeinstellungen öffnen';

  @override
  String get autofillServiceTurnOn => 'Einschalten';

  @override
  String get passwordsAndPasskeys => 'Passwörter und Passkeys';

  @override
  String get passwordsAndPasskeysDetail =>
      'Deine Zugänge füllen Passwörter in anderen Apps und im Browser aus, deine Karten füllen Zahlungsformulare aus, und Websites speichern ihre Passkeys in Zugängen, nach Fingerabdruck oder Displaysperre.';

  @override
  String get passwordsOn => 'Passwörter an';

  @override
  String get passwordsOff => 'Passwörter aus';

  @override
  String get passkeysOn => 'Passkeys an';

  @override
  String get passkeysOff => 'Passkeys aus';

  @override
  String get passwordsChangeInAndroid => 'In Android ändern';

  @override
  String get passwordsTurnOff => 'Ausschalten';

  @override
  String get settingsHistory => 'Verlauf';

  @override
  String get aboutTitle => 'Über Old Brain Fix';

  @override
  String get aboutTagline =>
      'Einen Gedanken mit einem Tipp festhalten. Erinnert werden, bis er einsortiert oder erledigt ist.';

  @override
  String versionLabel(String version, String build) {
    return 'Version $version ($build)';
  }

  @override
  String get frameTimesOn => 'Bildzeiten an';

  @override
  String get frameTimesOff => 'Bildzeiten aus';

  @override
  String frameTimesLast(String build, String raster) {
    return 'Letzte Bilder: Aufbau $build ms, Rastern $raster ms';
  }

  @override
  String frameTimesWorst(String total) {
    return 'Langsamstes der letzten Sekunde: $total ms';
  }

  @override
  String get documentation => 'Dokumentation';

  @override
  String get privacyPolicy => 'Datenschutzerklärung';

  @override
  String get sourceCode => 'Quellcode';

  @override
  String get reportProblem => 'Ein Problem oder eine Idee melden';

  @override
  String get githubIssues => 'GitHub-Issues';

  @override
  String get writeTheDeveloper => 'Dem Entwickler schreiben';

  @override
  String get buyCoffee => 'Spendier mir einen Kaffee';

  @override
  String get coffeeSubtitle => 'Auf Ko-fi, wenn Old Brain Fix dir hilft';

  @override
  String get openSourceLicenses => 'Open-Source-Lizenzen';

  @override
  String get dangerButton => 'NICHT DRÜCKEN.\nGEFAHR';

  @override
  String get dangerThanks => 'Danke, dass du Old Brain Fix benutzt!';

  @override
  String get settingsPrivacy => 'Privatsphäre';

  @override
  String get appLock => 'App-Sperre';

  @override
  String get appLockDetail =>
      'Fragt nach der PIN, bevor deine Notizen zu sehen sind. Erfassen und Alarme brauchen sie nie.';

  @override
  String get appLockOff => 'App-Sperre ausschalten';

  @override
  String get unlockApp => 'Old Brain Fix entsperren';

  @override
  String get lockedTitle => 'Old Brain Fix ist gesperrt';

  @override
  String get lockedExplain =>
      'Entsperre, um deine Notizen zu sehen. Mit + kannst du sofort erfassen.';

  @override
  String get unlock => 'Entsperren';

  @override
  String get unlockBiometrics =>
      'Mit Fingerabdruck oder Displaysperre entsperren';

  @override
  String get unlockBiometricsIphone => 'Mit Face ID oder Touch ID entsperren';

  @override
  String get biometricsDetail => 'Die PIN funktioniert immer auch.';

  @override
  String get pinLabel => 'PIN';

  @override
  String get pinAgainLabel => 'PIN wiederholen';

  @override
  String get pinWrong => 'Falsche PIN';

  @override
  String pinTooShort(int count) {
    return 'Mindestens $count Ziffern';
  }

  @override
  String get pinMismatch => 'Die beiden PINs sind verschieden';

  @override
  String get pinNewTitle => 'Neue PIN';

  @override
  String get pinNewExplain =>
      'Sie entsperrt die App-Sperre und die Bereichssperren auf diesem Handy.';

  @override
  String get forgotPin => 'PIN vergessen?';

  @override
  String get forgotPinIntro =>
      'Gib die Passphrase deiner Sicherungen ein oder den Wiederherstellungsschlüssel von deinem Wiederherstellungsblatt. Dann wählst du eine neue PIN. Deine Notizen bleiben, wie sie sind.';

  @override
  String get forgotPinNoBackups =>
      'Mit der Passphrase oder dem Wiederherstellungsblatt deiner Sicherungen könntest du hier eine neue PIN festlegen. Auf diesem Handy sind aber keine Sicherungen eingerichtet, also gibt es beides nicht.';

  @override
  String get forgotPinContinue => 'Neue PIN wählen';

  @override
  String get forgotPinChecking => 'Wird geprüft …';

  @override
  String get forgotPinWrong =>
      'Das ist nicht die Passphrase oder der Wiederherstellungsschlüssel deiner Sicherungen. Eine ältere Passphrase oder ein älteres Wiederherstellungsblatt gilt hier nicht mehr.';

  @override
  String get forgotPinNeither => 'Wenn du beides nicht hast';

  @override
  String get forgotPinStaysLocked =>
      'Niemand kann die PIN für dich zurücksetzen. Was sie sperrt, bleibt auf diesem Handy gesperrt. Wenn du mit anderen Geräten synchronisierst, sind deine synchronisierten Notizen dort noch da. Installierst du die App neu, startet sie auf diesem Handy ohne deine Notizen.';

  @override
  String get pinNoWayBack =>
      'Wenn du diese PIN vergisst, kommst du mit der Passphrase oder dem Wiederherstellungsblatt deiner Sicherungen wieder hinein. Du hast noch keine Sicherungen eingerichtet.';

  @override
  String get spotSettingsAppLock =>
      'PIN vergessen? Mit der Passphrase oder dem Wiederherstellungsblatt deiner Sicherungen kommst du wieder hinein.';

  @override
  String get pinChange => 'PIN ändern';

  @override
  String get relockAfter => 'Wieder sperren nach';

  @override
  String get relockDetail =>
      'Wie lange die App im Hintergrund sein darf, bevor sie wieder sperrt.';

  @override
  String get relockAtOnce => 'Sofort';

  @override
  String get areaLocksTitle => 'Bereichssperren';

  @override
  String get areaLocksDetail =>
      'Bereiche, die gesperrt bleiben, auch wenn die App offen ist.';

  @override
  String get areaLocksExplain =>
      'Ein gesperrter Bereich und seine Notizen bleiben verborgen, bis du ihn entsperrst. Seine Alarme erscheinen maskiert, „Private Routine, 08:00“, außer du lässt sie vollständig zeigen; abhaken kannst du sie immer.';

  @override
  String get areaLocked => 'Gesperrt';

  @override
  String unlockArea(String area) {
    return '$area entsperren';
  }

  @override
  String areaLockOff(String area) {
    return '$area dauerhaft entsperren';
  }

  @override
  String areaShowFull(String area) {
    return 'Alarme von $area vollständig zeigen';
  }

  @override
  String get areaAlarmsShow => 'Alarme und Agenda zeigen';

  @override
  String get areaAlarmsMasked => 'Maskiert';

  @override
  String get areaAlarmsFull => 'Vollständig';

  @override
  String get maskedRoutine => 'Private Routine';

  @override
  String maskedRoutineAt(String time) {
    return 'Private Routine, $time';
  }

  @override
  String get maskedReminder => 'Private Erinnerung';

  @override
  String get syncTitle => 'Synchronisieren';

  @override
  String get syncSettingsEntry => 'Mit einem anderen Gerät synchronisieren';

  @override
  String get syncSettingsDetail =>
      'Einmal per Code koppeln; danach haben beide dieselben Notizen, Bereiche und Routinen.';

  @override
  String get syncJoinIntro =>
      'Öffne auf dem anderen Gerät „Synchronisieren“. Scanne den angezeigten Code oder tippe ihn ein.';

  @override
  String get syncScan => 'Code scannen';

  @override
  String get syncCodeLabel => 'Kopplungscode';

  @override
  String get syncJoin => 'Jetzt synchronisieren';

  @override
  String get syncShowIntro =>
      'Oder zeig hier einen Code, den das andere Gerät scannt.';

  @override
  String get syncShowCode => 'Code dieses Geräts zeigen';

  @override
  String get shareShowIntro =>
      'Oder zeig hier einen Code, den ihr Gerät scannt.';

  @override
  String get hostTitle => 'Code dieses Geräts';

  @override
  String get hostIntro =>
      'Öffne auf dem anderen Gerät „Synchronisieren“ und scanne diesen Code oder tippe den Code darunter ein.';

  @override
  String get hostInviteIntro =>
      'Auf ihrem Gerät „Synchronisieren“ öffnen und diesen Code scannen oder den Code darunter eintippen. Ihr Profil wird dann hier zur Bestätigung gezeigt.';

  @override
  String get hostTypedCode => 'Code zum Eintippen';

  @override
  String get hostStays =>
      'Der Code gilt, solange diese Seite offen ist. Geh zurück, sobald das andere Gerät meldet, dass es synchronisiert hat.';

  @override
  String get hostNoNetwork =>
      'Dieses Gerät ist in keinem WLAN. Verbinde es mit demselben WLAN wie das andere Gerät und versuch es dann noch einmal.';

  @override
  String get hostLocked =>
      'Zu viele falsche Codes wurden versucht. Erzeuge einen neuen Code, um weiterzumachen.';

  @override
  String get hostFailed =>
      'Es konnte kein Code erzeugt werden. Versuch es noch einmal.';

  @override
  String get hostTryAgain => 'Noch einmal versuchen';

  @override
  String get hostNewCode => 'Neuer Code';

  @override
  String hostAskTitle(String name) {
    return '$name beitreten lassen?';
  }

  @override
  String get hostAskUnnamed => 'Das andere Gerät beitreten lassen?';

  @override
  String get hostAskText =>
      'Es bekommt alles auf diesem Gerät und synchronisiert sich von da an mit ihm. Sag nur bei einem eigenen Gerät Ja.';

  @override
  String get hostAllow => 'Beitreten lassen';

  @override
  String get syncSyncing => 'Wird synchronisiert …';

  @override
  String syncConfirmOn(String name) {
    return 'Auf $name bestätigen …';
  }

  @override
  String get syncConfirmOnOther => 'Auf dem anderen Gerät bestätigen …';

  @override
  String get syncInvalidCode =>
      'Das ist kein Kopplungscode. Vergleiche ihn mit dem Bildschirm des anderen Geräts.';

  @override
  String get syncNoCode => 'Auf dem Foto wurde kein Kopplungscode gefunden.';

  @override
  String syncCameIn(String name, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Änderungen angekommen',
      one: '1 Änderung angekommen',
      zero: 'nichts Neues angekommen',
    );
    return 'Mit $name synchronisiert: $_temp0.';
  }

  @override
  String syncRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count Änderungen wurden abgelehnt: Ihre Signaturen passten nicht.',
      one: '1 Änderung wurde abgelehnt: Ihre Signatur passte nicht.',
    );
    return '$_temp0';
  }

  @override
  String get syncFailNotPrivate =>
      'Dieser Code zeigt aus deinem Heimnetz hinaus. Nur Geräte im selben Netz können sich synchronisieren.';

  @override
  String get syncFailUnreachable =>
      'Das andere Gerät hat nicht geantwortet. Zeigt es den Code noch, und sind beide im selben WLAN?';

  @override
  String get syncFailWrongHost =>
      'Das ist nicht das Gerät, zu dem der Code gehört.';

  @override
  String get syncFailWrongPin =>
      'Die PIN passt nicht. Tippe den Code noch einmal ein.';

  @override
  String get syncFailLocked =>
      'Zu viele falsche Versuche. Lass auf dem anderen Gerät einen neuen Code zeigen.';

  @override
  String get syncFailDeclined => 'Das andere Gerät hat dieses abgelehnt.';

  @override
  String get syncFailUpdateHere =>
      'Old Brain Fix auf diesem Gerät braucht ein Update, um mit dem anderen Gerät zu synchronisieren.';

  @override
  String get syncFailUpdateThere =>
      'Old Brain Fix auf dem anderen Gerät braucht ein Update, um mit diesem zu synchronisieren.';

  @override
  String syncUpdateHereWith(String name) {
    return 'Old Brain Fix auf diesem Gerät braucht ein Update, um mit $name zu synchronisieren.';
  }

  @override
  String syncUpdateThereWith(String name) {
    return 'Old Brain Fix auf $name braucht ein Update, um mit diesem Gerät zu synchronisieren.';
  }

  @override
  String get folderNeedsUpdate =>
      'Ein anderes Gerät schreibt ein neueres Format in den geteilten Ordner. Old Brain Fix auf diesem Gerät braucht ein Update, um es zu lesen.';

  @override
  String get syncFailFailed =>
      'Die Synchronisierung brach ab. Nichts ging verloren; versuch es noch einmal.';

  @override
  String get pairedDevicesTitle => 'Gekoppelte Geräte';

  @override
  String get pairedNone => 'Noch keine gekoppelten Geräte.';

  @override
  String get pairedReachable => 'Erreichbar';

  @override
  String get pairedNotFound => 'Nicht gefunden';

  @override
  String pairedSyncedMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'vor $minutes Min. synchronisiert',
      one: 'vor 1 Min. synchronisiert',
      zero: 'gerade synchronisiert',
    );
    return '$_temp0';
  }

  @override
  String pairedSyncedHours(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: 'vor $hours Stunden synchronisiert',
      one: 'vor 1 Stunde synchronisiert',
    );
    return '$_temp0';
  }

  @override
  String pairedSyncedDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'vor $days Tagen synchronisiert',
      one: 'gestern synchronisiert',
    );
    return '$_temp0';
  }

  @override
  String get pairedSyncNow => 'Jetzt synchronisieren';

  @override
  String get forgetDevice => 'Vergessen';

  @override
  String get syncSettingsStay =>
      'Einfach oder Erweitert und die Papierkorb-Einstellung werden mit deinen eigenen Geräten synchronisiert; andere Einstellungen bleiben auf jedem Gerät.';

  @override
  String get syncAutomatically => 'Automatisch synchronisieren';

  @override
  String get syncAutoIntro =>
      'Gekoppelte Geräte im selben WLAN synchronisieren sich von selbst: etwa einmal pro Minute, während die App offen ist, und im Hintergrund jede Viertelstunde. Über mobile Daten synchronisiert nur der gemeinsame Ordner.';

  @override
  String get conflictsTitle => 'Konflikte';

  @override
  String conflictsEntry(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Konflikte zu klären',
      one: '1 Konflikt zu klären',
      zero: 'Keine Konflikte',
    );
    return '$_temp0';
  }

  @override
  String get conflictsIntro =>
      'Zwei Geräte haben dasselbe geändert, bevor sie sich synchronisiert haben. Tippe auf die Fassung, die bleibt; bis dahin wird die neuere gezeigt.';

  @override
  String get conflictsNone => 'Keine Konflikte. Alle Geräte sind sich einig.';

  @override
  String get conflictNoteText => 'Text einer Notiz';

  @override
  String get conflictSectionText => 'Zur Notiz hinzugefügter Text';

  @override
  String get conflictLineText => 'Zeile einer Checkliste';

  @override
  String get conflictShoppingLineText => 'Zeile einer Einkaufsliste';

  @override
  String get conflictAreaName => 'Name eines Bereichs';

  @override
  String get conflictTopicName => 'Name eines Themas';

  @override
  String get conflictPlaceName => 'Name eines benannten Orts';

  @override
  String get conflictPlaceRadius => 'Umkreis eines benannten Orts';

  @override
  String get conflictSchedule => 'Plan einer Routine';

  @override
  String get conflictOther => 'Änderung';

  @override
  String get conflictEmpty => '(leer)';

  @override
  String get conflictNewerFormat =>
      'Eine Fassung wurde mit einer neueren Version von Old Brain Fix geschrieben. Aktualisiere die App, um eine zu wählen.';

  @override
  String get textNewerFormat =>
      'Dieser Text wurde mit einer neueren Version von Old Brain Fix geschrieben. Aktualisiere die App, um ihn zu ändern.';

  @override
  String get newerVersionNeeded =>
      'Von einer neueren Version von Old Brain Fix gespeichert. Aktualisiere die App, um es zu ändern.';

  @override
  String get storeNeedsUpdate =>
      'Die Daten dieses Geräts wurden von einer neueren Version von Old Brain Fix gespeichert; installiere diese Version wieder.';

  @override
  String get storeNeedsUpdateUnchanged =>
      'Auf diesem Gerät wurde nichts verändert.';

  @override
  String conflictOnThisDevice(String when) {
    return 'Auf diesem Gerät, $when';
  }

  @override
  String conflictOnDevice(String device, String when) {
    return 'Auf $device, $when';
  }

  @override
  String conflictOnUnnamed(String when) {
    return 'Auf einem Gerät ohne Namen, $when';
  }

  @override
  String get conflictKeep => 'Diese Fassung behalten';

  @override
  String get folderTitle => 'Geteilter Ordner';

  @override
  String get folderIntro =>
      'Synchronisiert über einen Ordner, den Syncthing, Nextcloud oder ein USB-Stick zwischen deinen Geräten trägt, wo immer sie sind. Alles darin ist verschlüsselt: Nur Geräte, die mit diesem gekoppelt sind, können es lesen.';

  @override
  String get folderPick => 'Ordner wählen';

  @override
  String get folderForget => 'Vergessen';

  @override
  String get folderNotYet => 'Noch nicht synchronisiert';

  @override
  String folderSynced(String when, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Änderungen angekommen',
      one: '1 Änderung angekommen',
      zero: 'nichts Neues',
    );
    return 'Zuletzt synchronisiert $when: $_temp0';
  }

  @override
  String folderUnreachable(String when) {
    return 'Der Ordner war nicht erreichbar ($when). Es wird später wieder versucht.';
  }

  @override
  String folderUnreadable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count Dateien stammen von Geräten, die nicht mit diesem gekoppelt sind. Kopple sie zuerst.',
      one: '1 Datei stammt von einem Gerät, das nicht mit diesem gekoppelt ist. Kopple sie zuerst.',
    );
    return '$_temp0';
  }

  @override
  String get bundleTitle => 'Bündel';

  @override
  String get bundleIntro =>
      'Schickt das Neue als eine Datei über einen beliebigen Messenger oder per Mail, und das andere Gerät importiert sie. Alles darin ist verschlüsselt: Nur Geräte, die mit diesem gekoppelt sind, können es lesen.';

  @override
  String get bundleFor => 'Für';

  @override
  String get bundleEverything => 'Alles';

  @override
  String get bundleSend => 'Bündel senden';

  @override
  String get bundleImport => 'Bündel importieren';

  @override
  String bundleNothingNew(String name) {
    return 'Nichts Neues für $name.';
  }

  @override
  String bundleCameIn(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Mit dem Bündel kamen $count Änderungen an.',
      one: 'Mit dem Bündel kam 1 Änderung an.',
      zero: 'Mit dem Bündel kam nichts Neues an.',
    );
    return '$_temp0';
  }

  @override
  String get bundlePairFirst =>
      'Dieses Bündel stammt von einem Gerät, das nicht mit diesem gekoppelt ist, darum lässt sich nichts darin lesen. Kopple sie zuerst und importiere es dann noch einmal.';

  @override
  String get bundleNotABundle =>
      'Diese Datei ist kein Bündel, das diese App lesen kann.';

  @override
  String get bundleNeedsUpdate =>
      'Dieses Bündel stammt von einem neueren Old Brain Fix. Old Brain Fix auf diesem Gerät braucht ein Update, um es zu lesen.';

  @override
  String get bundleFailed =>
      'Das Bündel hat nicht geklappt. Nichts ging verloren; versuch es noch einmal.';

  @override
  String get bundleNoApp => 'Keine App hier kann das Bündel annehmen.';

  @override
  String get shareArea => 'Mit Menschen teilen …';

  @override
  String get areaShared => 'Geteilt';

  @override
  String get peopleTitle => 'Menschen';

  @override
  String shareTitle(String area) {
    return '$area teilen';
  }

  @override
  String get shareIntro =>
      'Triff die andere Person. Auf ihrem Gerät „Synchronisieren“ öffnen und den Code zeigen lassen; scanne ihn oder tippe ihn hier ein. Ihr Profil wird zur Bestätigung gezeigt; dann bekommt sie diesen Bereich und sonst nichts.';

  @override
  String get roleHeading => 'Sie darf';

  @override
  String get roleManager => 'Verwalter';

  @override
  String get roleMember => 'Mitglied';

  @override
  String get roleManagerDetail => 'Alles in diesem Bereich.';

  @override
  String get roleMemberDetail =>
      'Notizen anlegen und die eigenen ändern, jede Notiz ergänzen, Routinen, Erinnerungen und Frösche abhaken und Zeilen von Checklisten und Einkaufslisten hinzufügen und abhaken.';

  @override
  String get shareInvite => 'Einladen';

  @override
  String shareDone(String area, String name) {
    return '$area ist jetzt mit $name geteilt.';
  }

  @override
  String sharedWithYou(String name, String area) {
    return '$name hat $area mit dir geteilt.';
  }

  @override
  String peopleYou(String name) {
    return '$name (du)';
  }

  @override
  String get makeManager => 'Zum Verwalter machen';

  @override
  String get makeMember => 'Zum Mitglied machen';

  @override
  String get removePerson => 'Entfernen';

  @override
  String removePersonQuestion(String name, String area) {
    return '$name aus $area entfernen?';
  }

  @override
  String get removePersonDetail =>
      'Von diesem Bereich geht nichts mehr an sie. Was sie schon hat, bleibt bei ihr.';

  @override
  String get peopleIntro =>
      'Ein Verwalter darf hier alles. Ein Mitglied darf Notizen anlegen und die eigenen ändern, jede Notiz ergänzen, Routinen, Erinnerungen und Frösche abhaken und Zeilen von Checklisten und Einkaufslisten hinzufügen und abhaken.';

  @override
  String get onlyManagers =>
      'Das kann nur ein Verwalter dieses Bereichs ändern.';

  @override
  String get pairedPerson => 'Gerät einer anderen Person';

  @override
  String get sendTitle => 'Diese Notiz senden';

  @override
  String get sendWho => 'Wer bekommt sie?';

  @override
  String get sendAnyone => 'Irgendwer, unverschlüsselt';

  @override
  String sendEncrypted(String name) {
    return '$name, verschlüsselt';
  }

  @override
  String get sendPlainHint =>
      'Nicht verschlüsselt: Wer die Datei bekommt, kann sie lesen. Zum Verschlüsseln teile zuerst einen Bereich mit der Person oder kopple dich mit ihrem Gerät.';

  @override
  String get sendWhat =>
      'Sie enthält den Text, die Abschnitte und die Routinen und Erinnerungen; keine Fotos, Aufnahmen und nicht, wo sie erfasst wurde. Sendest du sie später noch einmal, kommt sie als Aktualisierung an.';

  @override
  String get sendAction => 'Senden';

  @override
  String get sendNoApp => 'Keine App hier kann die Datei annehmen.';

  @override
  String get sentItemTitle => 'An dich gesendet';

  @override
  String sentItemFrom(String name) {
    return 'Von $name';
  }

  @override
  String sentItemVerified(String code) {
    return 'Bestätigt: Code persönlich verglichen. Code $code';
  }

  @override
  String sentItemKnown(String code) {
    return 'Nicht bestätigt: hier bekannt, Code noch nicht verglichen. Code $code';
  }

  @override
  String sentItemUnknown(String code) {
    return 'Nicht bestätigt: Dieses Profil ist hier neu. Code $code';
  }

  @override
  String get sentItemCompare => 'Codes vergleichen';

  @override
  String sentItemCompareHint(String name, String code) {
    return 'Bitte $name persönlich, den Code auf der eigenen Profilseite vorzulesen. Er muss $code lauten.';
  }

  @override
  String get sentItemCodesMatch => 'Codes stimmen überein';

  @override
  String get sentItemCodesDiffer => 'Codes weichen ab';

  @override
  String get sentItemVerifiedOnAccept =>
      'Wird beim Übernehmen als bestätigt vermerkt.';

  @override
  String get sentItemCodesDiffered =>
      'Die Codes weichen ab: Diese Datei kommt vielleicht nicht von der Person, die sie nennt.';

  @override
  String get sentItemEncrypted => 'Sie kam verschlüsselt an dieses Gerät.';

  @override
  String get sentItemPlain =>
      'Sie kam unverschlüsselt: Andere könnten sie unterwegs gelesen haben.';

  @override
  String get sentItemAccept => 'Annehmen';

  @override
  String get sentItemDecline => 'Ablehnen';

  @override
  String get sentItemAccepted => 'In Unsortiert abgelegt, mit ihren Alarmen.';

  @override
  String get sentItemDeclined => 'Abgelehnt: Nichts wurde behalten.';

  @override
  String get sentItemAlready =>
      'Schon aktuell: Diese oder eine neuere Fassung hast du schon angenommen.';

  @override
  String get sentItemUnreadable =>
      'Diese Datei lässt sich nicht lesen: Sie ist beschädigt oder nicht mit dem Schlüssel signiert, den sie nennt.';

  @override
  String get sentItemNotForUs =>
      'Diese Datei ist für jemand anderen verschlüsselt.';

  @override
  String get sendUpdate => 'Eine Aktualisierung senden';

  @override
  String get sendCancel => 'Stattdessen eine Absage senden';

  @override
  String get sendCancelHint =>
      'Dann kann die andere Person sie mit ausgeschalteten Alarmen in den Papierkorb legen.';

  @override
  String get sentItemUpdate =>
      'Eine Aktualisierung einer Notiz, die du schon angenommen hast.';

  @override
  String get sentItemChanges => 'Was sich ändert';

  @override
  String sentItemTextWas(String text) {
    return 'Text bisher: $text';
  }

  @override
  String sentItemTextNow(String text) {
    return 'Neuer Text: $text';
  }

  @override
  String get sentItemTextYours =>
      'Du hast diesen Text selbst geändert; die Aktualisierung ersetzt deine Fassung.';

  @override
  String sentItemSectionAdded(String text) {
    return 'Hinzugefügt: $text';
  }

  @override
  String sentItemRescheduled(String before, String after) {
    return '$before → $after';
  }

  @override
  String sentItemRerung(String schedule) {
    return 'Neues Klingeln: $schedule';
  }

  @override
  String sentItemRoutineAdded(String schedule) {
    return 'Neu: $schedule';
  }

  @override
  String sentItemRoutineRemoved(String schedule) {
    return 'Entfernt: $schedule';
  }

  @override
  String get sentItemMakesChecklist => 'Sie wird zur Checkliste.';

  @override
  String get sentItemMakesShoppingList => 'Sie wird zur Einkaufsliste.';

  @override
  String sentItemLineReappear(String time) {
    return 'Wiederkehr: $time';
  }

  @override
  String get sentItemMakesPlain => 'Sie wird wieder eine einfache Notiz.';

  @override
  String sentItemLineAdded(String text) {
    return 'Neue Zeile: $text';
  }

  @override
  String sentItemLineRenamed(String before, String after) {
    return 'Zeile: $before → $after';
  }

  @override
  String sentItemLineRemoved(String text) {
    return 'Zeile entfernt: $text';
  }

  @override
  String get sentItemNoChanges => 'Nichts hat sich geändert.';

  @override
  String get sentItemRestores =>
      'Sie liegt in deinem Papierkorb; die Aktualisierung holt sie zurück.';

  @override
  String get sentItemKeeps =>
      'Deine eigenen Abschnitte, Routinen und Erinnerungen, Erledigt-Haken, die Wichtigkeit und wo du sie abgelegt hast, bleiben, wie sie sind.';

  @override
  String get sentItemApply => 'Aktualisieren';

  @override
  String get sentItemApplied =>
      'Aktualisiert. Deine eigenen Ergänzungen sind geblieben.';

  @override
  String sentItemCancelled(String text) {
    return 'Abgesagt: $text';
  }

  @override
  String get sentItemCancelDetail =>
      'Annehmen legt sie mit ihren Routinen und Erinnerungen in den Papierkorb, die Alarme aus. Von dort kannst du sie zurückholen.';

  @override
  String get sentItemAcceptCancel => 'In den Papierkorb';

  @override
  String get sentItemTrashed =>
      'In den Papierkorb gelegt, die Alarme aus. Von dort kannst du sie zurückholen.';

  @override
  String get sentItemNothingToCancel =>
      'Nichts abzusagen: Diese Notiz ist nicht unter deinen Notizen oder schon im Papierkorb.';

  @override
  String get sentItemNotFromSender =>
      'Abgewiesen: Diese Datei würde eine Notiz ändern, die dir jemand gesendet hat, ist aber nicht von dieser Person signiert.';

  @override
  String get sentItemClose => 'Schließen';

  @override
  String get backupsTitle => 'Sicherungen';

  @override
  String get backupsSettingsEntry => 'Dieses Gerät sichern';

  @override
  String get backupsSettingsDetail =>
      'Verschlüsselte Dateien mit allem auf diesem Gerät, in einem Ordner deiner Wahl.';

  @override
  String get backupsIntro =>
      'Eine Sicherung ist eine verschlüsselte Datei mit all deinen Bereichen, Notizen, Fotos, Sprachaufnahmen, Routinen und ihrem Verlauf. Nur deine Passphrase oder der Wiederherstellungsschlüssel auf dem Wiederherstellungsblatt öffnet sie. Sie enthält auch die Einstellungen dieses Geräts, die App-Sperre, die Bereichssperren, die gekoppelten Geräte, den gemeinsamen Ordner, den Ordner für Sicherungen und welches Sprachmodell es verwendet, nicht das Modell selbst. Der Alarmton ist nicht darin: Stell ihn nach einer Wiederherstellung neu ein. All deine Geräte teilen sich eine Passphrase und einen Wiederherstellungsschlüssel, und jedes schreibt eigene Sicherungen.';

  @override
  String get backupPassphrase => 'Passphrase';

  @override
  String get backupPassphraseAgain => 'Passphrase wiederholen';

  @override
  String get backupPassphraseHint =>
      'Mindestens 8 Zeichen. Ein kurzer Satz ist leicht zu merken.';

  @override
  String get backupPassphraseShort => 'Bitte mindestens 8 Zeichen.';

  @override
  String get backupPassphraseMismatch => 'Die beiden stimmen nicht überein.';

  @override
  String get backupSetUp => 'Sicherungen einrichten';

  @override
  String get backupSettingUp =>
      'Wird eingerichtet … das dauert ein paar Sekunden.';

  @override
  String get backupSetUpElsewhere =>
      'Schon auf einem deiner anderen Geräte eingerichtet? Synchronisiere mit ihm, dann übernimmt dieses Gerät dieselbe Passphrase und denselben Wiederherstellungsschlüssel.';

  @override
  String get backupSheetTitle => 'Wiederherstellungsblatt';

  @override
  String get backupSheetIntro =>
      'Drucke das Wiederherstellungsblatt aus oder bewahre es sicher auf. Sein Wiederherstellungsschlüssel öffnet die Sicherungen all deiner Geräte, wenn die Passphrase vergessen ist.';

  @override
  String get backupSheetPrint => 'Drucken oder speichern';

  @override
  String get backupSheetShare => 'Teilen';

  @override
  String get backupSheetFailed =>
      'Das Wiederherstellungsblatt konnte nicht erstellt werden. Versuch es noch einmal.';

  @override
  String get backupSheetNoApp =>
      'Keine App hier kann das Wiederherstellungsblatt annehmen.';

  @override
  String get backupFolderTitle => 'Ordner';

  @override
  String get backupFolderNone =>
      'Noch kein Ordner gewählt. Sicherungen kommen in einen Ordner deiner Wahl: auf diesem Gerät, auf einem USB-Stick oder in einer Cloud-App.';

  @override
  String backupFolderChosen(String name) {
    return 'Sicherungen kommen nach $name.';
  }

  @override
  String get backupChooseFolder => 'Ordner wählen';

  @override
  String get backupWeekly => 'Jede Woche sichern';

  @override
  String get backupWeeklyDetail =>
      'Die letzten 4 Sicherungen dieses Geräts bleiben, ältere gehen.';

  @override
  String get backupNow => 'Jetzt sichern';

  @override
  String get backupWorking => 'Wird gesichert …';

  @override
  String backupLast(String when) {
    return 'Letzte Sicherung: $when';
  }

  @override
  String get backupNotYet => 'Noch keine Sicherung.';

  @override
  String backupFailedAt(String when) {
    return 'Die Sicherung vom $when konnte nicht geschrieben werden. Gibt es den Ordner noch?';
  }

  @override
  String get backupDone => 'Sicherung geschrieben.';

  @override
  String get backupFailed =>
      'Die Sicherung konnte nicht geschrieben werden. Gibt es den Ordner noch?';

  @override
  String get restoreOffer => 'Aus einer Sicherung wiederherstellen';

  @override
  String get restoreOfferDetail =>
      'Du kommst von einem anderen Gerät? Hol alles aus einer Sicherungsdatei zurück.';

  @override
  String get restoreIntro =>
      'Wähle die Sicherungsdatei und öffne sie mit deiner Passphrase oder mit dem Wiederherstellungsschlüssel vom Wiederherstellungsblatt. Die Einstellungen, die Sperren, die Ordner und die gekoppelten Geräte kommen mit.';

  @override
  String get restorePick => 'Sicherungsdatei wählen';

  @override
  String get restoreNotABackup =>
      'Diese Datei ist keine Sicherung von Old Brain Fix.';

  @override
  String restoreFile(String when) {
    return 'Sicherung vom $when';
  }

  @override
  String get restoreOr => 'oder';

  @override
  String get restoreCodeLabel => 'Wiederherstellungsschlüssel';

  @override
  String get restoreScan => 'Wiederherstellungsblatt scannen';

  @override
  String get restoreNoCode =>
      'Auf dem Foto wurde kein Wiederherstellungsschlüssel gefunden.';

  @override
  String get restoreInvalidCode =>
      'Das ist kein Wiederherstellungsschlüssel. Vergleich ihn mit dem Wiederherstellungsblatt.';

  @override
  String get restoreStart => 'Wiederherstellen';

  @override
  String get restoreWorking =>
      'Wird wiederhergestellt … das dauert einen Moment.';

  @override
  String get restoreWrong =>
      'Diese Passphrase oder dieser Wiederherstellungsschlüssel öffnet die Sicherung nicht.';

  @override
  String get restoreDamaged =>
      'Die Sicherung ist beschädigt oder unvollständig. Nichts wurde wiederhergestellt; versuch eine ältere.';

  @override
  String get restoreNotEmpty =>
      'Auf diesem Gerät gibt es schon Notizen, deshalb wurde nichts wiederhergestellt.';

  @override
  String get restoreFailed =>
      'Die Sicherung konnte nicht wiederhergestellt werden. Nichts wurde geändert.';

  @override
  String restoreDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Änderungen',
      one: '1 Änderung',
    );
    return 'Wiederhergestellt: $_temp0. Stell die App-Sperre, die Bereichssperren und den Alarmton neu ein, wähl den Ordner für Sicherungen noch einmal und kopple deine anderen Geräte noch einmal.';
  }

  @override
  String restoreDoneComplete(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Änderungen',
      one: '1 Änderung',
    );
    return 'Wiederhergestellt: $_temp0, mit den Einstellungen. Stell den Alarmton neu ein.';
  }

  @override
  String get restoreDoneLocks =>
      'Die App-Sperre und die Bereichssperren kamen mit ihrer PIN zurück.';

  @override
  String get restoreDoneFolders => 'Die Ordner kamen zurück.';

  @override
  String restoreDonePaired(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count gekoppelte Geräte kamen zurück',
      one: '1 gekoppeltes Gerät kam zurück',
    );
    return '$_temp0: Deine anderen Geräte nehmen dieses beim nächsten Synchronisieren an die Stelle des alten.';
  }

  @override
  String get restoreFoldersTitle => 'Ordner noch einmal wählen';

  @override
  String get restoreFoldersText =>
      'Das Handy lässt die App erst in den geteilten Ordner und den Ordner für Sicherungen, wenn du sie hier gewählt hast. Die Auswahl öffnet sich bei jedem Ordner; wähl ihn dort. Ein Ordner, den du abbrichst, wird vergessen und lässt sich später auf seiner Seite wählen.';

  @override
  String get restoreFoldersChoose => 'Ordner wählen';

  @override
  String get restoreFoldersLater => 'Später';

  @override
  String get recoverySheetPdfTitle => 'Old Brain Fix: Wiederherstellungsblatt';

  @override
  String recoverySheetMade(String date) {
    return 'Erstellt am $date';
  }

  @override
  String recoverySheetProfile(String name) {
    return 'Profil: $name';
  }

  @override
  String get recoverySheetPdfIntro =>
      'Dieser Wiederherstellungsschlüssel öffnet die Sicherungen all deiner Geräte, auch wenn die Passphrase vergessen ist. Wer ihn hat, kann sie lesen: Bewahre dieses Blatt sicher auf, in einer Schublade oder einem Passwort-Manager, nie neben den Sicherungen.';

  @override
  String get recoverySheetKey => 'Wiederherstellungsschlüssel';

  @override
  String get recoverySheetStepRestore =>
      'Zum Wiederherstellen installiere Old Brain Fix, wähle auf dem ersten Bildschirm „Aus einer Sicherung wiederherstellen“, nimm die neueste Sicherungsdatei und tippe diesen Schlüssel ein oder scanne den QR-Code.';

  @override
  String get recoverySheetStepSettings =>
      'Eine Sicherungsdatei bringt die Einstellungen, die Sperren, die Ordner und die gekoppelten Geräte zurück. Einige, etwa den Alarmton, stellst du auf dem neuen Gerät neu ein.';

  @override
  String get backupAutoTitle => 'Google-Sicherung';

  @override
  String get backupAutoSwitch =>
      'Die neueste Sicherung auch in meinem Google-Konto aufbewahren';

  @override
  String get backupAutoDetail =>
      'Die Sicherung von Android bewahrt dann die neueste Sicherungsdatei, verschlüsselt wie sie ist, in deinem Google-Konto auf, sonst nichts von der App. Auf einem neuen Handy kommt sie mit deinen Apps zurück, und die App fragt nach der Passphrase oder dem Wiederherstellungsschlüssel.';

  @override
  String get backupAutoTooBig =>
      'Die neueste Sicherung ist größer als die 25 MB, die Android an Google schickt, deshalb bewahrt Google keine auf. Ein Ordner nimmt sie weiter.';

  @override
  String get restoreFoundTitle => 'Eine Sicherung ist zurück';

  @override
  String get restoreFound =>
      'Dieses Handy hat eine Sicherung aus deinem Google-Konto zurückgebracht. Öffne sie mit deiner Passphrase oder mit dem Wiederherstellungsschlüssel vom Wiederherstellungsblatt.';

  @override
  String get restoreFoundSkip => 'Ohne sie anfangen';

  @override
  String get profileTitle => 'Profil';

  @override
  String get profileNoName => 'Ohne Namen';

  @override
  String get profileName => 'Name';

  @override
  String get profileCode => 'Dein Code';

  @override
  String get profilePictureChange => 'Bild ändern';

  @override
  String get profilePictureChoose => 'Bild auswählen';

  @override
  String get profilePictureTake => 'Foto aufnehmen';

  @override
  String get profilePictureInitials => 'Stattdessen Initialen zeigen';

  @override
  String get profilePictureUnreadable => 'Dieses Bild lässt sich nicht lesen.';

  @override
  String get profileCropTitle => 'Ausschnitt wählen';

  @override
  String get profileCropHint =>
      'Ziehe das Quadrat, um es zu verschieben. Der Regler bestimmt seine Größe.';

  @override
  String get profileCropSize => 'Größe des Quadrats';

  @override
  String get profileCropUse => 'Diesen Ausschnitt nehmen';

  @override
  String get profileBackups => 'Sicherungen und Wiederherstellung';

  @override
  String get profileDevices => 'Deine Geräte';

  @override
  String get profileDeviceSettings => 'Einstellungen dieses Geräts';

  @override
  String get profileDeviceSettingsDetail =>
      'Die meisten gelten nur für dieses Gerät; Einfach oder Erweitert und die Papierkorb-Einstellung werden mit deinen eigenen Geräten synchronisiert.';

  @override
  String get profileWhichTitle => 'Welches Profil bist du?';

  @override
  String get profileWhichText =>
      'Beide Geräte hatten ein eigenes Profil. Das gewählte gilt auf allen deinen Geräten.';

  @override
  String get profileWhichThisDevice => 'Auf diesem Gerät';

  @override
  String get profileWhichOtherDevice => 'Auf dem anderen Gerät';

  @override
  String get profileWhichPick => 'Das bin ich';

  @override
  String get profileWhichLater => 'Später';

  @override
  String get profileWhichWaiting =>
      'Deine Geräte haben zwei Profile. Wähle deines.';

  @override
  String inviteConfirmTitle(String area) {
    return '$area mit dieser Person teilen?';
  }

  @override
  String get inviteConfirmText =>
      'Vergleiche den Code mit dem auf ihrer Profilseite. Erst danach wird etwas geteilt.';

  @override
  String get inviteConfirmShare => 'Teilen';

  @override
  String get profileTheirCode => 'Ihr Code';

  @override
  String authorPicture(String name) {
    return 'Geschrieben von $name';
  }

  @override
  String get shareCancelled => 'Es wurde nichts geteilt.';

  @override
  String get personVerified => 'Bestätigt: Code persönlich verglichen.';

  @override
  String get personNotVerified =>
      'Nicht bestätigt: Vergleiche die Codes persönlich, um sicherzugehen.';

  @override
  String get personCodesDiffered =>
      'Die Codes unterscheiden sich: Dieses Profil gehört vielleicht nicht der Person, die es nennt.';

  @override
  String get personForMe => 'Name und Bild für mich';

  @override
  String get personForMeDetail =>
      'Nur du siehst sie, auf deinen eigenen Geräten. Name und Bild der Person bleiben, wie sie sind.';

  @override
  String get personForMeName => 'Name für mich';

  @override
  String get personForMePicture => 'Bild für mich ändern';

  @override
  String get personTheirPicture => 'Ihr eigenes Bild verwenden';

  @override
  String get profilePeopleEmpty =>
      'Noch niemand. Hier erscheinen die Menschen, die du über ihre Profilkarte hinzufügst, mit denen du einen Bereich teilst oder deren gesendete Notizen du annimmst.';

  @override
  String get personFilter => 'Notizen zeigen von…';

  @override
  String get personFilterMe => 'Mir';

  @override
  String get personFilterEveryone => 'Allen';

  @override
  String get personFilterShowing => 'Nur Notizen von';

  @override
  String get madeHiddenByFilter => 'Angelegt, vom Filter ausgeblendet';

  @override
  String get showHidden => 'Zeigen';

  @override
  String get personTheirNotes => 'Notizen dieser Person';

  @override
  String get crashTitle => 'Das hätte nicht passieren dürfen';

  @override
  String get crashBody =>
      'Old Brain Fix ist auf einen unerwarteten Fehler gestoßen. Deine gespeicherten Notizen sind sicher. Starte die App neu, und wenn es wieder passiert, schick den Bericht, damit es behoben werden kann.';

  @override
  String get crashRestart => 'App neu starten';

  @override
  String get crashSendReport => 'Bericht an den Entwickler senden';

  @override
  String get crashLastRunBody =>
      'Old Brain Fix wurde beim letzten Mal unerwartet beendet. Tippe für Details.';

  @override
  String get crashLastRunTitle => 'Old Brain Fix wurde unerwartet beendet';

  @override
  String get crashLastRunErrorCause =>
      'Der letzte Lauf endete mit einem Fehler oder wurde vom System beendet; der Text unten sagt, wie.';

  @override
  String get crashLastRunKilledCause =>
      'Der letzte Lauf wurde auf dem Bildschirm beendet, ohne einen Fehler zu hinterlassen, wahrscheinlich weil dem Telefon der Speicher knapp wurde.';

  @override
  String get crashLastRunFix =>
      'Deine gespeicherten Notizen sind sicher. „Melden“ schickt diesen Text per Mail an den Entwickler; „Schließen“ schickt nichts.';

  @override
  String get sendToPerson => 'An eine Person senden';

  @override
  String get addToCalendar => 'In den Kalender';

  @override
  String get deleteNoteQuestion => 'Diese Notiz in den Papierkorb verschieben?';

  @override
  String get deleteNoteDetail => 'Sie bleibt 30 Tage im Papierkorb.';

  @override
  String deleteNoteLinkedQuestion(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Diese Notiz und ihre $count Routinen und Erinnerungen in den Papierkorb verschieben?',
      one: 'Diese Notiz und ihre 1 Routine in den Papierkorb verschieben?',
    );
    return '$_temp0';
  }

  @override
  String get deleteNoteReminderQuestion =>
      'Diese Notiz und ihre 1 Erinnerung in den Papierkorb verschieben?';

  @override
  String get removeRecording => 'Aufnahme entfernen';

  @override
  String get removePhotoKeepText => 'Foto entfernen';

  @override
  String get removeRecordingQuestion => 'Diese Aufnahme entfernen?';

  @override
  String get removePhotoQuestion => 'Dieses Foto entfernen?';

  @override
  String get removeAttachmentDetail =>
      'Die Datei verschwindet von all deinen Geräten und bei allen, mit denen du den Bereich der Notiz teilst. Der Text bleibt in der Notiz.';

  @override
  String get removeRecordingDetail =>
      'Die Aufnahme verschwindet von all deinen Geräten und bei allen, mit denen du den Bereich der Notiz teilst.';

  @override
  String get remove => 'Entfernen';

  @override
  String removeCapturedLabel(String detail) {
    String _temp0 = intl.Intl.selectLogic(detail, {
      'place': 'Den Ort entfernen',
      'event': 'Die Kalendertermine entfernen',
      'device': 'Die Bluetooth-Geräte entfernen',
      'other': 'Die App entfernen',
    });
    return '$_temp0';
  }

  @override
  String removeCapturedQuestion(String detail) {
    String _temp0 = intl.Intl.selectLogic(detail, {
      'place': 'Den Ort von dieser Notiz entfernen?',
      'event': 'Die Kalendertermine von dieser Notiz entfernen?',
      'device': 'Die Bluetooth-Geräte von dieser Notiz entfernen?',
      'other': 'Die App von dieser Notiz entfernen?',
    });
    return '$_temp0';
  }

  @override
  String removeCapturedSectionQuestion(String detail) {
    String _temp0 = intl.Intl.selectLogic(detail, {
      'place': 'Den Ort von diesem Abschnitt entfernen?',
      'event': 'Die Kalendertermine von diesem Abschnitt entfernen?',
      'device': 'Die Bluetooth-Geräte von diesem Abschnitt entfernen?',
      'other': 'Die App von diesem Abschnitt entfernen?',
    });
    return '$_temp0';
  }

  @override
  String get removeCapturedDetail =>
      'Die Angabe verschwindet von all deinen Geräten und bei allen, mit denen du den Bereich der Notiz teilst. Die Zeit der Erfassung bleibt.';

  @override
  String get removeCapturedFailed =>
      'Eine erfasste Angabe konnte nicht entfernt werden.';

  @override
  String get removeCapturedFailedTitle => 'Nicht entfernt';

  @override
  String get removeCapturedFailedCause =>
      'Dieses Gerät darf diese Notiz nicht mehr ändern, etwa weil sich eine Rolle in ihrem Bereich geändert hat.';

  @override
  String get removeCapturedFailedFix =>
      'Die Angabe bleibt an der Notiz. Ein Verwalter des Bereichs kann sie entfernen.';

  @override
  String get transcribeAgain => 'Erneut transkribieren';

  @override
  String get readTextAgain => 'Text erneut lesen';

  @override
  String get removePhotoTextQuestion => 'Diesen Fototext entfernen?';

  @override
  String get removeGeneratedTextDetail =>
      'Die Suche findet den Text auf keinem deiner Geräte mehr. Die Datei bleibt, und der Text lässt sich daraus neu erkennen.';

  @override
  String get transcribeAgainFailed =>
      'Eine Aufnahme konnte nicht transkribiert werden.';

  @override
  String get transcribeAgainFailedTitle => 'Aufnahme nicht transkribiert';

  @override
  String get transcribeAgainFailedCause =>
      'Whisper hat aus dieser Aufnahme keinen Text gemacht.';

  @override
  String get readTextAgainFailed =>
      'Der Text in einem Foto konnte nicht gelesen werden.';

  @override
  String get readTextAgainFailedTitle => 'Foto nicht gelesen';

  @override
  String get readTextAgainFailedCause =>
      'Die Texterkennung konnte dieses Foto nicht lesen.';

  @override
  String get generatedTextAgainFix =>
      'Die Datei bleibt in der Notiz; versuche es später noch einmal.';

  @override
  String get playbackSpeed => 'Wiedergabegeschwindigkeit';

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
    return 'Wiedergabegeschwindigkeit $speed-fach';
  }

  @override
  String get close => 'Schließen';

  @override
  String get report => 'Melden';

  @override
  String sharedRecordingFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Geteilte Aufnahmen können nicht transkribiert werden.',
      one: 'Eine geteilte Aufnahme kann nicht transkribiert werden.',
    );
    return '$_temp0';
  }

  @override
  String get sharedRecordingFailedTitle => 'Aufnahme nicht transkribiert';

  @override
  String get sharedRecordingUnreadable =>
      'In der geteilten Datei ist kein Ton zu finden: Sie ist keine Tondatei oder beschädigt.';

  @override
  String get sharedRecordingUnsupported =>
      'Dieses Telefon kann das Format der geteilten Datei nicht lesen.';

  @override
  String get sharedRecordingFix =>
      'Die Datei bleibt unverändert in der Notiz; schreib selbst in die Notiz, was sie sagt, oder teile sie noch einmal als m4a oder mp3.';

  @override
  String get personBlock => 'Blockieren';

  @override
  String get personUnblock => 'Blockierung aufheben';

  @override
  String get personBlocked =>
      'Blockiert: Nichts, was diese Person schreibt, wird behalten oder gezeigt, nur ihre Erledigt-Haken.';

  @override
  String personBlockQuestion(String name) {
    return '$name blockieren?';
  }

  @override
  String personBlockDetail(String name) {
    return 'Alles, was $name geschrieben hat, wird außer den Erledigt-Haken von deinen Geräten gelöscht, und nichts Neues dieser Person wird behalten. Ein geteilter Ordner kann noch verschlüsselte Dateien dieser Person enthalten, die die App nie öffnet; verlässt du den Ordner, sind sie fort.';
  }

  @override
  String personBlockLeaveDetail(String name, String areas) {
    return 'Alles, was $name geschrieben hat, wird außer den Erledigt-Haken von deinen Geräten gelöscht, und du verlässt, was diese Person verwaltet: $areas. Ein geteilter Ordner kann noch verschlüsselte Dateien dieser Person enthalten, die die App nie öffnet; verlässt du den Ordner, sind sie fort.';
  }

  @override
  String get personBlockLeave => 'Blockieren und verlassen';

  @override
  String personUnblockQuestion(String name) {
    return 'Blockierung von $name aufheben?';
  }

  @override
  String get personUnblockDetail =>
      'Was diese Person geschrieben hat, kommt mit der nächsten Synchronisierung mit einem Gerät zurück, das es noch hat.';

  @override
  String get peopleBlocked => 'Blockiert';

  @override
  String get sentItemBlock => 'Ablehnen und blockieren';

  @override
  String get sentItemBlocked =>
      'Abgelehnt und blockiert: Nichts wurde behalten.';

  @override
  String get sentItemFromBlocked =>
      'Diese Datei kommt von einer Person, die du blockiert hast.';

  @override
  String get sentItemStranger =>
      'Eine unbekannte Person: nicht unter „Menschen“.';

  @override
  String get sentItemHidden =>
      'Was sie gesendet hat, bleibt verborgen, bis du auf „Zeigen“ tippst.';

  @override
  String get sentItemShow => 'Zeigen';

  @override
  String get sentItemGone =>
      'Diese gesendete Notiz wartet nicht mehr: Sie wurde angenommen oder abgelehnt.';

  @override
  String sentItemsWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count gesendete Notizen warten',
      one: '1 gesendete Notiz wartet',
    );
    return '$_temp0';
  }

  @override
  String get sentItemsWaitingTitle => 'Wartende gesendete Notizen';

  @override
  String get sentItemsNoneWaiting => 'Keine gesendeten Notizen warten.';

  @override
  String get profileCardSend => 'Mein Profil senden';

  @override
  String get profileCardSendDetail =>
      'Als kleine Datei, über einen beliebigen Messenger.';

  @override
  String get profileCardShowQr => 'Meinen QR-Code zeigen';

  @override
  String get profileCardShowQrDetail => 'Zum Scannen für jemanden neben dir.';

  @override
  String get profileExchangeInPerson => 'Persönlich austauschen';

  @override
  String get profileExchangeInPersonDetail =>
      'Dein QR-Code und die Kamera, für jemanden neben dir.';

  @override
  String get profileCardNotYet =>
      'Synchronisiere zuerst mit deinem anderen Gerät und versuche es dann noch einmal.';

  @override
  String get profileCardNoApp => 'Keine App hier kann die Datei annehmen.';

  @override
  String get profileQrTitle => 'Mein Profil als QR-Code';

  @override
  String get profileQrHint =>
      'Die andere Person scannt ihn in Old Brain Fix unter Profil, Person hinzufügen. Vor Ort gescannt, bist du für sie sofort bestätigt.';

  @override
  String get profileQrTooLong =>
      'Dein Profil hat zu viele Geräte für einen QR-Code. Schick es stattdessen als Link.';

  @override
  String get personAdd => 'Person hinzufügen';

  @override
  String get personAddDetail =>
      'Über einen QR-Code in einem Bild oder ihren Link.';

  @override
  String get personAddIntro =>
      'Bitte die Person, dir ihr Profil über einen Messenger zu schicken; die Datei öffnet sich in Old Brain Fix. Ein QR-Code in einem Bild oder ein eingefügter Link fügt sie auch hier hinzu. Ist sie neben dir, nimm „Persönlich austauschen“.';

  @override
  String get personAddScan => 'QR-Code der Person scannen';

  @override
  String get personAddPicture => 'QR-Code aus einem Bild';

  @override
  String get personAddLink => 'Profil-Link der Person';

  @override
  String get personAddOpen => 'Hinzufügen';

  @override
  String get cardNoQr => 'Im Bild ist kein QR-Code zu finden.';

  @override
  String get cardUnreadable =>
      'Das ist keine Profilkarte, oder sie wurde unterwegs verändert. Lass dir den Link noch einmal schicken.';

  @override
  String get cardOwn => 'Das ist deine eigene Profilkarte.';

  @override
  String get cardBlocked =>
      'Diese Karte ist von einer Person, die du blockiert hast.';

  @override
  String get cardRefused =>
      'Diese Karte nennt eine Person unter „Menschen“, stammt aber nicht von ihr.';

  @override
  String get personSendBack => 'Deins zurückschicken';

  @override
  String personSendBackDetail(String name) {
    return 'Damit $name dich auch hinzufügen kann.';
  }

  @override
  String get shareAfarHeading => 'Jemand, der nicht in der Nähe ist';

  @override
  String get shareAfarIntro =>
      'Teile ihn mit einer Person unter „Menschen“. Sie bekommt eine Datei über einen beliebigen Messenger und nimmt sie an oder lehnt sie ab.';

  @override
  String get shareAfarPick => 'Teilen mit…';

  @override
  String get shareAfarNobody =>
      'Noch kann niemand unter „Menschen“ ihn bekommen. Füge die Person zuerst über ihre Profilkarte hinzu.';

  @override
  String shareWithTitle(String area) {
    return '$area teilen mit…';
  }

  @override
  String get shareNotVerified => 'Nicht bestätigt';

  @override
  String transportTitle(String name) {
    return 'Wie kommen Änderungen zu $name?';
  }

  @override
  String get transportFolder =>
      'Ein gemeinsamer Ordner, den ihr beide erreicht';

  @override
  String get transportFolderDetail =>
      'Nextcloud, Syncthing oder ein USB-Ordner; Änderungen kommen von selbst an.';

  @override
  String get transportBundle => 'Dateien über einen Messenger';

  @override
  String get transportBundleDetail =>
      'Du schickst Änderungen als Datei von ihrer Profilseite aus.';

  @override
  String get shareAfarFailed => 'Der Bereich konnte nicht geteilt werden.';

  @override
  String get tickFailed => 'Ein Abhaken konnte nicht gespeichert werden.';

  @override
  String get tickFailedTitle => 'Abhaken nicht gespeichert';

  @override
  String get tickRefusedCause =>
      'Eine Synchronisierung hat das Kästchen oder die Rolle dieses Geräts im geteilten Bereich entfernt, während das Abhaken wartete.';

  @override
  String get tickRefusedFix =>
      'Sieh dir die Notiz noch einmal an und hake erneut ab, oder bitte einen Verwalter des Bereichs um eine Rolle.';

  @override
  String get tickStorageCause =>
      'Dieses Gerät konnte nicht in seinen Speicher schreiben.';

  @override
  String get tickStorageFix =>
      'Gib etwas Speicher frei und hake dann erneut ab.';

  @override
  String get areaOfferNotForUs =>
      'Dieser geteilte Bereich ist für eine andere Person oder ein anderes deiner Geräte.';

  @override
  String get areaOfferFromBlocked =>
      'Dieser geteilte Bereich kommt von einer Person, die du blockiert hast.';

  @override
  String get areaOfferRefused =>
      'Dieser Bereich gehört auf diesem Gerät schon dir.';

  @override
  String get notAnAreaOffer =>
      'Diese Datei enthält keinen geteilten Bereich, den diese App lesen kann.';

  @override
  String get areaOfferWaits => 'Ein geteilter Bereich wartet in der Agenda.';

  @override
  String get areaOfferTitle => 'Geteilter Bereich';

  @override
  String areaOfferText(String name, String area, String role) {
    return '$name teilt $area mit dir als $role';
  }

  @override
  String get areaOfferNoName => 'einen Bereich';

  @override
  String get areaOfferByFolder =>
      'Änderungen kommen über einen gemeinsamen Ordner, den ihr beide erreicht.';

  @override
  String get areaOfferByBundle =>
      'Änderungen kommen als Dateien über einen Messenger.';

  @override
  String get areaOfferKeepsNothing =>
      'Vom Bereich wird nichts behalten, bevor du annimmst.';

  @override
  String get areaOfferAccepted => 'Geteilten Bereich angenommen.';

  @override
  String get areaOfferGone =>
      'Dieser geteilte Bereich wartet nicht mehr: Er wurde angenommen oder abgelehnt.';

  @override
  String get areaOfferFolderQuestion => 'Den gemeinsamen Ordner wählen?';

  @override
  String areaOfferFolderDetail(String area) {
    return 'Änderungen an $area kommen über einen Ordner, den ihr beide erreicht. Wähle ihn jetzt oder später unter „Synchronisieren“.';
  }

  @override
  String get areaOfferFolderLater => 'Später';

  @override
  String areaOffersWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count geteilte Bereiche warten',
      one: '1 geteilter Bereich wartet',
    );
    return '$_temp0';
  }

  @override
  String get areaOffersWaitingTitle => 'Wartende geteilte Bereiche';

  @override
  String get areaOffersNoneWaiting => 'Keine geteilten Bereiche warten.';

  @override
  String personSendChanges(String name) {
    return 'Änderungen an $name schicken';
  }

  @override
  String get personSendChangesDetail =>
      'Als Datei über einen beliebigen Messenger.';

  @override
  String changesNudgeTitle(String names) {
    return 'Änderungen für $names';
  }

  @override
  String get changesNudgeBody => 'Tippe, um sie zu schicken.';

  @override
  String get changesNudgePublic =>
      'Änderungen warten darauf, geschickt zu werden';

  @override
  String namesAnd(String first, String last) {
    return '$first und $last';
  }

  @override
  String get frog => 'Frosch';

  @override
  String get eatAFrog => 'Iss einen Frosch';

  @override
  String get anotherFrog => 'Einen anderen';

  @override
  String get frogsTitle => 'Frösche';

  @override
  String get frogsDone => 'Erledigt';

  @override
  String frogDoneOn(String date) {
    return 'Erledigt am $date';
  }

  @override
  String get frogsEmpty =>
      'Keine offenen Frösche. „Routine, Erinnerung, Frosch oder Einheit“ auf der Karte einer Notiz macht einen.';

  @override
  String get maskedFrog => 'Privater Frosch';

  @override
  String get deleteFrogQuestion =>
      'Diesen Frosch in den Papierkorb verschieben? Seine Notiz bleibt.';

  @override
  String get frogOpen => 'Offen';

  @override
  String get frogEatenToday => 'Heute gegessen';

  @override
  String get frogEatenYesterday => 'Gestern gegessen';

  @override
  String get frogEatNow => 'Jetzt essen';

  @override
  String get frogRemove => 'Frosch entfernen';

  @override
  String get makeTally => 'Zur Strichliste machen';

  @override
  String get addTallyEntry => 'Eintrag hinzufügen';

  @override
  String get addToHomeScreen => 'Zum Startbildschirm hinzufügen';

  @override
  String get addToHomeScreenIphone => 'Zum App-Symbol hinzufügen';

  @override
  String get tallyShortcutNotTaken =>
      'Dieser Startbildschirm nimmt keine Verknüpfungen an.';

  @override
  String tallyShortcutOnIcon(String name) {
    return '$name steht im Menü des App-Symbols: das Symbol auf dem Home-Bildschirm gedrückt halten.';
  }

  @override
  String get tallyShortcutGone => 'Diese Strichliste gibt es nicht mehr.';

  @override
  String get makeChecklist => 'Zur Checkliste machen';

  @override
  String get checklistToPlain => 'Wieder eine einfache Notiz';

  @override
  String get checklistUncheckAll => 'Alle Haken entfernen';

  @override
  String get checklistHeading => 'Checkliste';

  @override
  String checklistOpenCount(int open, int count) {
    return '$open von $count offen';
  }

  @override
  String shoppingStruckCount(int count) {
    return '$count durchgestrichen';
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
      other: 'Zuletzt: vor $days Tagen',
      one: 'Zuletzt: gestern',
      zero: 'Zuletzt: heute',
    );
    return '$_temp0';
  }

  @override
  String get tallyCheckNever => 'Noch nicht';

  @override
  String tallyCheckCounts(int week, int month, int year) {
    return 'Diese Woche $week · diesen Monat $month · dieses Jahr $year';
  }

  @override
  String tallyCheckDayTicked(String day) {
    return '$day: angehakt';
  }

  @override
  String tallyCheckDayNotTicked(String day) {
    return '$day: nicht angehakt';
  }

  @override
  String get tallyMetWith => 'Treffen mit jemandem …';

  @override
  String get tallyMetWithTitle => 'Wen hast du getroffen?';

  @override
  String get tallyMetWithPrefix => 'Treffen mit';

  @override
  String get tallyMetField => 'Getroffen';

  @override
  String get tallyMetWithHint => 'Name, oder unten eine Person wählen';

  @override
  String get tallyMetWithNewPerson => 'Neue Person';

  @override
  String sessionCardNext(String when) {
    return 'Als Nächstes: $when';
  }

  @override
  String sessionCardWeek(int done, int skipped) {
    return 'diese Woche $done erledigt / $skipped ausgelassen';
  }

  @override
  String get sessionHistory => 'Letzte 4 Wochen';

  @override
  String sessionHistoryWeek(String day, int done, int skipped) {
    return 'Woche ab $day: $done erledigt / $skipped ausgelassen';
  }

  @override
  String get sessionRuns => 'Bisherige Läufe';

  @override
  String get sessionRunsNone => 'Noch keine bisherigen Läufe.';

  @override
  String sessionRunDone(String name) {
    return '$name: erledigt';
  }

  @override
  String sessionRunNotDone(String name) {
    return '$name: nicht erledigt';
  }

  @override
  String sessionOlderRuns(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ältere Läufe auf der Seite der Einheit',
      one: '1 älterer Lauf auf der Seite der Einheit',
    );
    return '$_temp0';
  }

  @override
  String get checklistRenameTitle => 'Zeile umbenennen';

  @override
  String get checklistMoveUp => 'Nach oben';

  @override
  String get checklistMoveDown => 'Nach unten';

  @override
  String get checklistIndent => 'Unter die Zeile darüber';

  @override
  String get checklistOutdent => 'Zurück auf die oberste Ebene';

  @override
  String get checklistDeleteQuestion => 'Diese Zeile löschen?';

  @override
  String get makeShoppingList => 'Zur Einkaufsliste machen';

  @override
  String get shoppingHeading => 'Einkaufsliste';

  @override
  String shoppingOpenCount(int count) {
    return '$count offen';
  }

  @override
  String shoppingBackDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'in $count Tagen',
      one: 'morgen',
    );
    return '$_temp0';
  }

  @override
  String shoppingBackWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'in $count Wochen',
      one: 'in 1 Woche',
    );
    return '$_temp0';
  }

  @override
  String shoppingBackMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'in $count Monaten',
      one: 'in 1 Monat',
    );
    return '$_temp0';
  }

  @override
  String shoppingBackYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'in $count Jahren',
      one: 'in 1 Jahr',
    );
    return '$_temp0';
  }

  @override
  String get shoppingReappear => 'Wiederkehr';

  @override
  String get shoppingOnce => 'Einmal';

  @override
  String shoppingWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Wochen',
      one: '1 Woche',
    );
    return '$_temp0';
  }

  @override
  String get shoppingReappearManual => 'Manuell';

  @override
  String get shoppingReappearAfter => 'Nach';

  @override
  String get shoppingNewLinesReappear => 'Wiederkehr für neue Zeilen';

  @override
  String get shoppingSelectLines => 'Zeilen auswählen';

  @override
  String shoppingSelectLine(String line) {
    return '$line auswählen';
  }

  @override
  String get sectionMore => 'Mehr zu diesem Abschnitt';

  @override
  String get sectionUndoMerge => 'Zusammenführen aufheben';

  @override
  String get undoSectionDeleted => 'Der Abschnitt wurde gelöscht';

  @override
  String get undoSectionUnmerged => 'Das Zusammenführen wurde aufgehoben';

  @override
  String trashedSectionOf(String note) {
    return 'Abschnitt von $note';
  }

  @override
  String get trashedSectionsHeading => 'Abschnitte';

  @override
  String get spotEditorSectionMore =>
      'Das ⋮ eines Abschnitts löscht ihn oder hebt sein Zusammenführen auf.';

  @override
  String shoppingDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Tage',
      one: '1 Tag',
    );
    return '$_temp0';
  }

  @override
  String shoppingMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Monate',
      one: '1 Monat',
    );
    return '$_temp0';
  }

  @override
  String shoppingYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Jahre',
      one: '1 Jahr',
    );
    return '$_temp0';
  }

  @override
  String shoppingShortDays(int count) {
    return '${count}T';
  }

  @override
  String shoppingShortWeeks(int count) {
    return '${count}W';
  }

  @override
  String shoppingShortMonths(int count) {
    return '${count}M';
  }

  @override
  String shoppingShortYears(int count) {
    return '${count}J';
  }

  @override
  String get shoppingDeleteForGood => 'Löschen';

  @override
  String get tallyHeading => 'Strichliste';

  @override
  String get tallyNewField => 'Neues Feld';

  @override
  String get tallyField => 'Feld';

  @override
  String get tallyFieldName => 'Name';

  @override
  String get tallyFieldNameHint => 'z. B. Liegestütze, Gelesene Seiten';

  @override
  String get tallyFieldNameMissing => 'Gib dem Feld einen Namen.';

  @override
  String get tallyUnit => 'Maßeinheit';

  @override
  String get tallyUnitTyped => 'Andere Maßeinheit';

  @override
  String get tallyUnitFixed =>
      'Einträge haben Werte für dieses Feld, daher bleibt die Art seiner Maßeinheit.';

  @override
  String get tallyUnitHint => 'z. B. kg, min, Seiten';

  @override
  String get tallyUnitHelper =>
      'Tippe auf einen Vorschlag für eine bekannte Maßeinheit; alles andere bleibt, wie getippt.';

  @override
  String get unitNamesKg => 'Kilogramm, Kilo';

  @override
  String get unitNamesG => 'Gramm';

  @override
  String get unitNamesKm => 'Kilometer';

  @override
  String get unitNamesM => 'Meter';

  @override
  String get unitNamesCm => 'Zentimeter';

  @override
  String get unitNamesKmh => 'Kilometer pro Stunde, Stundenkilometer, kmh';

  @override
  String get unitNamesCelsius => 'Grad Celsius, Celsius';

  @override
  String get unitNamesDegree => 'Grad';

  @override
  String get unitNamesHour => 'Stunde, Stunden, Std';

  @override
  String get unitNamesMinute => 'Minute, Minuten';

  @override
  String get unitNamesSecond => 'Sekunde, Sekunden, Sek';

  @override
  String get unitNamesPound => 'Pfund';

  @override
  String get unitNamesOunce => 'Unze, Unzen';

  @override
  String get unitNamesMile => 'Meile, Meilen';

  @override
  String get unitNamesFoot => 'Fuß, Fuss';

  @override
  String get unitNamesInch => 'Zoll';

  @override
  String get unitNamesMph => 'Meilen pro Stunde';

  @override
  String get unitNamesFahrenheit => 'Grad Fahrenheit, Fahrenheit';

  @override
  String get unitKindMass => 'Masse';

  @override
  String get unitKindDistance => 'Strecke';

  @override
  String get unitKindSpeed => 'Geschwindigkeit';

  @override
  String get unitKindTemperature => 'Temperatur';

  @override
  String get unitKindAngle => 'Winkel';

  @override
  String get unitKindTime => 'Zeit';

  @override
  String get tallyTarget => 'Ziel (optional)';

  @override
  String get tallyTargetHint =>
      'Je Balken des Diagramms, in jedem neuen Eintrag vorausgefüllt';

  @override
  String get tallyNotANumber => 'Keine Zahl. Tippe sie wie 12, 2,5 oder 1:30.';

  @override
  String get tallyRule => 'Mehrere Sätze oder Einträge in einem Balken zählen';

  @override
  String get tallyRuleSum => 'Ihre Summe';

  @override
  String get tallyRuleMax => 'Den größten Wert';

  @override
  String get tallyHideField => 'Feld ausblenden';

  @override
  String get tallyHideFieldDetail =>
      'Seine Werte bleiben gespeichert und kommen zurück, wenn es wieder gezeigt wird.';

  @override
  String get tallyShowField => 'Feld wieder zeigen';

  @override
  String get tallyFieldHidden => 'Ausgeblendet';

  @override
  String get tallyAddField => 'Feld hinzufügen';

  @override
  String get tallyFieldsMissing => 'Gib mindestens einem Feld einen Namen.';

  @override
  String get tallyRuleSumShort => 'Summe';

  @override
  String get tallyRuleMaxShort => 'Größter Wert';

  @override
  String get tallyNoUnit => 'Keine Einheit';

  @override
  String get tallyTargetBadge => 'Ziel';

  @override
  String get tallyNoTarget => 'Kein Ziel';

  @override
  String get tallyCountsInSets => 'Zählt in Sätzen';

  @override
  String get tallySets => 'Sätze';

  @override
  String get tallySetsDetail =>
      'Mit wie vielen Sätzen ein neuer Eintrag beginnt, 1 für keine. Jeder Satz wiederholt die Felder, etwa dreimal 60 kg × 10, und Satz hinzufügen fügt weitere hinzu. Jedes Feld fasst die Sätze eines Eintrags nach seiner Regel zusammen: Wiederholungen als Summe, ein Gewicht als das größte.';

  @override
  String tallySetsTimes(int count) {
    return '×$count';
  }

  @override
  String tallyEntrySets(int held, int target) {
    return '$held/$target Sätze';
  }

  @override
  String get tallyAddSet => 'Satz hinzufügen';

  @override
  String tallySet(int number) {
    return 'Satz $number';
  }

  @override
  String tallyRemoveSet(int number) {
    return 'Satz $number entfernen';
  }

  @override
  String get tallyFieldKind => 'Art des Feldes';

  @override
  String get tallyFieldKindNumber => 'Zahl';

  @override
  String get tallyFieldKindCheck => 'Abhakfeld';

  @override
  String get tallyFieldKindCheckDetail =>
      'Ein Kästchen in jedem Eintrag. Ein Haken zählt als 1, so zeigt ein Balken, wie oft es getan wurde. Seine Art bleibt, sobald es hinzugefügt ist.';

  @override
  String get tallySetCounter => 'Zählt die Sätze älterer Einträge';

  @override
  String get tallyBarHint => 'Das Ziel zählt je Balken.';

  @override
  String get tallyFields => 'Felder';

  @override
  String get tallyNewEntry => 'Neuer Eintrag';

  @override
  String get tallyEntry => 'Eintrag';

  @override
  String get tallyEntryDate => 'Datum';

  @override
  String get tallyEntryLine => 'Textzeile';

  @override
  String get tallyEntryEmpty => 'Gib einen Wert oder eine Textzeile ein.';

  @override
  String get tallyPeriod => 'Ein Balken pro';

  @override
  String get tallyPeriodDay => 'Tag';

  @override
  String get tallyPeriodWeek => 'Woche';

  @override
  String get tallyPeriodMonth => 'Monat';

  @override
  String get tallyPeriodYear => 'Jahr';

  @override
  String get tallyShowEntries => 'Einträge zeigen';

  @override
  String get tallyEntriesMine => 'Meine';

  @override
  String get tallyEntriesEveryone => 'Alle';

  @override
  String get tallyEntries => 'Einträge';

  @override
  String get tallyNoEntries => 'Noch keine Einträge.';

  @override
  String get tallyChartEmpty => 'Noch keine Werte.';

  @override
  String tallyChartRange(String from, String to) {
    return '$from bis $to';
  }

  @override
  String tallyChartHighest(String value) {
    return 'Höchster Balken: $value';
  }

  @override
  String tallyChartLabel(String field, int bars) {
    return 'Diagramm von $field, $bars Balken';
  }

  @override
  String tallyOlderEntries(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ältere Einträge',
      one: '1 älterer Eintrag',
    );
    return '$_temp0';
  }

  @override
  String get tallyRemovedEntries => 'Entfernte Einträge';

  @override
  String get deleteEntryQuestion =>
      'Diesen Eintrag löschen? Er lässt sich unter „Entfernte Einträge“ wiederherstellen.';

  @override
  String get edit => 'Bearbeiten';

  @override
  String get settingsUnits => 'Maßeinheiten';

  @override
  String get settingsUnitsDetail =>
      'Wie Strichlisten bekannte Maßeinheiten zeigen. Gespeichert werden die Werte immer metrisch.';

  @override
  String unitSystemRegion(String system) {
    return 'Wie die Region des Telefons: $system';
  }

  @override
  String get unitSystemMetric => 'Metrisch (kg, km, °C)';

  @override
  String get unitSystemImperial => 'Angloamerikanisch (lb, mi, °F)';

  @override
  String get unitSystemMetricName => 'metrisch';

  @override
  String get unitSystemImperialName => 'angloamerikanisch';

  @override
  String get session => 'Einheit';

  @override
  String get newSession => 'Neue Einheit';

  @override
  String get sessionPool => 'Vorrat';

  @override
  String get sessionPoolExplain => 'Die Strichlisten, aus denen sie auswählt.';

  @override
  String get sessionPoolOrder =>
      'Reihum geht sie von oben nach unten durch; zum Ändern der Reihenfolge an einem Griff ziehen.';

  @override
  String get sessionPoolNone =>
      'Noch keine Strichlisten. „Zur Strichliste machen“ im ⋮ einer Notiz macht eine.';

  @override
  String get sessionPoolMissing => 'Wähle mindestens eine Strichliste.';

  @override
  String sessionPoolHidden(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count weitere angehakt, vom Filter ausgeblendet',
      one: '1 weitere angehakt, vom Filter ausgeblendet',
    );
    return '$_temp0';
  }

  @override
  String get sessionSchedule => 'Zeitplan';

  @override
  String sessionMove(String name) {
    return '$name verschieben';
  }

  @override
  String get sessionCount => 'Wie viele sie jedes Mal auswählt';

  @override
  String get sessionWeekdayCounts => 'Anzahl je Wochentag';

  @override
  String sessionWeekdayCountsSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Wochentage mit eigener Anzahl',
      one: '1 Wochentag mit eigener Anzahl',
      zero: 'Jeden Tag gleich',
    );
    return '$_temp0';
  }

  @override
  String get sessionWeekdayCountsExplain =>
      'Ein Wochentag ohne eigene Anzahl wählt so viele wie jeder Tag.';

  @override
  String get sessionWeekdayCountHint => 'Wie jeden Tag';

  @override
  String get sessionRule => 'Wie sie auswählt';

  @override
  String get sessionRuleRandom => 'Zufällig';

  @override
  String get sessionRuleRandomDetail => 'Jedes Mal neu zufällig.';

  @override
  String get sessionRuleRolling => 'Reihum';

  @override
  String get sessionRuleRollingDetail =>
      'Der Reihe nach durch den Vorrat, weiter, wo sie stehen blieb.';

  @override
  String get sessionRuleLeast => 'Am seltensten';

  @override
  String get sessionRuleLeastDetail =>
      'Die Strichlisten mit den wenigsten Einträgen zuerst.';

  @override
  String get sessionAnother => 'Noch eine';

  @override
  String sessionPicks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Wählt $count Strichlisten',
      one: 'Wählt 1 Strichliste',
    );
    return '$_temp0';
  }

  @override
  String get sessionNothingToPick =>
      'Keine ihrer Strichlisten ist mehr zur Auswahl.';

  @override
  String get maskedTally => 'Private Strichliste';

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
    return 'Erinnerung: $schedule';
  }

  @override
  String captureChoiceSession(String schedule) {
    return 'Einheit: $schedule';
  }

  @override
  String captureChoiceTally(String field) {
    return 'Strichliste: $field';
  }

  @override
  String get addToShoppingList => 'Zu einer Einkaufsliste hinzufügen';

  @override
  String addToNamedShoppingList(String list) {
    return 'Zu „$list“ hinzufügen';
  }

  @override
  String captureChoiceShopping(String list) {
    return 'Einkaufsliste: $list';
  }

  @override
  String get captureShoppingGone =>
      'Als Notiz behalten: Zu dieser Einkaufsliste lässt sich nichts mehr hinzufügen.';

  @override
  String get captureShoppingNotAddedTitle =>
      'Nicht zur Einkaufsliste hinzugefügt';

  @override
  String get captureShoppingGoneCause =>
      'Die Einkaufsliste wurde inzwischen gelöscht oder wieder eine einfache Notiz, hier oder auf einem anderen Gerät.';

  @override
  String get captureShoppingKeptFix =>
      'Die Notiz behält alles: Trag ihre Zeilen von Hand in eine Einkaufsliste ein.';

  @override
  String get noteBeingCaptured => 'Die Notiz, die gerade erfasst wird';

  @override
  String get showNotesCompact => 'Kompaktansichten zeigen';

  @override
  String get showNotesFull => 'Detailansichten zeigen';

  @override
  String get settingsTyping => 'Schreiben';

  @override
  String get twoRowEditor => 'In zwei Zeilen schreiben';

  @override
  String get twoRowEditorDetail =>
      'Im Notiz-Editor und beim Hinzufügen zu einer Notiz zeigt eine Zeile über der Tastatur den Text um den Cursor, mit Knöpfen, die ihn um ein Zeichen bewegen.';

  @override
  String get cursorBack => 'Cursor ein Zeichen zurück';

  @override
  String get cursorForward => 'Cursor ein Zeichen vor';

  @override
  String get selectionBack => 'Auswahlende ein Zeichen zurück';

  @override
  String get selectionForward => 'Auswahlende ein Zeichen vor';

  @override
  String get cursorLine => 'Text um den Cursor';

  @override
  String get cursorLineSelect => 'Auswahl beginnen';

  @override
  String get cursorLineStopSelecting => 'Auswahl beenden';

  @override
  String get cursorSpace => 'Leerzeichen';

  @override
  String get cursorNewLine => 'Zeilenumbruch';

  @override
  String get profileCardNotMade =>
      'Deine Profilkarte konnte nicht erstellt werden.';

  @override
  String get profileCardNotMadeTitle => 'Noch keine Profilkarte';

  @override
  String get profileCardNotYetCause =>
      'Dieses Gerät gehört erst zu deinem Profil, wenn es mit einem anderen deiner Geräte synchronisiert hat.';

  @override
  String get profileCardNotSent => 'Deine Profilkarte wurde nicht gesendet.';

  @override
  String get profileCardNotSentTitle => 'Profilkarte nicht gesendet';

  @override
  String get profileCardNotWrittenCause =>
      'Die Datei für deine Profilkarte konnte nicht geschrieben werden.';

  @override
  String get profileCardNoAppFix =>
      'Nutze stattdessen „Persönlich austauschen“ mit jemandem neben dir, oder installiere einen Messenger und sende sie noch einmal.';

  @override
  String get cardNotAdded => 'Aus der Karte wurde niemand hinzugefügt.';

  @override
  String get cardNotAddedTitle => 'Niemand hinzugefügt';

  @override
  String get cardOwnFix =>
      'Um jemanden hinzuzufügen, öffne die Karte dieser Person, nicht deine.';

  @override
  String get cardRefusedFix =>
      'Lass dir die Karte von der Person noch einmal geben, wenn möglich persönlich.';

  @override
  String get cardUnreadableCause =>
      'Das ist keine Profilkarte, oder sie wurde unterwegs verändert.';

  @override
  String get cardAskAgainFix =>
      'Bitte die Person, dir ihr Profil noch einmal zu schicken.';

  @override
  String get cardNotRead => 'Das Bild konnte nicht gelesen werden.';

  @override
  String get cardNotReadTitle => 'Kein QR-Code gefunden';

  @override
  String get cardNoQrFix =>
      'Versuch es mit einem Bild aus etwas größerer Nähe oder bitte die Person, dir ihr Profil zu schicken.';

  @override
  String get profileExchangeHint =>
      'Wer zuerst scannt, startet den Austausch: Die andere Person scannt diesen QR-Code unter „Persönlich austauschen“, oder du scannst ihren. Beide Profile gehen in einem Schritt in beide Richtungen, mit Bild, und wer scannt, nimmt die andere Person als bestätigt.';

  @override
  String get profileExchangeNetwork =>
      'Beide Geräte brauchen dasselbe Netzwerk, etwa dasselbe WLAN.';

  @override
  String get profileExchangeNotListening =>
      'Der Code deines Profils kann gerade nicht gezeigt werden.';

  @override
  String get profileExchanging => 'Profile werden ausgetauscht…';

  @override
  String get profileExchangeSent =>
      'Die andere Person hat jetzt auch dein Profil.';

  @override
  String get profileExchangeNotSent =>
      'Dein Profil ist bei der anderen Person nicht angekommen.';

  @override
  String get profileExchangeFailed => 'Die Profile wurden nicht ausgetauscht.';

  @override
  String get profileExchangeFailedTitle => 'Profile nicht ausgetauscht';

  @override
  String get profileExchangeNotConnected =>
      'Das andere Gerät war nicht erreichbar.';

  @override
  String get profileExchangeNothingCame =>
      'Das Profil des anderen Geräts ist nicht angekommen.';

  @override
  String get profileExchangeNetworkFix =>
      'Bring beide Geräte ins selbe Netzwerk und scanne den Code noch einmal.';

  @override
  String get profileExchangeOwn =>
      'Die andere Seite ist eines deiner eigenen Geräte.';

  @override
  String get profileExchangeOwnFix =>
      'Tausche stattdessen mit dem Gerät der anderen Person.';

  @override
  String get profileExchangeNoCode =>
      'Dieser QR-Code enthält kein Profil, oder er wurde unterwegs verändert.';

  @override
  String get profileExchangeNoCodeFix =>
      'Scanne den QR-Code unter „Persönlich austauschen“ auf dem Handy der anderen Person.';

  @override
  String get blockedFix =>
      'Um anzunehmen, was die Person sendet, heb auf ihrem Profil unter „Menschen“ die Blockierung auf und lass es dir dann noch einmal senden.';

  @override
  String get hostShareDone => 'Teilen abgeschlossen.';

  @override
  String get hostSyncDone => 'Synchronisierung abgeschlossen.';

  @override
  String hostRefused(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Änderungen wurden abgewiesen.',
      one: 'Eine Änderung wurde abgewiesen.',
    );
    return '$_temp0';
  }

  @override
  String get hostRefusedTitle => 'Änderungen abgewiesen';

  @override
  String get hostRefusedFix =>
      'Davon wurde nichts übernommen; der Rest kam an. Wenn es wieder passiert, melde es.';

  @override
  String hostConflicts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Einiges wurde auf beiden Geräten geändert. Tippe, um zu wählen, welche Fassungen bleiben.',
      one: 'Etwas wurde auf beiden Geräten geändert. Tippe, um zu wählen, welche Fassung bleibt.',
    );
    return '$_temp0';
  }

  @override
  String get areaOfferNotTaken =>
      'Der geteilte Bereich wurde nicht übernommen.';

  @override
  String get areaOfferNotTakenTitle => 'Geteilter Bereich nicht übernommen';

  @override
  String get areaOfferAskAgainFix =>
      'Bitte die Person, ihn noch einmal mit dir zu teilen.';

  @override
  String get areaOfferOwnFix =>
      'Er ist schon unter deinen Bereichen; es ist nichts zu tun.';

  @override
  String get sentItemNotTaken => 'Die Datei wurde nicht übernommen.';

  @override
  String get sentItemNotTakenTitle => 'Datei nicht übernommen';

  @override
  String get sentItemAskAgainFix =>
      'Bitte die Person, es noch einmal zu senden.';

  @override
  String get shareAfarFailedTitle => 'Bereich nicht geteilt';

  @override
  String get shareAfarFailedCause =>
      'Die Datei für den geteilten Bereich konnte nicht geschrieben werden.';

  @override
  String get shareAfarFailedFix =>
      'Nichts ging verloren; versuche es noch einmal.';

  @override
  String get shareAfarNoAppFix =>
      'Installiere einen Messenger oder wähle einen geteilten Ordner und teile dann noch einmal.';

  @override
  String get calendarFileNotShared => 'Die Kalenderdatei wurde nicht geteilt.';

  @override
  String get calendarFileNotSharedTitle => 'Kalenderdatei nicht geteilt';

  @override
  String get calendarFileFix =>
      'Installiere eine Kalender-App, die .ics-Dateien öffnet, und versuche es dann noch einmal.';

  @override
  String get agendaCalendarFailed =>
      'Der Kalender kann nicht in der Agenda gezeigt werden.';

  @override
  String get agendaCalendarFailedTitle => 'Kalender nicht gezeigt';

  @override
  String get agendaCalendarNotAllowedCause =>
      'Old Brain Fix darf deinen Kalender nicht lesen.';

  @override
  String get agendaCalendarAllowFix =>
      'Du kannst es in den Systemeinstellungen erlauben und das dann wieder einschalten.';

  @override
  String get agendaCalendarAddFix =>
      'Richte in den Einstellungen des Telefons ein Kalenderkonto ein und schalte das dann wieder ein.';

  @override
  String get nothingLostFix => 'Nichts ging verloren; versuch es noch einmal.';

  @override
  String get codeNotRead => 'Das Foto konnte nicht gelesen werden.';

  @override
  String get codeNotReadTitle => 'Kein Code gefunden';

  @override
  String get syncNoCodeFix =>
      'Versuch es etwas näher noch einmal oder tippe den Code ein.';

  @override
  String get restoreNoCodeFix =>
      'Versuch es etwas näher noch einmal oder tippe den Schlüssel ein.';

  @override
  String get syncNotDone => 'Die Synchronisierung ist nicht zustande gekommen.';

  @override
  String get syncNotDoneTitle => 'Synchronisierung fehlgeschlagen';

  @override
  String get syncNotPrivateCause =>
      'Dieser Code zeigt aus deinem Heimnetz hinaus.';

  @override
  String get syncNotPrivateFix =>
      'Nur Geräte im selben Netz können sich synchronisieren: verbinde beide mit demselben WLAN und versuch es dann noch einmal.';

  @override
  String get syncUnreachableCause => 'Das andere Gerät hat nicht geantwortet.';

  @override
  String get syncUnreachableFix =>
      'Sieh nach, ob es den Code noch zeigt und beide im selben WLAN sind, und versuch es dann noch einmal.';

  @override
  String get syncWrongHostFix =>
      'Scanne den Code, den das andere Gerät jetzt zeigt, oder tippe ihn ein.';

  @override
  String get syncWrongPinCause => 'Die PIN passt nicht.';

  @override
  String get syncWrongPinFix => 'Tippe den Code noch einmal ein.';

  @override
  String get syncLockedCause => 'Es gab zu viele falsche Versuche.';

  @override
  String get syncLockedFix =>
      'Lass auf dem anderen Gerät einen neuen Code zeigen und versuch es dann noch einmal.';

  @override
  String get syncDeclinedFix =>
      'Versuch es noch einmal und sag auf dem anderen Gerät Ja, wenn es fragt.';

  @override
  String get syncBrokeOffCause =>
      'Die Verbindung brach ab, bevor die Synchronisierung fertig war.';

  @override
  String get syncStopped => 'Die Synchronisierung hat vor dem Ende aufgehört.';

  @override
  String get syncStoppedFix =>
      'Beide Geräte im selben WLAN? Versuch es noch einmal.';

  @override
  String get updateFix =>
      'Installiere auf dem genannten Gerät das neueste Old Brain Fix und synchronisiere dann noch einmal.';

  @override
  String get updateNeeded => 'Zum Synchronisieren ist ein Update nötig.';

  @override
  String get updateNeededTitle => 'Update nötig';

  @override
  String get bundleNothingToSend => 'Es gibt nichts Neues zu senden.';

  @override
  String get bundleNotSent => 'Das Bündel wurde nicht gesendet.';

  @override
  String get bundleNotSentTitle => 'Bündel nicht gesendet';

  @override
  String get bundleNotWrittenCause =>
      'Die Datei des Bündels konnte nicht geschrieben werden.';

  @override
  String get bundleNoAppFix =>
      'Installiere einen Messenger oder eine Mail-App oder wähle einen geteilten Ordner und sende es dann noch einmal.';

  @override
  String get bundleNotImported => 'Das Bündel wurde nicht importiert.';

  @override
  String get bundleNotImportedTitle => 'Bündel nicht importiert';

  @override
  String get bundleAskAgainFix =>
      'Lass dir das Bündel noch einmal senden oder importiere eine andere Datei.';

  @override
  String get bundleNeedsUpdateCause =>
      'Dieses Bündel kommt von einem neueren Old Brain Fix.';

  @override
  String get bundleUpdateFix =>
      'Aktualisiere Old Brain Fix auf diesem Gerät und importiere es dann noch einmal.';

  @override
  String get bundleNotReadCause =>
      'Das Bündel konnte nicht bis zum Ende gelesen werden.';

  @override
  String get bundleImportAgainFix =>
      'Davon wurde nichts behalten; importiere es noch einmal.';

  @override
  String get bundlePairFirstCause =>
      'Dieses Bündel kommt von einem Gerät, mit dem dieses nicht gekoppelt ist, deshalb lässt sich nichts darin lesen.';

  @override
  String get bundlePairFirstFix =>
      'Kopple die beiden Geräte zuerst und importiere es dann noch einmal.';

  @override
  String get bundleImported => 'Bündel importiert.';

  @override
  String get sentItemNotSent => 'Die Notiz wurde nicht gesendet.';

  @override
  String get sentItemNotSentTitle => 'Notiz nicht gesendet';

  @override
  String get sentItemNotWrittenCause =>
      'Die Datei für die Notiz konnte nicht geschrieben werden.';

  @override
  String get sendNoAppFix =>
      'Installiere einen Messenger oder eine Mail-App und sende sie dann noch einmal.';

  @override
  String get shareToApp => 'Mit einer App teilen';

  @override
  String get noteNotShared => 'Die Notiz wurde nicht geteilt.';

  @override
  String get noteNotSharedTitle => 'Notiz nicht geteilt';

  @override
  String get shareNoApp => 'Keine App hier kann die Notiz annehmen.';

  @override
  String get shareNoAppFix =>
      'Installiere einen Messenger oder eine Mail-App und teile sie dann noch einmal.';

  @override
  String get shareNotWrittenCause =>
      'Die Fotos, Aufnahmen und Anhänge der Notiz konnten zum Teilen nicht geschrieben werden.';

  @override
  String get shareNothingCause =>
      'Die Fotos, Aufnahmen und Anhänge der Notiz sind noch nicht auf diesem Gerät.';

  @override
  String get shareNothingFix =>
      'Synchronisiere mit deinen anderen Geräten und teile sie dann noch einmal.';

  @override
  String get calendarMirrorNotOn =>
      'Die Routinen und Erinnerungen wurden nicht in den Kalender geschrieben.';

  @override
  String get calendarMirrorNotOnTitle => 'Nicht in den Kalender geschrieben';

  @override
  String get calendarMirrorChooseAgainFix =>
      'Erlaube Old Brain Fix in den Systemeinstellungen den Kalender und wähle den Kalender dann noch einmal.';

  @override
  String get calendarMirrorNotOff =>
      'Die Termine wurden nicht aus dem Kalender entfernt.';

  @override
  String get calendarMirrorNotOffTitle => 'Termine nicht entfernt';

  @override
  String get calendarMirrorOffAgainFix =>
      'Erlaube Old Brain Fix in den Systemeinstellungen den Kalender und schalte das dann noch einmal aus.';

  @override
  String get contextNotOn =>
      'Dieser Teil des Erfassungskontexts wurde nicht eingeschaltet.';

  @override
  String get contextNotOnTitle => 'Nicht eingeschaltet';

  @override
  String get calendarEventNotAdded =>
      'Der Termin wurde nicht in den Kalender eingetragen.';

  @override
  String get calendarEventNotAddedTitle => 'Termin nicht eingetragen';

  @override
  String get noCalendarAppFix =>
      'Installiere eine Kalender-App und versuch es dann noch einmal.';

  @override
  String get backupSheetNotOut =>
      'Das Wiederherstellungsblatt wurde weder gedruckt noch geteilt.';

  @override
  String get backupSheetNotOutTitle =>
      'Wiederherstellungsblatt nicht übergeben';

  @override
  String get backupSheetFailedCause =>
      'Die Datei für das Wiederherstellungsblatt konnte nicht geschrieben werden.';

  @override
  String get backupSheetNoAppFix =>
      'Installiere eine App, die PDF-Dateien druckt oder öffnet, und versuch es dann noch einmal.';

  @override
  String get backupNotWritten => 'Die Sicherung wurde nicht geschrieben.';

  @override
  String get backupNotWrittenTitle => 'Sicherung nicht geschrieben';

  @override
  String get backupFailedCause =>
      'Die Sicherung konnte nicht in ihren Ordner geschrieben werden.';

  @override
  String get backupFailedFix =>
      'Sieh nach, ob es den Ordner noch gibt, oder wähl ihn noch einmal und sichere dann noch einmal.';

  @override
  String get restoreNotDone => 'Die Sicherung wurde nicht wiederhergestellt.';

  @override
  String get restoreNotDoneTitle => 'Sicherung nicht wiederhergestellt';

  @override
  String get restorePickFix => 'Wähl die Sicherungsdatei noch einmal.';

  @override
  String get restoreWrongFix =>
      'Tippe die Passphrase noch einmal ein oder nimm den Wiederherstellungsschlüssel vom Wiederherstellungsblatt.';

  @override
  String get restoreDamagedCause =>
      'Die Sicherung ist beschädigt oder unvollständig.';

  @override
  String get restoreDamagedFix =>
      'Nichts wurde wiederhergestellt; versuch eine ältere Sicherung.';

  @override
  String get restoreNotEmptyFix =>
      'Eine Sicherung kommt nur auf ein Gerät, auf dem es noch keine Notizen gibt.';

  @override
  String get restoreFailedCause =>
      'Die Sicherung konnte nicht bis zum Ende gelesen werden.';

  @override
  String get restoreFailedFix =>
      'Nichts wurde geändert; versuch es noch einmal.';

  @override
  String get restoreDoneShort => 'Sicherung wiederhergestellt.';

  @override
  String get namedPlaceNotAdded => 'Der Ort wurde nicht benannt.';

  @override
  String get namedPlaceNotAddedTitle => 'Ort nicht benannt';

  @override
  String get locationAllowFix =>
      'Du kannst es in den Systemeinstellungen erlauben und es dann noch einmal versuchen.';

  @override
  String get locationUnknownFix =>
      'Schalte den Standort ein und versuch es dann noch einmal.';

  @override
  String get profilePictureNotSet => 'Das Bild wurde nicht übernommen.';

  @override
  String get profilePictureNotSetTitle => 'Bild nicht übernommen';

  @override
  String get profilePictureFix =>
      'Wähl ein anderes Bild oder mach ein neues Foto.';

  @override
  String get speechModelNotKept => 'Das Sprachmodell wurde nicht behalten.';

  @override
  String get speechModelNotKeptTitle => 'Sprachmodell nicht behalten';

  @override
  String get speechModelFailedCause => 'Der Download wurde nicht fertig.';

  @override
  String get speechModelFailedFix =>
      'Nichts wurde behalten; versuch es später noch einmal.';

  @override
  String get speechModelMismatchCause =>
      'Das ist nicht das erwartete Sprachmodell.';

  @override
  String get speechModelMismatchFix =>
      'Lade eines der aufgeführten Modelle herunter oder wähl die Datei eines davon.';

  @override
  String shoppingRowOpen(String list, int count) {
    return '$list: $count offen';
  }

  @override
  String get maskedShoppingList => 'Private Einkaufsliste';

  @override
  String checklistRowOpen(String list, int open, int count) {
    return '$list: $open von $count offen';
  }

  @override
  String get maskedChecklist => 'Private Checkliste';

  @override
  String get checklistShowOnAgenda => 'Auf der Agenda zeigen';

  @override
  String get shoppingOnAgendaCount =>
      'Eine Reihe mit der Zahl der offenen Zeilen';

  @override
  String get shoppingOnAgendaLines =>
      'Jede offene Zeile in einer eigenen Reihe';

  @override
  String get textMarkCheck => 'Abhaken';

  @override
  String get textMarkFail => 'Als gescheitert markieren';

  @override
  String get textMarkReopen => 'Wieder öffnen';

  @override
  String get textMarkOpen => 'Offen';

  @override
  String get textMarkChecked => 'Abgehakt';

  @override
  String get textMarkFailed => 'Gescheitert';

  @override
  String get boxInsert => '☐ einfügen';

  @override
  String get boxChange => 'Statuskästchen ändern';

  @override
  String get boxShowTicks => 'Ticks zeigen';

  @override
  String boxTickBy(String name, String when) {
    return '$name, $when';
  }

  @override
  String get boxTickYou => 'Du';

  @override
  String get boxHistoryHint =>
      'Jede Änderung dieses Statuskästchens, die älteste zuerst.';

  @override
  String searchForTag(String tag) {
    return 'Nach $tag suchen';
  }

  @override
  String get formatBold => 'Fett';

  @override
  String get formatItalic => 'Kursiv';

  @override
  String get formatStrike => 'Durchstreichen';

  @override
  String get formatUnderline => 'Unterstreichen';

  @override
  String get formatColour => 'Textfarbe';

  @override
  String get formatColourRed => 'Rot';

  @override
  String get formatColourOrange => 'Orange';

  @override
  String get formatColourGreen => 'Grün';

  @override
  String get formatColourBlue => 'Blau';

  @override
  String get formatColourPurple => 'Lila';

  @override
  String get formatColourGrey => 'Grau';

  @override
  String get formatHighlight => 'Hervorhebung';

  @override
  String get noHighlight => 'Keine Hervorhebung';

  @override
  String get formatHighlightYellow => 'Gelb';

  @override
  String get formatHighlightGreen => 'Grün';

  @override
  String get formatHighlightBlue => 'Blau';

  @override
  String get formatHighlightPink => 'Rosa';

  @override
  String get formatHighlightOrange => 'Orange';

  @override
  String get formatHighlightPurple => 'Lila';

  @override
  String get formatSize => 'Schriftgröße';

  @override
  String get formatSizeSmall => 'Klein';

  @override
  String get formatSizeNormal => 'Normal';

  @override
  String get formatSizeLarge => 'Groß';

  @override
  String get formatSizeVeryLarge => 'Sehr groß';

  @override
  String get formatLineKind => 'Zeilenart';

  @override
  String get formatLineNormal => 'Normaler Text';

  @override
  String get formatLineMixed => 'Gemischt';

  @override
  String get formatHeading1 => 'Große Überschrift';

  @override
  String get formatHeading2 => 'Kleine Überschrift';

  @override
  String get formatBullets => 'Aufzählung';

  @override
  String get formatNumbers => 'Nummerierte Liste';

  @override
  String get formatQuote => 'Zitat';

  @override
  String get formatLink => 'Link';

  @override
  String get formatCode => 'Code';

  @override
  String get formatCodeBlock => 'Codeblock';

  @override
  String get formatIndent => 'Listenpunkt einrücken';

  @override
  String get formatOutdent => 'Listenpunkt ausrücken';

  @override
  String get moreFormats => 'Weitere Formate';

  @override
  String get linkAddress => 'Web- oder E-Mail-Adresse';

  @override
  String get linkRemoveHint => 'Leer lassen, um den Link zu entfernen.';

  @override
  String get linkSet => 'Link setzen';

  @override
  String get formatLinkTo => 'Link zu…';

  @override
  String get linkToSearch => 'Notizen, Bereiche und Seiten suchen';

  @override
  String get linkToPages => 'Seiten';

  @override
  String get linkToPlaces => 'Bereiche und Themen';

  @override
  String get linkToNotes => 'Notizen';

  @override
  String get linkToNothing => 'Nichts gefunden.';

  @override
  String get linkToGuide => 'Anleitung';

  @override
  String get linkNotAvailable => 'Hier nicht verfügbar';

  @override
  String get linkedFrom => 'Verlinkt von';

  @override
  String get fileLinkTitle => 'Diese Datei öffnen?';

  @override
  String fileLinkQuestion(String file, String app) {
    return '„$file“ aus dem geteilten Ordner mit $app öffnen?';
  }

  @override
  String get fileLinkSomeApp => 'der App, die das System dafür wählt';

  @override
  String get fileLinkOpen => 'Öffnen';

  @override
  String get formatTable => 'Tabelle';

  @override
  String get formatImage => 'Bild';

  @override
  String get formatRing => 'Einkreisen';

  @override
  String get formatArrow => 'Pfeil';

  @override
  String get doodleArrowHint => 'Tippe auf die Wörter, auf die der Pfeil zeigt';

  @override
  String get doodleArrowNew => 'Neuer Pfeil von hier';

  @override
  String doodleRemoveArrowTo(String words) {
    return 'Pfeil zu „$words“ entfernen';
  }

  @override
  String doodleRemoveArrowFrom(String words) {
    return 'Pfeil von „$words“ entfernen';
  }

  @override
  String get formatCover => 'Verdecken';

  @override
  String get coveredText => 'Verdeckter Text';

  @override
  String get coveredTextShow => 'anzeigen';

  @override
  String get textImageMissing => 'Foto noch nicht da';

  @override
  String get textImageOpen => 'Öffnen';

  @override
  String get textImageMoveUp => 'Nach oben';

  @override
  String get textImageMoveDown => 'Nach unten';

  @override
  String get textImageRemove => 'Aus dem Text nehmen';

  @override
  String get textImageTake => 'Foto aufnehmen';

  @override
  String get textImagePick => 'Foto auswählen';

  @override
  String textImagePhoto(int number) {
    return 'Foto $number';
  }

  @override
  String get tableTitle => 'Tabelle';

  @override
  String get tableCopy => 'Kopieren';

  @override
  String get tableMore => 'Mehr zur Tabelle';

  @override
  String get tableUp => 'Nach oben';

  @override
  String get tableDown => 'Nach unten';

  @override
  String get tableDelete => 'Tabelle löschen';

  @override
  String get tableOpen => 'Tabelle öffnen';

  @override
  String get tableSideways => 'Tabelle seitlich verschieben';

  @override
  String tableShowAll(int count) {
    return 'Alle $count zeigen';
  }

  @override
  String tableRow(int number) {
    return 'Zeile $number';
  }

  @override
  String tableColumn(String letter) {
    return 'Spalte $letter';
  }

  @override
  String get tableAddRow => 'Zeile hinzufügen';

  @override
  String get tableAddColumn => 'Spalte hinzufügen';

  @override
  String get tableRowAbove => 'Zeile darüber einfügen';

  @override
  String get tableRowBelow => 'Zeile darunter einfügen';

  @override
  String get tableRowUp => 'Nach oben';

  @override
  String get tableRowDown => 'Nach unten';

  @override
  String get tableRowDelete => 'Zeile löschen';

  @override
  String get tableColumnBefore => 'Spalte links einfügen';

  @override
  String get tableColumnAfter => 'Spalte rechts einfügen';

  @override
  String get tableColumnLeft => 'Nach links';

  @override
  String get tableColumnRight => 'Nach rechts';

  @override
  String get tableColumnDelete => 'Spalte löschen';

  @override
  String get tableHeadingColumn => 'Erste Spalte als Überschriften';

  @override
  String get tableDeleteRowQuestion => 'Diese Zeile löschen?';

  @override
  String get tableDeleteColumnQuestion => 'Diese Spalte löschen?';

  @override
  String get tableDeleteTableQuestion => 'Die Tabelle löschen?';

  @override
  String get tableDeleteBody =>
      'Die Wörter in ihren Zellen werden aus der Notiz gelöscht.';

  @override
  String get tableAlignLeft => 'Linksbündig';

  @override
  String get tableAlignCenter => 'Zentriert';

  @override
  String get tableAlignRight => 'Rechtsbündig';

  @override
  String get tableShowLines => 'Als Zeilen zeigen';

  @override
  String get tableShowGrid => 'Als Tabelle zeigen';

  @override
  String tableCell(int number, String letter) {
    return 'Zeile $number, Spalte $letter';
  }

  @override
  String get tableSort => 'Nach dieser Spalte sortieren';

  @override
  String get tableSortedUp => 'Aufsteigend sortiert';

  @override
  String get tableSortedDown => 'Absteigend sortiert';

  @override
  String get tableShowSortedUp => 'Aufsteigend sortiert zeigen';

  @override
  String get tableShowSortedDown => 'Absteigend sortiert zeigen';

  @override
  String get tableShowAsWritten => 'Wie geschrieben zeigen';

  @override
  String get tableSortRows => 'Zeilen nach dieser Spalte sortieren';

  @override
  String get tableSortRowsDown =>
      'Zeilen nach dieser Spalte absteigend sortieren';

  @override
  String get tableInsertMenu => 'Einfügen';

  @override
  String get tableMoveMenu => 'Verschieben';

  @override
  String get tableAlignMenu => 'Ausrichten';

  @override
  String get tableSortRowsMenu => 'Zeilen sortieren';

  @override
  String get tableShowSortedMenu => 'Sortiert zeigen';

  @override
  String get menuMore => 'Mehr …';

  @override
  String get pairCodeNeedsUpdate =>
      'Dieser Code stammt von einem neueren Old Brain Fix. Aktualisiere Old Brain Fix auf diesem Gerät und versuch es dann noch einmal.';

  @override
  String get sentItemNeedsUpdate =>
      'Diese Datei stammt von einem neueren Old Brain Fix.';

  @override
  String get restoreNeedsUpdate =>
      'Diese Sicherung wurde von einem neueren Old Brain Fix erstellt.';

  @override
  String get updateOpenAgainFix =>
      'Aktualisiere Old Brain Fix auf diesem Gerät und öffne sie dann noch einmal.';

  @override
  String get settingsUpdateNeeded => 'Ein Update von Old Brain Fix ist nötig.';

  @override
  String get settingsNeedUpdate =>
      'Eine Einstellung, die ein neueres Old Brain Fix auf diesem Gerät gespeichert hat, bleibt, wie sie ist.';

  @override
  String get settingsUpdateFix =>
      'Installiere auf diesem Gerät das neueste Old Brain Fix.';

  @override
  String get toFullEditor => 'Zum vollen Editor';

  @override
  String get settingsQuickNote => 'Schnellnotiz';

  @override
  String get settingsQuickNoteDetail =>
      'Die Schnellnotiz zeigt den Text, die drei Stupser-Knöpfe und „Im Editor öffnen“, das den vollen Editor öffnet. Foto, Sprache, Galerie, Einfügen, Datei und alles, was die Notiz einsortiert, gibt es im vollen Editor.';

  @override
  String get quickNoteFormatBar => 'Formatleiste';

  @override
  String get quickNoteNudgeButtons => 'Stupser-Knöpfe';

  @override
  String get quickNoteNudgeButtonsDetail =>
      'Aus: an ihrer Stelle ein einziges Speichern, mit einem Stupser in 1 Std., wie beim Verlassen der Seite.';

  @override
  String get quickNoteSchedule => 'Frosch, Einheit oder Strichliste';

  @override
  String get copyPhoto => 'Foto kopieren';

  @override
  String get savePhoto => 'Foto speichern';

  @override
  String get photoSaveFailed => 'Das Foto wurde nicht gespeichert.';

  @override
  String get photoSaveFailedTitle => 'Foto nicht gespeichert';

  @override
  String get photoSaveFailedCause =>
      'Das Foto konnte nicht in die Bilder des Telefons geschrieben werden.';

  @override
  String get photoSaveFailedFix =>
      'Nichts ging verloren; schaffe etwas Platz auf dem Telefon und speichere es erneut.';

  @override
  String get photoSaveTooOldCause =>
      'Das Speichern in die Bilder des Telefons braucht Android 10 oder neuer.';

  @override
  String get photoSaveTooOldFix =>
      'Tippe auf Teilen und wähle eine App, die Dateien aufbewahrt.';

  @override
  String get photoCopyFailed => 'Das Foto wurde nicht kopiert.';

  @override
  String get photoCopyFailedTitle => 'Foto nicht kopiert';

  @override
  String get photoCopyFailedCause =>
      'Die Zwischenablage des Telefons hat das Bild nicht angenommen.';

  @override
  String get photoCopyFailedFix =>
      'Gib es stattdessen mit Teilen an die andere App.';

  @override
  String get photoShareFailed => 'Das Foto wurde nicht geteilt.';

  @override
  String get photoShareFailedTitle => 'Foto nicht geteilt';

  @override
  String get photoShareNoAppCause => 'Keine App hier kann das Foto annehmen.';

  @override
  String get photoShareNoAppFix =>
      'Installiere einen Messenger oder eine Galerie-App und teile es dann noch einmal.';

  @override
  String get photoNotWrittenCause =>
      'Die Datei des Fotos konnte auf diesem Telefon nicht geschrieben werden.';

  @override
  String get settingsImport => 'Import';

  @override
  String get settingsImportMoved =>
      'Der Knopf Importe steht auf der Startseite';

  @override
  String get importFolder => 'Ordner importieren';

  @override
  String get importFolderDetail =>
      'Jede Markdown-, Text-, AsciiDoc-, Org-, reStructuredText- oder HTML-Datei darin wird eine Notiz in einem neuen Bereich, datiert auf die letzte Änderung der Datei.';

  @override
  String get importReading => 'Der Ordner wird gelesen …';

  @override
  String importAreaName(String folder) {
    return 'Aus $folder';
  }

  @override
  String get importFinished => 'Import abgeschlossen.';

  @override
  String importFinishedNotes(int count, String area) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notizen kamen in den neuen Bereich $area.',
      one: '1 Notiz kam in den neuen Bereich $area.',
    );
    return '$_temp0';
  }

  @override
  String importFinishedSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Dateien wurden übersprungen:',
      one: '1 Datei wurde übersprungen:',
    );
    return '$_temp0';
  }

  @override
  String get importOpenArea => 'Bereich öffnen';

  @override
  String get importNothing => 'Keine Datei zum Importieren gefunden.';

  @override
  String get importNothingTitle => 'Nichts importiert';

  @override
  String get importNothingCause =>
      'Der Ordner und seine Unterordner enthalten keine Markdown-Datei (.md, .markdown), Textdatei (.txt), AsciiDoc-Datei (.adoc, .asciidoc, .asc), Org-Datei (.org), reStructuredText-Datei (.rst) und HTML-Datei (.html, .htm), die sich übernehmen ließ; andere Dateien und zu große werden übersprungen.';

  @override
  String get importNothingFix =>
      'Wähle den Ordner, in dem die Notizen liegen. Es wurde nichts geändert.';

  @override
  String importSkippedDetails(String folder, int notText, int tooLarge) {
    return 'Ordner: $folder\nAndere Dateien: $notText\nZu groß: $tooLarge';
  }

  @override
  String get importFailed => 'Der Ordner konnte nicht importiert werden.';

  @override
  String get importFailedTitle => 'Import fehlgeschlagen';

  @override
  String get importFailedCause =>
      'Der Ordner oder eine seiner Dateien ließ sich nicht lesen.';

  @override
  String get importFailedFix =>
      'Es wurde nichts importiert. Kopiere den Ordner auf das Telefon und importiere ihn von dort.';

  @override
  String get importKeep => 'Aus Google Keep importieren';

  @override
  String get importKeepDetail =>
      'Die Notizen, Listen und Fotos eines Exports von Google Takeout werden Notizen in einem neuen Bereich, datiert auf ihre Erstellung in Keep.';

  @override
  String get importKeepReading => 'Der Export wird gelesen …';

  @override
  String get importKeepAsk =>
      'Ist der Takeout-Export eine ZIP-Datei oder ein daraus entpackter Ordner?';

  @override
  String get importKeepZip => 'ZIP-Datei';

  @override
  String get importKeepFolder => 'Ordner';

  @override
  String get importKeepAreaName => 'Aus Google Keep';

  @override
  String importKeepChecklists(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count davon sind Checklisten. Checklisten stehen nicht auf der Agenda, bis du sie dort einschaltest.',
      one: '1 davon ist eine Checkliste. Checklisten stehen nicht auf der Agenda, bis du sie dort einschaltest.',
    );
    return '$_temp0';
  }

  @override
  String importKeepPhotos(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Fotos kamen mit ihnen in den Bereich.',
      one: '1 Foto kam mit ihnen in den Bereich.',
    );
    return '$_temp0';
  }

  @override
  String importKeepSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notizen oder Dateien wurden übersprungen:',
      one: '1 Notiz oder Datei wurde übersprungen:',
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
    return 'Im Papierkorb von Keep: $trashed\nFehlender Anhang: $missing\nKein Foto: $notPhoto\nZu groß: $tooLarge\nKein Text: $notText';
  }

  @override
  String get importKeepNothing => 'Keine Notiz aus Keep gefunden.';

  @override
  String get importKeepNothingCause =>
      'Der Export enthält keine Notiz aus Google Keep, die sich übernehmen ließ; Notizen im Papierkorb von Keep und zu große Dateien werden übersprungen.';

  @override
  String get importKeepNothingFix =>
      'Wähle die ZIP-Datei von Takeout oder den daraus entpackten Ordner mit dem Ordner Keep darin. Es wurde nichts geändert.';

  @override
  String get importKeepFailed => 'Der Export konnte nicht importiert werden.';

  @override
  String get importKeepFailedCause =>
      'Die ZIP-Datei oder der Ordner oder eine der Dateien darin ließ sich nicht lesen.';

  @override
  String get importKeepFailedFix =>
      'Es wurde nichts importiert. Lade den Export noch einmal herunter, kopiere ihn auf das Telefon und importiere ihn von dort.';

  @override
  String importWritten(int written, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$written von $count Notizen',
      one: '$written von 1 Notiz',
    );
    return '$_temp0';
  }

  @override
  String get importGoesOn =>
      'Du kannst diese Seite verlassen. Der Import läuft neben der App weiter, und oben auf dem Bildschirm steht, wenn er fertig ist.';

  @override
  String importFillInAsk(String date, String area) {
    return 'Den Import vom $date in $area ergänzen? Dort kommt nur hinzu, was dieser Import nicht mitgebracht hat.';
  }

  @override
  String get importFillIn => 'Ergänzen';

  @override
  String get importAsNew => 'Neu importieren';

  @override
  String importFilledIn(int count, String area) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notizen kamen in den Bereich $area.',
      one: '1 Notiz kam in den Bereich $area.',
    );
    return '$_temp0';
  }

  @override
  String importAlready(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count wurden schon früher importiert und bleiben weg.',
      one: '1 wurde schon früher importiert und bleibt weg.',
    );
    return '$_temp0';
  }

  @override
  String importNothingNew(int count) {
    return 'Nichts Neues: $count schon importiert';
  }

  @override
  String settingBadgeLabel(String setting, String value) {
    return '$setting: $value';
  }

  @override
  String get badgePlace => 'Bereich und Thema';

  @override
  String get badgeKind => 'Art';

  @override
  String get kindPlain => 'Einfache Notiz';

  @override
  String get kindLogin => 'Zugang';

  @override
  String get kindPerson => 'Person';

  @override
  String get kindAccount => 'Konto';

  @override
  String get accountCurrency => 'Währung';

  @override
  String get accountCurrencyHint => 'z. B. EUR';

  @override
  String get accountCurrencyInvalid =>
      'Eine Währung hat drei Buchstaben; gib eine wie EUR ein.';

  @override
  String accountBalance(String amount) {
    return 'Kontostand $amount';
  }

  @override
  String get accountAllAccounts => 'Alle Konten';

  @override
  String get accountAddTransaction => 'Buchung hinzufügen';

  @override
  String get accountTransactions => 'Buchungen';

  @override
  String get accountNoTransactions => 'Noch keine Buchungen.';

  @override
  String get transactionsSearchHint => 'Buchungen suchen';

  @override
  String get transactionsSearchNone => 'Keine Buchung gefunden';

  @override
  String accountOlderTransactions(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ältere Buchungen',
      one: '1 ältere Buchung',
    );
    return '$_temp0';
  }

  @override
  String get accountOlderMonths => 'Ältere Monate';

  @override
  String get accountIncome => 'Einnahmen';

  @override
  String get accountSpending => 'Ausgaben';

  @override
  String get accountNoCategory => 'Ohne Kategorie';

  @override
  String get accountTransfer => 'Umbuchung';

  @override
  String get accountNewTransaction => 'Neue Buchung';

  @override
  String get accountTransaction => 'Buchung';

  @override
  String get accountDate => 'Datum';

  @override
  String get accountSpent => 'Ausgegeben';

  @override
  String get accountReceived => 'Erhalten';

  @override
  String get accountAmount => 'Betrag';

  @override
  String accountAmountInvalid(String example) {
    return 'Kein Betrag; gib einen wie $example ein.';
  }

  @override
  String get accountPayee => 'Zahlungspartner';

  @override
  String get accountCategory => 'Kategorie';

  @override
  String get accountText => 'Text';

  @override
  String get undoTransactionDeleted => 'Buchung gelöscht';

  @override
  String get personNotePicture => 'Bild';

  @override
  String get personNoteUsePicture => 'Als Bild nehmen';

  @override
  String get personNotePrefix => 'Titel';

  @override
  String get personNoteGivenName => 'Vorname';

  @override
  String get personNoteMiddleName => 'Weitere Vornamen';

  @override
  String get personNoteFamilyName => 'Nachname';

  @override
  String get personNoteSuffix => 'Namenszusatz';

  @override
  String get personNoteBirthday => 'Geburtstag';

  @override
  String get personNoteDay => 'Tag';

  @override
  String get personNoteMonth => 'Monat';

  @override
  String get personNoteYear => 'Jahr';

  @override
  String personNoteDayMonth(int day, String month) {
    return '$day. $month';
  }

  @override
  String get personNoteNoSuchDay =>
      'Diesen Tag gibt es nicht: der Geburtstag bleibt, wie er war.';

  @override
  String get personNotePhones => 'Telefonnummern';

  @override
  String get personNoteEmails => 'E-Mail-Adressen';

  @override
  String get personNoteAddresses => 'Adressen';

  @override
  String get personNoteLabel => 'Bezeichnung';

  @override
  String get personNoteLabelHint => 'z. B. mobil / privat / Arbeit';

  @override
  String get personNotePhone => 'Telefonnummer';

  @override
  String get personNoteEmail => 'E-Mail-Adresse';

  @override
  String get personNoteStreet => 'Straße';

  @override
  String get personNotePostalCode => 'Postleitzahl';

  @override
  String get personNoteCity => 'Ort';

  @override
  String get personNoteRegion => 'Region';

  @override
  String get personNoteCountry => 'Land';

  @override
  String get personNoteAddPhone => 'Telefonnummer hinzufügen';

  @override
  String get personNoteAddEmail => 'E-Mail-Adresse hinzufügen';

  @override
  String get personNoteAddAddress => 'Adresse hinzufügen';

  @override
  String get personNoteRemovePhone => 'Telefonnummer entfernen';

  @override
  String get personNoteRemoveEmail => 'E-Mail-Adresse entfernen';

  @override
  String get personNoteRemoveAddress => 'Adresse entfernen';

  @override
  String get personNoteCompany => 'Firma';

  @override
  String get personNoteRole => 'Position';

  @override
  String get personNoteWebsite => 'Webseite';

  @override
  String get personNoteCall => 'Anrufen';

  @override
  String get personNoteWriteEmail => 'E-Mail schreiben';

  @override
  String get personNoteOpenWebsite => 'Im Browser öffnen';

  @override
  String get peopleAreaOfferTitle => 'Ein Bereich für deine Personen?';

  @override
  String get peopleAreaOfferText =>
      'Ein Bereich namens Personen hält deine Personen beisammen. Diese Person kommt hinein.';

  @override
  String get peopleAreaMake => 'Bereich Personen anlegen';

  @override
  String get peopleAreaName => 'Personen';

  @override
  String get noteName => 'Name';

  @override
  String get addADescription => 'Beschreibung hinzufügen';

  @override
  String get noteDescription => 'Beschreibung';

  @override
  String get noteDescriptionUnfold => 'Ganze Beschreibung zeigen';

  @override
  String get noteDescriptionFold => 'Beschreibung einklappen';

  @override
  String get settingOn => 'Ein';

  @override
  String get settingOff => 'Aus';

  @override
  String get settingsAgenda => 'Agenda';

  @override
  String get hideCheckedOnAgenda => 'Abgehaktes auf der Agenda ausblenden';

  @override
  String get hideCheckedOnAgendaDetail =>
      'Eine erledigte Fälligkeit, eine abgehakte Zeile und eine Auswahl einer Einheit mit ihrem Eintrag verschwinden sofort von der Agenda und vom Widget, statt durchgestrichen stehen zu bleiben; eine Gruppe, in der nichts übrig ist, mit ihnen.';

  @override
  String get trashDoneReminder =>
      'Notiz in den Papierkorb legen, wenn ihre einmalige Erinnerung erledigt ist';

  @override
  String get trashDoneReminderDetail =>
      '„Erledigt“ bei einer einmaligen Erinnerung, der einzigen Routine oder Erinnerung einer einfachen Notiz, legt die Notiz mit ihr in den Papierkorb, wo auch immer du sie abhakst. Listen, Strichlisten und Einheiten bleiben. Auf allen deinen eigenen Geräten gleich; Zurücknehmen holt die Notiz nicht zurück, der Papierkorb 30 Tage lang schon.';

  @override
  String occurrenceDue(String when) {
    return 'Fällig $when';
  }

  @override
  String occurrenceMissedAt(String when) {
    return 'Verpasst $when';
  }

  @override
  String get doneAndTrash => 'Erledigt und in den Papierkorb';

  @override
  String get badgeTextFormat => 'Textformat';

  @override
  String get textFormatPlain => 'Unformatierter Text';

  @override
  String get textFormatFormatted => 'Formatierter Text';

  @override
  String get textFormatCode => 'Code';

  @override
  String get codePasted => 'Das sieht nach Code aus.';

  @override
  String get keepAsCode => 'Als Code behalten';

  @override
  String get richPasteQuestion => 'Daraus einen formatierten Text machen?';

  @override
  String get richPasteBody =>
      'Das Eingefügte hat Formate wie Überschriften, Fett, Listen oder Tabellen. Ein formatierter Text behält sie; Nein fügt nur die Wörter ein.';

  @override
  String get showAsFormattedText => 'Als formatierten Text zeigen';

  @override
  String get codeLanguage => 'Sprache';

  @override
  String get codeLanguageNone => 'Keine Sprache';

  @override
  String get noteHistoryHint =>
      'Jede Änderung dieser Notiz, ihrer Ergänzungen und ihrer Zeilen, die neueste zuerst.';

  @override
  String get noteHistoryCaptured => 'Erfasst';

  @override
  String get noteHistoryText => 'Text geändert';

  @override
  String get noteHistoryAmended => 'Ergänzt';

  @override
  String get noteHistoryAmendEdited => 'Ergänzung geändert';

  @override
  String get noteHistoryMergedIn => 'Notiz zusammengeführt';

  @override
  String get noteHistoryLineAdded => 'Zeile hinzugefügt';

  @override
  String get noteHistoryLineRenamed => 'Zeile umbenannt';

  @override
  String get noteHistoryLineChecked => 'Zeile abgehakt';

  @override
  String get noteHistoryLineUnchecked => 'Haken entfernt';

  @override
  String get noteHistoryLineRemoved => 'Zeile gelöscht';

  @override
  String get noteHistoryLineRestored => 'Zeile wiederhergestellt';

  @override
  String get noteHistoryTrashed => 'In den Papierkorb gelegt';

  @override
  String get noteHistoryRestored => 'Aus dem Papierkorb geholt';

  @override
  String get noteHistoryPhotoAdded => 'Foto hinzugefügt';

  @override
  String get noteHistoryPhotoRemoved => 'Foto entfernt';

  @override
  String get noteHistoryRecordingAdded => 'Aufnahme hinzugefügt';

  @override
  String get noteHistoryRecordingRemoved => 'Aufnahme entfernt';

  @override
  String get noteHistoryPlaceGone =>
      'Ein Bereich oder Thema, das es nicht mehr gibt';

  @override
  String get noteHistoryLocked => 'Ein gesperrter Bereich';

  @override
  String get noteHistoryBefore => 'Vorher';

  @override
  String get noteHistoryAfter => 'Nachher';

  @override
  String get useThisVersion => 'Diese Version verwenden';

  @override
  String get useThisVersionDone =>
      'Der alte Text ist zurück. Der Verlauf behält jede Version.';

  @override
  String get features => 'Komplexität';

  @override
  String get featuresDetail =>
      'Was du schon angelegt hast, bleibt so oder so. Auf allen deinen eigenen Geräten gleich; die Einstellungen ändern es jederzeit.';

  @override
  String get featuresSimple => 'Einfach';

  @override
  String get featuresSimpleDetail =>
      'Notizen, Checklisten, Einkaufslisten, Erinnerungen und Routinen.';

  @override
  String get featuresAdvanced => 'Erweitert';

  @override
  String get featuresAdvancedDetail =>
      'Dazu Strichlisten, Einheiten, Frösche, Themen, die Formatleiste und Rollen in geteilten Bereichen.';

  @override
  String get helpAreaName => 'Old Brain Fix';

  @override
  String get helpQuickStartTitle => 'Schnellstart';

  @override
  String get helpQuickStart1 =>
      'Tippe auf der Startseite auf Text, schreib einen Gedanken und tippe auf 1 Std.';

  @override
  String get helpQuickStart2 =>
      'Tippe in der Agenda auf „1 unsortiert“, dann unter der Notiz auf den Ordner mit Pfeil und wähl einen Bereich.';

  @override
  String get helpQuickStart3 =>
      'Tippe auf der Startseite auf Erinnerung, schreib eine Aufgabe, stell die Zeit ein und speichere.';

  @override
  String get helpQuickStart4 =>
      'Tippe auf der Startseite auf Erinnerung, schreib eine Gewohnheit, wähl Alle …, wann, und Speichern.';

  @override
  String get helpQuickStart5 =>
      'Tippe auf das Kästchen vor dieser Zeile, um sie abzuhaken: So funktioniert eine Checkliste.';

  @override
  String get helpQuickStart6 =>
      'Tippe auf der Startseite auf Bereiche oder wische in der Agenda nach links, durchsuche alle Notizen und öffne deine Bereiche.';

  @override
  String get helpQuickStart7 =>
      'Tippe auf der Startseite auf Profil, dann auf „Dieses Gerät sichern“ und „Sicherungen einrichten“.';

  @override
  String get helpQuickStart8 =>
      'Tippe auf der Startseite auf Profil, dann auf „Mit einem anderen Gerät synchronisieren“, und scanne den Code deines anderen Geräts.';

  @override
  String get helpQuickStartDesktopTitle =>
      'Auf dem Desktop (auf macOS Cmd statt Strg):';

  @override
  String get helpQuickStartDesktop1 =>
      'Erfassen: Datei ▸ Neue Notiz oder Strg+N, schreiben, dann Strg+Enter.';

  @override
  String get helpQuickStartDesktop2 =>
      'Ablegen: in der Seitenleiste unter Unsortiert die Karte auf einen Bereich ziehen, oder Rechtsklick, Ablegen in …, und den Bereich wählen.';

  @override
  String get helpQuickStartDesktop3 =>
      'Erinnerung: auf der Startseite Erinnerung klicken, schreiben, die Zeit einstellen und Speichern klicken.';

  @override
  String get helpQuickStartDesktop4 =>
      'Routine: genauso, dann Alle … und wann sie sich wiederholt.';

  @override
  String get helpQuickStartDesktop5 =>
      'Abhaken: auf das Kästchen vor einer Zeile klicken.';

  @override
  String get helpQuickStartDesktop6 =>
      'Suchen und stöbern: einen Bereich in der Seitenleiste anklicken, oder Bearbeiten ▸ Suchen (Strg+F).';

  @override
  String get helpQuickStartDesktop7 =>
      'Sicherung: Synchronisieren ▸ Sicherungen …, dann „Sicherungen einrichten“.';

  @override
  String get helpQuickStartDesktop8 =>
      'Synchronisieren: Synchronisieren ▸ Gerät koppeln.';

  @override
  String get helpQuickStartPlacesTitle =>
      'Dorthin, wo jeder Schritt gemacht wird:';

  @override
  String get helpQuickStartPlaceHere => 'Hier, in dieser Checkliste.';

  @override
  String get helpIconsGuide => 'Alles Weitere steht in der Anleitung.';

  @override
  String get helpIconsTitle => 'Was die Symbole bedeuten';

  @override
  String get helpIconsBadges => 'In den Abzeichen einer Notiz';

  @override
  String get helpIconsAgenda => 'In der Agenda';

  @override
  String get helpIconsCard => 'Auf der Karte einer Notiz';

  @override
  String get helpIconKind => 'Art';

  @override
  String get helpIconKindMeans =>
      'einfache Notiz, Checkliste oder Einkaufsliste; in Erweitert auch Strichliste oder Einheit.';

  @override
  String get helpIconImportance => 'Wichtigkeit';

  @override
  String get helpIconImportanceMeans => 'wie wichtig die Notiz ist.';

  @override
  String get helpIconPlace => 'Bereich und Thema';

  @override
  String get helpIconPlaceMeans =>
      'wo die Notiz abgelegt ist; neue Themen legst du in Erweitert an.';

  @override
  String get helpIconCaptured => 'Erfasst';

  @override
  String get helpIconCapturedMeans => 'wann du die Notiz erfasst hast.';

  @override
  String get helpIconReminder => 'Erinnerung';

  @override
  String get helpIconReminderMeans => 'klingelt einmal zu ihrer Zeit.';

  @override
  String get helpIconRoutine => 'Routine';

  @override
  String get helpIconRoutineMeans => 'klingelt an ihren Tagen immer wieder.';

  @override
  String get helpIconFrog => 'Frosch';

  @override
  String get helpIconFrogMeans =>
      'der Frosch der Notiz, offen oder gerade gegessen; angelegt in Erweitert.';

  @override
  String get helpIconAdd => 'Hinzufügen';

  @override
  String get helpIconAddMeans =>
      'gibt der Notiz eine Routine oder Erinnerung, in Erweitert auch einen Frosch oder eine Einheit.';

  @override
  String get helpIconAllRoutines => 'Alle Routinen und Erinnerungen';

  @override
  String get helpIconAllRoutinesMeans =>
      'listet jede Routine und Erinnerung auf.';

  @override
  String get helpIconNewReminder => 'Neue Erinnerung';

  @override
  String get helpIconNewReminderMeans =>
      'legt eine Erinnerung mit einer neuen Notiz an.';

  @override
  String get helpIconNewRoutine => 'Neue Routine';

  @override
  String get helpIconNewRoutineMeans =>
      'legt eine Routine mit einer neuen Notiz an.';

  @override
  String get helpIconNewSession => 'Neue Einheit';

  @override
  String get helpIconNewSessionMeans =>
      'legt in Erweitert eine Einheit mit einer neuen Notiz an.';

  @override
  String get helpIconUnsorted => 'Unsortiert';

  @override
  String get helpIconUnsortedMeans =>
      'Notizen, die noch in einen Bereich gehören.';

  @override
  String get helpIconFileInto => 'Ablegen in …';

  @override
  String get helpIconFileIntoMeans =>
      'legt die Notiz in einem Bereich oder Thema ab.';

  @override
  String get helpIconAlarm => 'Routine oder Erinnerung';

  @override
  String get helpIconAlarmMeans =>
      'gibt der Notiz der Karte eine, in Erweitert auch einen Frosch oder eine Einheit.';

  @override
  String get helpIconMerge => 'Zusammenführen mit …';

  @override
  String get helpIconMergeMeans => 'fügt die Notiz mit einer anderen zusammen.';

  @override
  String get helpIconMore => 'Mehr';

  @override
  String get helpIconMoreMeans =>
      'die weiteren Aktionen der Karte, in Erweitert auch „Zur Strichliste machen“.';

  @override
  String helpWhatsNewTitle(String version) {
    return 'Neu in $version';
  }

  @override
  String get helpWhatsNewGuide => 'In der Anleitung';

  @override
  String get exportAsPack => 'Als Paket exportieren…';

  @override
  String get exportAsAxt => 'Als AXT-Datei exportieren…';

  @override
  String get axtNotSent => 'Die AXT-Datei wurde nicht geteilt.';

  @override
  String get axtNotSentTitle => 'AXT-Datei nicht geteilt';

  @override
  String get axtNotWrittenCause =>
      'Die AXT-Datei konnte nicht geschrieben werden.';

  @override
  String get axtNoNotes => 'Hier gibt es keine Notizen für eine AXT-Datei.';

  @override
  String get axtTitle => 'AXT-Datei';

  @override
  String get axtFromOwnDevice => 'Von deinem eigenen Gerät';

  @override
  String axtFromApp(String app) {
    return 'Von $app';
  }

  @override
  String get axtFromNoName => 'Von einer App ohne Namen';

  @override
  String axtKey(String fingerprint) {
    return 'Schlüssel $fingerprint';
  }

  @override
  String get axtTypeNote => 'Notiz';

  @override
  String get axtTypeTask => 'Aufgabe';

  @override
  String get axtTypeAppointment => 'Termin';

  @override
  String get axtNoType => 'Ein Eintrag ohne Typ, etwa eine Löschung';

  @override
  String get axtNotTakenHeading => 'Nicht übernommen';

  @override
  String get axtInto => 'Übernehmen nach';

  @override
  String get axtTake => 'Übernehmen';

  @override
  String get axtNothingToTake =>
      'Nichts in dieser Datei kann übernommen werden.';

  @override
  String axtTaken(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notizen übernommen',
      one: '1 Notiz übernommen',
    );
    return '$_temp0';
  }

  @override
  String get axtNotOpened => 'Die AXT-Datei wurde nicht geöffnet.';

  @override
  String get axtNotOpenedTitle => 'AXT-Datei nicht geöffnet';

  @override
  String get axtUnreadable =>
      'Diese Datei ist keine AXT-Datei, die diese App lesen kann, oder sie wurde verändert, nachdem sie signiert wurde.';

  @override
  String get axtSendAgainFix =>
      'Bitte noch einmal um die Datei, oder schreib sie in der anderen App noch einmal.';

  @override
  String get axtNotTaken => 'Die Einträge wurden nicht übernommen.';

  @override
  String get axtNotTakenTitle => 'Einträge nicht übernommen';

  @override
  String get axtPlaceRefused => 'Dieses Gerät darf sie dort nicht ablegen.';

  @override
  String get axtPickAnotherFix =>
      'Wähle einen anderen Ort, etwa Unsortiert, und übernimm sie noch einmal. Nichts wurde geändert.';

  @override
  String axtUpdates(String note) {
    return 'Ändert „$note“';
  }

  @override
  String axtDeletes(String note) {
    return 'Verschiebt „$note“ in den Papierkorb';
  }

  @override
  String get axtKeptChange => 'Deine Änderung bleibt';

  @override
  String axtRefusedRecord(String note) {
    return 'Darf „$note“ nicht ändern';
  }

  @override
  String axtStaleRecord(String note) {
    return '„$note“ hat das schon';
  }

  @override
  String axtRecordsTaken(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Einträge übernommen',
      one: '1 Eintrag übernommen',
    );
    return '$_temp0';
  }

  @override
  String get axtNothingChanged =>
      'Nichts geändert: Diese Einträge wurden schon übernommen.';

  @override
  String get axtChangeRefused =>
      'Dieses Gerät darf sie dort nicht ablegen, oder es darf eine der Notizen nicht ändern, die sie ändern sollen.';

  @override
  String get packExportTitle => 'Als Paket exportieren';

  @override
  String get packTickAll => 'Alle auswählen';

  @override
  String get packUntickAll => 'Alle abwählen';

  @override
  String packSize(String size) {
    return 'Größe: $size';
  }

  @override
  String get packAddProfile => 'Mein Profil beifügen';

  @override
  String get packAddProfileHint =>
      'Die Person sieht deinen Namen und dein Bild und kann erkennen, dass niemand das Paket verändert hat.';

  @override
  String get packShare => 'Teilen…';

  @override
  String get packNothingTicked => 'Wähle mindestens eine Notiz aus.';

  @override
  String packPhoto(String size) {
    return 'Foto · $size';
  }

  @override
  String packRecording(String size) {
    return 'Aufnahme · $size';
  }

  @override
  String packPhotoText(String text) {
    return 'Fototext: $text';
  }

  @override
  String packTranscript(String text) {
    return 'Transkript: $text';
  }

  @override
  String packRoutine(String when) {
    return 'Routine: $when';
  }

  @override
  String packReminder(String when) {
    return 'Erinnerung: $when';
  }

  @override
  String get packFrog => 'Frosch';

  @override
  String get packTitle => 'Paket';

  @override
  String packFrom(String name) {
    return 'Von $name';
  }

  @override
  String packAddPerson(String name) {
    return '$name zu Menschen hinzufügen';
  }

  @override
  String get packClaim => 'Als meine übernehmen';

  @override
  String get packClaimHint =>
      'Ohne Haken zeigt jede Notiz, von wem sie kam, bis du es entfernst.';

  @override
  String get packAdd => 'Hinzufügen';

  @override
  String packAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notizen hinzugefügt',
      one: '1 Notiz hinzugefügt',
    );
    return '$_temp0';
  }

  @override
  String get packSuffix => 'Paket';

  @override
  String get packNoArea => 'Aus einem Paket';

  @override
  String get packNotSent => 'Das Paket wurde nicht geteilt.';

  @override
  String get packNotSentTitle => 'Paket nicht geteilt';

  @override
  String get packNotWrittenCause =>
      'Die Datei für das Paket konnte nicht geschrieben werden.';

  @override
  String get packNotOpened => 'Das Paket wurde nicht geöffnet.';

  @override
  String get packNotOpenedTitle => 'Paket nicht geöffnet';

  @override
  String get packUnreadable =>
      'Diese Datei ist kein Paket, oder sie wurde verändert, nachdem sie gemacht wurde.';

  @override
  String get packFromBlocked =>
      'Dieses Paket ist von einer Person, die du blockiert hast.';

  @override
  String get packAskAgainFix => 'Bitte die Person, es noch einmal zu senden.';

  @override
  String removePackFrom(String name) {
    return '„Von $name“ entfernen';
  }

  @override
  String get feedbackTitle => 'Feedback senden';

  @override
  String get feedbackSettingsDetail =>
      'Sag dem Entwickler, was passiert ist oder was besser sein könnte. Du siehst alles, bevor es gesendet wird.';

  @override
  String get feedbackTextLabel => 'Was ist passiert / was könnte besser sein';

  @override
  String get feedbackGoesAlong => 'Was mitgeht';

  @override
  String get feedbackVersion => 'Version';

  @override
  String get feedbackSystem => 'System und Gerät';

  @override
  String get feedbackInstall => 'Installiert über';

  @override
  String get feedbackCrash => 'Der letzte Absturzbericht';

  @override
  String get feedbackCrashNone => 'Dieses Handy hat keinen.';

  @override
  String feedbackCrashFrom(String date) {
    return 'Vom $date';
  }

  @override
  String get feedbackTaps => 'Die zuletzt angetippten Benachrichtigungen';

  @override
  String get feedbackTapsNone => 'Bisher keine.';

  @override
  String feedbackTapsKept(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Benachrichtigungen, ohne den Text der Notizen',
      one: '1 Benachrichtigung, ohne den Text der Notizen',
    );
    return '$_temp0';
  }

  @override
  String get feedbackNotes => 'Notizen als Paket';

  @override
  String get feedbackNotesHint => 'Wähle sie im Baum des Pakets.';

  @override
  String feedbackNotesPicked(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notizen',
      one: '1 Notiz',
    );
    return '$_temp0, $size';
  }

  @override
  String get feedbackPickNotes => 'Notizen wählen …';

  @override
  String get feedbackNotesTitle => 'Notizen für das Feedback';

  @override
  String get feedbackPreview => 'Vorschau: genau das wird gesendet';

  @override
  String feedbackPackAlong(String notes) {
    return 'Dazu als Datei: ein Paket mit $notes';
  }

  @override
  String get feedbackMail => 'Mail';

  @override
  String get feedbackShare => 'Teilen …';

  @override
  String get feedbackTextFirst => 'Schreib zuerst, was passiert ist.';

  @override
  String get feedbackTooLongForMail =>
      'Zu lang für einen Mail-Link. Teilen sendet alles.';

  @override
  String get feedbackPackNotInMail =>
      'Ein Mail-Link kann das Paket nicht mitnehmen. Teilen sendet es mit: Wähle dort deine Mail-App.';

  @override
  String get feedbackNotSent => 'Das Feedback wurde nicht geteilt.';

  @override
  String get feedbackNotSentTitle => 'Feedback nicht geteilt';

  @override
  String get undo => 'Rückgängig';

  @override
  String get undoNoteTrashed => 'In den Papierkorb verschoben';

  @override
  String get undoLineDeleted => 'Zeile gelöscht';

  @override
  String get undoEntryDeleted => 'Eintrag gelöscht';

  @override
  String get undoFrogTrashed => 'Frosch in den Papierkorb verschoben';

  @override
  String get undoRoutineTrashed => 'Routine in den Papierkorb verschoben';

  @override
  String get undoReminderTrashed => 'Erinnerung in den Papierkorb verschoben';

  @override
  String get undoPackFromRemoved => '„Von“ entfernt';

  @override
  String get undoSkipped => 'Ausgelassen';

  @override
  String get undoTomorrow => 'Stattdessen am Tag danach';

  @override
  String get linesRemoved => 'Entfernte Zeilen';

  @override
  String get selectNotes => 'Auswählen';

  @override
  String get selectNote => 'Diese Notiz auswählen';

  @override
  String get stopSelecting => 'Auswahl beenden';

  @override
  String get selectAll => 'Alle auswählen';

  @override
  String get selectNone => 'Keine auswählen';

  @override
  String notesSelected(int count) {
    return '$count ausgewählt';
  }

  @override
  String get leaveDiscardTitle => 'Änderungen verwerfen?';

  @override
  String get leaveDiscardBody =>
      'So lässt es sich nicht speichern; beim Verlassen geht es verloren.';

  @override
  String get leaveDiscard => 'Verwerfen';

  @override
  String get leaveKeepEditing => 'Weiter bearbeiten';

  @override
  String get backupOpenTitle => 'Notizen zurückholen';

  @override
  String get backupOpenIntro =>
      'Öffne eine Sicherung, um Notizen aus ihr zurückzuholen, etwa eine endgültig gelöschte Notiz oder eine frühere Fassung einer Liste. Sie kommen als Kopien in neue Bereiche; sonst ändert sich nichts.';

  @override
  String get backupOpen => 'Sicherung öffnen …';

  @override
  String get backupOpenPageTitle => 'Sicherung öffnen';

  @override
  String get backupOpenUnlockIntro =>
      'Öffne sie mit deiner Passphrase oder mit dem Wiederherstellungsschlüssel vom Wiederherstellungsblatt. Nichts wird wiederhergestellt: Du wählst die Notizen aus, die zurückkommen.';

  @override
  String get backupOpenStart => 'Öffnen';

  @override
  String get backupOpenWorking => 'Wird geöffnet … das dauert einen Moment.';

  @override
  String get backupNotOpened => 'Die Sicherung wurde nicht geöffnet.';

  @override
  String get backupNotOpenedTitle => 'Sicherung nicht geöffnet';

  @override
  String get backupOpenDamagedFix =>
      'Nichts wurde geändert; versuch eine ältere Sicherung.';

  @override
  String get backupNotesHint =>
      'Wähl die Notizen aus, die zurückkommen. Jede kommt als Kopie in einen neuen Bereich, mit ihren Dateien; die Notizen auf diesem Gerät bleiben, wie sie sind.';

  @override
  String backupNotesLocked(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Die Notizen von $count gesperrten Bereichen fehlen, bis du sie entsperrst.',
      one: 'Die Notizen eines gesperrten Bereichs fehlen, bis du ihn entsperrst.',
    );
    return '$_temp0';
  }

  @override
  String get backupNotesUnlock => 'Entsperren und zeigen';

  @override
  String get backupNotesUnlockTitle => 'Notizen gesperrter Bereiche zeigen';

  @override
  String get backupNoteTrashed => 'Im Papierkorb';

  @override
  String get backupSuffix => 'Sicherung';

  @override
  String get backupNoArea => 'Aus einer Sicherung';

  @override
  String get backupNotesNotAdded => 'Die Notizen wurden nicht hinzugefügt.';

  @override
  String get backupNotesNotAddedTitle => 'Notizen nicht hinzugefügt';

  @override
  String get backupAddDamagedCause =>
      'Die Sicherungsdatei hat sich geändert oder ließ sich seit dem Öffnen nicht mehr lesen.';

  @override
  String get backupAddDamagedFix =>
      'Nichts wurde hinzugefügt; öffne die Sicherung noch einmal.';

  @override
  String get tagsTitle => '#Wörter';

  @override
  String get tagsNone =>
      'Noch keine #Wörter. Ein Wort mit # davor in einer Notiz, etwa #garten oder #leben/gesundheit, erscheint hier.';

  @override
  String tagNotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notizen',
      one: '1 Notiz',
    );
    return '$_temp0';
  }

  @override
  String get tagUnfold => '#Wörter darunter zeigen';

  @override
  String get tagFold => '#Wörter darunter ausblenden';

  @override
  String get allTags => 'Alle #Wörter …';

  @override
  String get hiddenFromAi => 'Vor KI verborgen';

  @override
  String get hiddenFromAiByArea => 'Aus, über ihren Bereich verborgen';

  @override
  String get hiddenFromAiRefusedTitle => 'Vor KI verborgen';

  @override
  String hiddenFromAiRefusedBody(String names) {
    return '$names: vor KI verborgen. Was vor KI verborgen ist, geht an niemanden sonst. Zeige es zuerst der KI.';
  }

  @override
  String get hiddenFromAiShow => 'Der KI zeigen';

  @override
  String get file => 'Datei';

  @override
  String get attachFile => 'Datei anhängen …';

  @override
  String get attachmentTextFromComputer => 'Der Text folgt vom Computer.';

  @override
  String attachmentPages(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Seiten',
      one: '1 Seite',
    );
    return '$_temp0';
  }

  @override
  String openFile(String name) {
    return '$name öffnen';
  }

  @override
  String get fileRiskTitle => 'Diese Datei öffnen?';

  @override
  String fileRiskQuestion(String file) {
    return '„$file“ könnte ein Programm starten. Trotzdem öffnen?';
  }

  @override
  String fileRiskAppQuestion(String file) {
    return '„$file“ könnte eine App installieren. Trotzdem öffnen?';
  }

  @override
  String fileRiskAddedBy(String person) {
    return '$person hat sie angehängt.';
  }

  @override
  String get fileRiskOpen => 'Trotzdem öffnen';

  @override
  String get fileNotOpened => 'Ein Anhang wurde nicht geöffnet.';

  @override
  String get fileNotOpenedTitle => 'Anhang nicht geöffnet';

  @override
  String get fileNotHereCause => 'Der Anhang ist noch nicht auf diesem Gerät.';

  @override
  String get fileNotHereFix =>
      'Er kommt mit dem nächsten Synchronisieren; nichts geht verloren.';

  @override
  String get fileNoAppCause =>
      'Keine App auf diesem Gerät öffnet Dateien dieser Art.';

  @override
  String get fileNoAppFix =>
      'Installiere eine App dafür, oder öffne den Anhang am Computer.';

  @override
  String get fileNotAttached => 'Eine Datei wurde nicht angehängt.';

  @override
  String get fileNotAttachedTitle => 'Datei nicht angehängt';

  @override
  String get fileTooLargeCause =>
      'Sie ist größer als 256 MB, das Höchste für eine Datei.';

  @override
  String get fileUnreadableCause =>
      'Sie ließ sich auf diesem Gerät nicht lesen.';

  @override
  String get fileNotAttachedFix =>
      'Nichts wurde geschrieben; die Datei liegt noch, wo sie war.';

  @override
  String get removeFileKeepText => 'Anhang entfernen';

  @override
  String get removeFileQuestion => 'Diesen Anhang entfernen?';

  @override
  String get fileReadAgainFailed =>
      'Der Text eines Anhangs konnte nicht gelesen werden.';

  @override
  String get fileReadAgainFailedTitle => 'Anhang nicht gelesen';

  @override
  String get fileReadAgainCause =>
      'Dieser Anhang ließ sich auf diesem Gerät nicht lesen.';

  @override
  String get attachment => 'Anhang';

  @override
  String hiddenFromAiAreaFirst(String names) {
    return '$names: vor KI verborgen. Eine Notiz in einem Bereich, der vor KI verborgen ist, geht an niemanden sonst. Nimm die Markierung zuerst im Menü des Bereichs in der Bereichsliste ab.';
  }

  @override
  String get captureNotFiledHidden => 'Eine Notiz wurde nicht abgelegt.';

  @override
  String get captureNotFiledHiddenTitle => 'Notiz nicht abgelegt';

  @override
  String get captureNotFiledHiddenCause =>
      'Sie ist vor KI verborgen, und was vor KI verborgen ist, kommt in keinen geteilten Bereich.';

  @override
  String get captureNotFiledHiddenFix =>
      'Sie bleibt, wo sie war; nimm die Markierung ab und lege sie dann ab.';

  @override
  String get phoneAskTitle => 'Fragen';

  @override
  String get phoneAskHint => 'Frag etwas zu deinen Notizen';

  @override
  String get phoneAskButton => 'Fragen';

  @override
  String get phoneAskEarlier => 'Frühere Fragen';

  @override
  String get phoneAskStartOver => 'Neu beginnen';

  @override
  String phoneAskAsking(String provider) {
    return '$provider wird gefragt …';
  }

  @override
  String phoneAskAskingReading(String provider, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notizen',
      one: '1 Notiz',
    );
    return '$provider wird gefragt … $_temp0 gelesen';
  }

  @override
  String get phoneAskStop => 'Anhalten';

  @override
  String get phoneAskFailureDetails => 'Details';

  @override
  String get phoneAskUnreadyModelCause =>
      'Für Fragen ist auf diesem Telefon kein Modell angegeben.';

  @override
  String phoneAskUnreadyKeyCause(String provider) {
    return 'Für $provider ist auf diesem Telefon kein API-Schlüssel eingegeben.';
  }

  @override
  String phoneAskUnreadyUrlCause(String provider) {
    return 'Dieses Telefon darf $provider unter dieser Adresse nicht fragen.';
  }

  @override
  String phoneAskSends(String provider, String model) {
    return 'Fragen gehen von diesem Telefon an $provider, Modell $model. Nur was das Modell in deinen Notizen findet und liest, wird dorthin gesendet, nie was vor KI verborgen ist.';
  }

  @override
  String get phoneAskFromNotes => 'Aus diesen Notizen';

  @override
  String get phoneAskAlsoRead => 'Auch gelesen';

  @override
  String get phoneAskKeep => 'Als Notiz behalten';

  @override
  String get phoneAskKept => 'Als Notiz gespeichert';

  @override
  String phoneAskAddedTo(String title) {
    return 'Zu „$title“ hinzugefügt';
  }

  @override
  String get phoneAskNotShared => 'Die Antwort wurde nicht geteilt.';

  @override
  String get phoneAskNotSharedTitle => 'Antwort nicht geteilt';

  @override
  String get phoneAskShareNoApp => 'Keine App hier kann die Antwort annehmen.';

  @override
  String get phoneAskReport => 'Antwort melden';

  @override
  String get phoneAskNotReported => 'Die Antwort wurde nicht gemeldet.';

  @override
  String get phoneAskNotReportedTitle => 'Antwort nicht gemeldet';

  @override
  String get phoneAskReportNoApp =>
      'Keine Mail-App hier kann die Meldung annehmen.';

  @override
  String get phoneAskReportNoAppFix =>
      'Installiere eine Mail-App und melde die Antwort dann noch einmal.';

  @override
  String get phoneAskCut =>
      'Die Antwort wurde an ihrer Längengrenze abgeschnitten.';

  @override
  String get phoneAskUnchecked => 'Eine Quelle konnte nicht geprüft werden.';

  @override
  String phoneAskUnreadyCause(String provider) {
    return '$provider ist auf diesem Telefon noch nicht eingerichtet.';
  }

  @override
  String get phoneAskUnreadyFix =>
      'Richte ihn unter Anbieter, dem Zahnrad oben in Fragen, ein.';

  @override
  String get phoneAskUnreadyModel =>
      'Gib unter Anbieter, dem Zahnrad oben in Fragen, ein Modell an.';

  @override
  String get phoneAskUnreadyKey =>
      'Gib unter Anbieter, dem Zahnrad oben in Fragen, den API-Schlüssel ein.';

  @override
  String get phoneAskUnreadyUrl =>
      'Nutze unter Anbieter, dem Zahnrad oben in Fragen, eine https://-Adresse; http:// nur auf diesem Telefon oder im Heimnetz.';

  @override
  String get phoneAskSwitch => 'Fragen (experimentell)';

  @override
  String get phoneAskSwitchDetail =>
      'Fragen auf der Startseite, das den Anbieter, den du hier eingibst, zu deinen Notizen fragt, und Adresse von Hand auf der Seite Synchronisieren. Eine schon eingetippte Adresse bleibt, und die Synchronisierung versucht sie weiter.';

  @override
  String get phoneAskProvider => 'Anbieter';

  @override
  String get phoneAskSetUp => 'Anbieter einrichten';

  @override
  String get phoneAskBotIntro =>
      'Fragen fragt einen Anbieter deiner Wahl zu deinen Notizen, mit deinem eigenen API-Schlüssel. Old Brain Fix stellt kein Modell und kein Konto.';

  @override
  String get phoneAskBotAnthropic => 'Anthropic (Claude)';

  @override
  String get phoneAskBotOpenai =>
      'OpenAI-kompatibel: DeepSeek, OpenRouter, Ollama, LM Studio und andere';

  @override
  String get phoneAskBotUrl => 'Basis-URL';

  @override
  String get phoneAskBotUrlDetail =>
      'Leer fragt Ollama auf diesem Telefon. Ein Modell auf deinem Computer erreichst du über seine Adresse im Heimnetz, etwa http://192.168.1.20:11434/v1.';

  @override
  String get phoneAskBotUrlBad =>
      'Nutze eine https://-Adresse; http:// nur auf diesem Telefon oder im Heimnetz.';

  @override
  String get phoneAskBotModel => 'Modell';

  @override
  String get phoneAskBotModelHint => 'Etwa deepseek-chat oder llama3.2';

  @override
  String get phoneAskBotKey => 'API-Schlüssel';

  @override
  String get phoneAskBotKeyNone => 'Für ein Modell im Heimnetz keiner nötig';

  @override
  String get phoneAskBotKeyShow => 'Schlüssel zeigen';

  @override
  String get phoneAskBotKeyHide => 'Schlüssel verbergen';

  @override
  String get phoneAskBotKeyStays =>
      'Der Schlüssel bleibt auf diesem Telefon, in seinem sicheren Speicher: Er wird nicht synchronisiert und steht in keiner Sicherung.';

  @override
  String get phoneAskBotThinks => 'Das Modell nachdenken lassen';

  @override
  String get phoneAskBotThinksDetail =>
      'Aus bittet das Modell, ohne vorheriges Nachdenken zu antworten. Ein Modell, das immer nachdenkt, etwa qwen3:4b, denkt trotzdem nach.';

  @override
  String get phoneAskBotChangesContext =>
      'Änderungen brauchen einen Kontext von 16384 Token oder mehr. Starte Ollama mit OLLAMA_CONTEXT_LENGTH=16384: sein Standard von 4096 schneidet die Anfrage ab, und das Modell erledigt dann nichts.';

  @override
  String get phoneAskReadOnly => 'Nur lesen';

  @override
  String get phoneAskMayChange => 'Darf Notizen ändern';

  @override
  String get phoneAskModelOther => 'Anderes Modell …';

  @override
  String get phoneAskModelNoneYet => 'Keins';

  @override
  String get phoneAskChangesWaiting =>
      'Weitere Änderungen von Fragen warten in dieser Unterhaltung';

  @override
  String get phoneAskChangesShow => 'Zeigen';

  @override
  String phoneAskChanged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Änderungen, bleiben erst, wenn du sie annimmst',
      one: '1 Änderung, bleibt erst, wenn du sie annimmst',
    );
    return '$_temp0';
  }

  @override
  String get phoneAskInspect => 'Ansehen';

  @override
  String get phoneAskInspectClose => 'Zuklappen';

  @override
  String phoneAskShowAll(int count) {
    return 'Alles zeigen (noch $count Zeilen)';
  }

  @override
  String phoneAskFolded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unveränderte Zeilen',
      one: '1 unveränderte Zeile',
    );
    return '… $_temp0';
  }

  @override
  String get phoneAskEditStays =>
      'Das hast du nach Fragen selbst geändert. Deine Änderung bleibt.';

  @override
  String phoneAskAlsoAccepts(String names) {
    return 'Annehmen behält auch: $names';
  }

  @override
  String phoneAskAlsoRejects(String names) {
    return 'Ablehnen verwirft auch: $names';
  }

  @override
  String get phoneAskOtherChanges =>
      'Weitere Änderungen von Fragen, die warten';

  @override
  String get phoneAskReviewAccept => 'Annehmen';

  @override
  String get phoneAskReviewReject => 'Ablehnen';

  @override
  String get phoneAskAccepted => 'Die Änderungen von Fragen wurden übernommen.';

  @override
  String get phoneAskRejected =>
      'Die Änderungen von Fragen wurden abgelehnt; nichts wurde behalten.';

  @override
  String get phoneAskFieldPlace => 'Bereich oder Thema';

  @override
  String get phoneAskFieldMerged => 'Zusammengeführt in';

  @override
  String get phoneAskReviewLocked => 'In einem gesperrten Bereich';

  @override
  String get phoneAskKindNoteAdded => 'Neue Notizen';

  @override
  String get phoneAskKindNoteFiled => 'Einsortierte Notizen';

  @override
  String get phoneAskKindNoteMerged => 'Zusammengeführte Notizen';

  @override
  String get phoneAskKindNoteTrashed => 'In den Papierkorb gelegte Notizen';

  @override
  String get phoneAskKindNoteRestored => 'Wiederhergestellte Notizen';

  @override
  String get phoneAskKindNoteText => 'Geänderte Texte';

  @override
  String get phoneAskKindNoteImportance => 'Geänderte Wichtigkeit';

  @override
  String get phoneAskKindList => 'Geänderte Checklisten und Einkaufslisten';

  @override
  String get phoneAskKindLogin => 'Geänderte Zugänge';

  @override
  String get phoneAskKindFrog => 'Geänderte Frösche';

  @override
  String get phoneAskKindRoutine => 'Geänderte Routinen und Erinnerungen';

  @override
  String get phoneAskKindPlace => 'Geänderte Bereiche und Themen';

  @override
  String get phoneAskKindOther => 'Andere Änderungen';

  @override
  String get phoneAskBotNotSaved =>
      'Der Anbieter konnte auf diesem Telefon nicht gespeichert werden.';

  @override
  String get phoneAskConsentTitle => 'Vor deiner ersten Frage';

  @override
  String phoneAskConsentIntro(String provider, String model, String url) {
    return 'Deine Fragen gehen von diesem Telefon an $provider, Modell $model, unter $url.';
  }

  @override
  String phoneAskConsentWhat(String provider) {
    return 'Was $provider erhält:';
  }

  @override
  String get phoneAskConsentQuestion =>
      'Deine Frage und, wenn du weiterfragst, die Fragen und Antworten davor.';

  @override
  String get phoneAskConsentNames =>
      'Die Namen deiner Bereiche, Themen und #Wörter.';

  @override
  String get phoneAskConsentRoutines =>
      'Deine Routinen und Erinnerungen mit ihren Erledigt-Haken, wenn das Modell sie auflistet.';

  @override
  String get phoneAskConsentFound =>
      'Die Titel und kurze Auszüge der Notizen, die seine Suchen finden.';

  @override
  String get phoneAskConsentRead =>
      'Die Notizen, die es ganz liest, mit ihren Abschnitten, Transkripten, Fototexten, Anhangtexten und ihrem Erfassungskontext (wann und wo eine Notiz erfasst wurde, der Kalendertermin und das Bluetooth-Gerät).';

  @override
  String phoneAskConsentNever(String provider) {
    return 'Nichts, was vor KI verborgen ist, wird gesendet, nicht einmal als Anzahl. $provider behandelt, was es erhält, nach seinen eigenen Bedingungen; Old Brain Fix und sein Entwickler erhalten nichts.';
  }

  @override
  String get phoneAskConsentAgain =>
      'Nichts wird gesendet, bevor du es erlaubst. Gibst du einen anderen Anbieter, eine andere Adresse oder ein anderes Modell ein, fragt dieses Telefon dich noch einmal.';

  @override
  String get phoneAskAllow => 'Erlauben';

  @override
  String get phoneAskFailedTitle => 'Nicht beantwortet';

  @override
  String phoneAskKeyRefused(String provider) {
    return '$provider hat den API-Schlüssel abgelehnt.';
  }

  @override
  String get phoneAskKeyFix =>
      'Prüfe den API-Schlüssel unter Anbieter, dem Zahnrad oben in Fragen.';

  @override
  String phoneAskProviderFailed(String provider) {
    return '$provider hat mit einem Fehler geantwortet.';
  }

  @override
  String get phoneAskProviderFix =>
      'Prüfe den Namen des Modells unter Anbieter, dem Zahnrad oben in Fragen, oder frag später noch einmal.';

  @override
  String phoneAskNoReply(String provider) {
    return 'Von $provider kam keine Antwort.';
  }

  @override
  String get phoneAskNoReplyFix =>
      'Prüfe das Netz dieses Telefons und die Adresse des Anbieters unter Anbieter, dem Zahnrad oben in Fragen, dann frag noch einmal.';

  @override
  String phoneAskUnreadable(String provider) {
    return 'Die Antwort von $provider war nicht lesbar.';
  }

  @override
  String get phoneAskUnreadableFix =>
      'Prüfe, ob die Basis-URL unter Anbieter, dem Zahnrad oben in Fragen, zu einer OpenAI-kompatiblen API führt.';

  @override
  String get phoneAskTooManyRounds =>
      'Das Modell hat zu lange gesucht, ohne zu antworten.';

  @override
  String get phoneAskNarrowerFix => 'Stell eine engere Frage.';

  @override
  String get phoneAskRefused => 'Das Modell hat diese Frage nicht beantwortet.';

  @override
  String get phoneAskOtherWordsFix => 'Stell sie mit anderen Worten.';

  @override
  String get phoneAskStopped => 'Die Frage wurde angehalten.';

  @override
  String get phoneAskAgainFix => 'Frag noch einmal.';

  @override
  String get phoneAskUnknown => 'Die Frage brach ohne Antwort ab.';

  @override
  String get handAddressLabel => 'Adresse von Hand';

  @override
  String get handAddressHelp =>
      'Für ein VPN wie Tailscale: sein Name oder seine Adresse dort, etwa desk.tail1234.ts.net, bei Bedarf mit :Port. Versucht, wenn dieses Netz es nicht findet.';

  @override
  String get handAddressInvalid =>
      'Keine Adresse. Gib einen Namen oder eine IP-Adresse ein, bei Bedarf mit :Port.';

  @override
  String get handAddressBadPort =>
      'Der Port muss eine Zahl von 1 bis 65535 sein.';

  @override
  String pdfPageOf(int page, int pages) {
    return 'Seite $page von $pages';
  }

  @override
  String get openInOtherApp => 'In anderer App öffnen';

  @override
  String get grammarsTitle => 'Codesprachen';

  @override
  String get grammarsOpen => 'Codesprachen …';

  @override
  String get grammarsHint =>
      'Füge eine Sublime-Syntaxdatei (.sublime-syntax) hinzu, um Code in einer weiteren Sprache einzufärben. Sie färbt Code auf all deinen Geräten, nur für dich.';

  @override
  String get grammarAdd => 'Grammatik hinzufügen …';

  @override
  String grammarInPlaceOf(String name) {
    return 'Ersetzt die eingebaute Grammatik für $name';
  }

  @override
  String get grammarRemove => 'Entfernen';

  @override
  String grammarRefused(String file, String reason) {
    return '$file wurde nicht hinzugefügt: $reason';
  }

  @override
  String get spotNext => 'Weiter';

  @override
  String get spotSkip => 'Überspringen';

  @override
  String get spotDone => 'Verstanden';

  @override
  String get spotNoMoreTips => 'Keine Tipps mehr';

  @override
  String get settingsShowTips => 'Tipps wieder zeigen';

  @override
  String get settingsShowTipsDone => 'Jede Seite zeigt ihre Tipps wieder.';

  @override
  String get settingsTips => 'Tipps';

  @override
  String get settingsTipsSwitch => 'Tipps zeigen';

  @override
  String get settingsTipsSwitchDetail =>
      'Jede Seite erklärt ihre Schaltflächen einmal.';

  @override
  String get spotAgendaToday =>
      'Unter Heute steht, was fällig ist; hake es ab, sobald es erledigt ist.';

  @override
  String get spotAgendaUnsorted =>
      'Noch nicht abgelegte Notizen warten hier unsortiert, bis du sie sortierst.';

  @override
  String get spotAgendaAdd =>
      '+ legt eine neue Erinnerung oder Routine an, in Erweitert auch eine Einheit.';

  @override
  String get spotAgendaQuiet =>
      'Heute ruhig: Bis Mitternacht klingelt nichts, und alles bleibt zu sehen.';

  @override
  String get spotAgendaFold =>
      'Ein Tipp auf einen Tag klappt ihn ein oder auf; spätere Tage beginnen eingeklappt.';

  @override
  String get spotAgendaProfile =>
      'Dein Bild öffnet dein Profil, mit Einstellungen, Synchronisieren und Sicherungen.';

  @override
  String get spotCaptureNudge =>
      'Jeder Knopf speichert die Notiz, und dann erinnert dich ein Stupser ans Sortieren.';

  @override
  String get spotCaptureMore =>
      '„Im Editor öffnen“ speichert die Notiz und öffnet sie im vollen Editor.';

  @override
  String get captureOpenInEditor => 'Im Editor öffnen';

  @override
  String get spotEditorKind =>
      'Die Art macht aus dieser Notiz eine Checkliste, eine Einkaufsliste und mehr.';

  @override
  String get spotEditorPlace =>
      'Hier legst du die Notiz in einem Bereich oder Thema ab.';

  @override
  String get spotEditorRemind =>
      'Unter „+“ richtet „Erinnere mich …“ eine Erinnerung oder Routine für diese Notiz ein.';

  @override
  String get spotEditorCodeLanguage =>
      'Hier wählst du auch die Sprache, nach der dieser Code-Text eingefärbt wird.';

  @override
  String get spotEditorLinkedFrom =>
      '„Verlinkt von“ nennt die Notizen, deren Links zu dieser führen.';

  @override
  String get spotEditorAddPart =>
      'Teil hinzufügen setzt Neues unter die Notiz, mit eigener Zeit.';

  @override
  String get spotAreaSearch => 'Die Suche findet die hier abgelegten Notizen.';

  @override
  String get spotAreaAdd =>
      '„+“ legt eine neue Notiz oder Liste an, gleich hier abgelegt.';

  @override
  String get spotCardsView =>
      'Dies schaltet die Karten zwischen Kompaktansicht und Detailansicht um.';

  @override
  String get spotUnsortedCard =>
      'Sortiere jede Notiz: ablegen, zusammenführen oder eine Erinnerung geben.';

  @override
  String get spotRoutineSentence =>
      'Schreib, wann sie fällig ist, etwa „jeden Montag um 08:00“.';

  @override
  String get spotRoutineTimes =>
      'Füge eine Uhrzeit hinzu; ohne eine ist sie den ganzen Tag fällig.';

  @override
  String get spotRoutineHeadsUps =>
      'Eine Vorwarnung meldet sich vorher, etwa 20 Min. davor.';

  @override
  String get spotRoutineRing =>
      'Der Ton dieser Routine auf Android und dem Desktop; ein iPhone nutzt vorerst seinen.';

  @override
  String get spotRoutineOwnSound =>
      'Eine Tondatei oder Aufnahme unter 30 Sekunden, mit der diese Routine klingelt.';

  @override
  String get spotRoutineSave =>
      'Speichern behält den Zeitplan; Zurück speichert ihn auch.';

  @override
  String get spotSettingsSearch =>
      'Die Suche findet jede Einstellung über ein Wort darin.';

  @override
  String get spotSettingsShowTips =>
      '„Tipps wieder zeigen“ holt auf diesem Gerät alle Tipps zurück.';

  @override
  String get spotSettingsFeatures =>
      'Einfach oder Erweitert: Erweitert legt auch Strichlisten, Einheiten, Frösche und Themen an.';

  @override
  String get spotSettingsGrammar =>
      '„Grammatik hinzufügen …“ färbt Code in einer weiteren Sprache ein, auf all deinen Geräten.';

  @override
  String get spotSettingsTipsSwitch =>
      'Ausgeschaltet zeigt keine Seite einen Tipp; „Keine Tipps mehr“ tut dasselbe.';

  @override
  String get spotEditorFavourite =>
      'Steht Favorit auf Ein, erscheint diese Notiz in den Favoriten auf der Startseite.';

  @override
  String get spotEditorFormatBar =>
      'Beim Schreiben färbt, verdeckt und zeichnet die Formatleiste über der Tastatur und fügt Bilder ein.';

  @override
  String get spotEditorLoginCode =>
      'Scanne hier den QR-Code der Website; dann steht der aktuelle Einmalcode zum Kopieren da.';

  @override
  String get spotSelectionAll =>
      '„Alle auswählen“ wählt jede Karte dieser Liste aus, um mit allen zugleich etwas zu tun.';

  @override
  String get spotSettingsPasswords =>
      'Hier füllen deine Zugänge Passwörter in anderen Apps aus, und Websites speichern Passkeys darin.';

  @override
  String get spotSettingsPasswordsSave =>
      'Nach einer Anmeldung in einer anderen App legt Speichern ihr Passwort in einen Zugang.';

  @override
  String get spotSettingsDateStyle =>
      'Schreibt jedes Datum in Zahlen nach deiner Wahl, auf allen deinen Geräten.';

  @override
  String get spotSettingsSnoozeLevel =>
      'Etwas auf den Abend verschoben? Längere Später-Zeiten ersparen dir, es jede Stunde wieder zu verschieben.';

  @override
  String get spotCalendarAgenda =>
      'Zeigt die Termine deines Kalenders bei deinen Routinen in der Agenda.';

  @override
  String get spotEditorShowFormatted =>
      'Zeigt den aus einem Dokument gelesenen Text mit Überschriften, Fett und Listen.';

  @override
  String get spotEditorRichPaste =>
      'Aus Word, Teams oder einer Webseite eingefügter Text behält Überschriften, Fett, Listen und Tabellen.';

  @override
  String get editorUndo => 'Rückgängig';

  @override
  String get editorRedo => 'Wiederholen';

  @override
  String get revertAllChanges => 'Alle Änderungen zurücknehmen';

  @override
  String get revertAllQuestion => 'Alle Änderungen zurücknehmen?';

  @override
  String get revertAllBody =>
      'Die Notiz wird wieder so, wie sie beim Öffnen war. „Wiederholen“ holt die Änderungen einzeln zurück.';

  @override
  String get revertAllConfirm => 'Zurücknehmen';

  @override
  String get recordingPause => 'Aufnahme nach einer Pause beenden';

  @override
  String get recordingPauseDetail =>
      'Beendet eine Sprachaufnahme von selbst, wenn du so lange nichts gesagt hast, und behält sie wie „Beenden“. Aus: Pausen zählen nicht.';

  @override
  String get recordingPauseOff => 'Aus';

  @override
  String recordingPauseSeconds(int seconds) {
    return '$seconds Sek.';
  }

  @override
  String get jobsTitle => 'Im Hintergrund';

  @override
  String get jobsNone => 'Im Hintergrund läuft nichts.';

  @override
  String jobsSince(String time) {
    return 'Seit $time';
  }

  @override
  String get jobsAbort => 'Abbrechen';

  @override
  String get jobsStopping => 'Wird angehalten …';

  @override
  String get jobsPause => 'Pausieren';

  @override
  String get jobsResume => 'Fortsetzen';

  @override
  String get jobsPaused => 'Pausiert';

  @override
  String get jobsPausing => 'Wird pausiert …';

  @override
  String get jobsStopped => 'Angehalten';

  @override
  String get jobsSync => 'Synchronisierung mit einem Gerät';

  @override
  String jobsSyncWith(String who) {
    return 'Synchronisierung · $who';
  }

  @override
  String get jobsSyncAbort =>
      'Die laufende Synchronisierung endet zuerst. Danach gibt es keine Synchronisierung damit, bis du „Jetzt synchronisieren“ tippst oder die App neu startet.';

  @override
  String get jobsSyncStopped =>
      'Angehalten: keine Synchronisierung damit bis „Jetzt synchronisieren“ oder zum nächsten Start.';

  @override
  String jobsImport(String name) {
    return 'Import von $name';
  }

  @override
  String get jobsImportAbort => 'Die bisher importierten Notizen bleiben.';

  @override
  String jobsImportStopped(int done, int count) {
    return 'Angehalten: $done von $count importiert';
  }

  @override
  String get jobsImportEnded => 'Import angehalten.';

  @override
  String get jobsTranscripts => 'Aufnahmen werden transkribiert';

  @override
  String get jobsPhotoTexts => 'Text in Fotos wird gelesen';

  @override
  String get jobsAttachmentTexts => 'Angehängte Dateien werden gelesen';

  @override
  String jobsRead(int done, int count) {
    return '$done von $count';
  }

  @override
  String get jobsReadAbort =>
      'Was gerade gelesen wird, endet zuerst. Die übrigen warten bis zum nächsten Start.';

  @override
  String get jobsReadStopped =>
      'Angehalten: Die übrigen warten bis zum nächsten Start.';

  @override
  String get jobsModelDownload => 'Das Sprachmodell wird heruntergeladen';

  @override
  String get jobsModelCopy => 'Das Sprachmodell wird kopiert';

  @override
  String get jobsModelStopped =>
      'Angehalten. Die Einstellungen bieten das Sprachmodell wieder an.';

  @override
  String jobsAreaDeletion(String name) {
    return 'Der Bereich $name wird gelöscht';
  }

  @override
  String get jobsAreaAbort =>
      'Die bisher verschobenen Notizen bleiben, wo sie hingingen. Der Bereich bleibt mit den übrigen.';

  @override
  String jobsAreaStopped(int moved, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Angehalten: $moved von $count Notizen verschoben',
      one: 'Angehalten: $moved von 1 Notiz verschoben',
    );
    return '$_temp0';
  }

  @override
  String get jobsTrashEmptying => 'Der Papierkorb wird geleert';

  @override
  String get jobsMail => 'Mails werden abgeholt';

  @override
  String jobsMailFetched(int done, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$done von $count Mails',
      one: '$done von 1 Mail',
    );
    return '$_temp0';
  }

  @override
  String get jobsMailAbort =>
      'Die schon abgeholten Mails bleiben Notizen; die anderen bleiben für das nächste Abholen im Postfach.';

  @override
  String jobsMailStopped(int done, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Angehalten: $done von $count Mails abgeholt',
      one: 'Angehalten: $done von 1 Mail abgeholt',
    );
    return '$_temp0';
  }

  @override
  String get loginCover => 'verdecken';

  @override
  String get loginAddresses => 'Adressen';

  @override
  String get loginAddressesHint =>
      'Eine je Zeile: eine Webadresse, eine Domain oder eine App als androidapp:// mit ihrem Paket.';

  @override
  String get loginUsername => 'Benutzername';

  @override
  String get loginPassword => 'Passwort';

  @override
  String get loginOneTimeCode => 'Einmalcode';

  @override
  String get loginOneTimeCodeNotSet => 'Nicht eingerichtet';

  @override
  String loginCodeLeft(int seconds) {
    return 'noch $seconds s';
  }

  @override
  String get loginCodeUnusable =>
      'Eingerichtet, aber daraus lässt sich kein Code berechnen.';

  @override
  String get loginCodeScan => 'QR-Code scannen';

  @override
  String get loginCodePicture => 'QR-Code aus einem Bild';

  @override
  String get loginCodePaste => 'Link einfügen';

  @override
  String get loginCodeHint =>
      'Der otpauth://-Link der Website oder nur der geheime Schlüssel, wie sie ihn zeigt.';

  @override
  String get loginCodeRemoveTitle => 'Einmalcode entfernen?';

  @override
  String get loginCodeRemoveText =>
      'Dieser Zugang zeigt dann keine Codes mehr. Die Website verlangt beim Anmelden weiter einen, bis die Anmeldung in zwei Schritten dort ausgeschaltet ist. Der Verlauf der Notiz behält den alten Schlüssel.';

  @override
  String get loginCodeNotALink =>
      'Das ist weder ein otpauth://-Link noch ein geheimer Schlüssel.';

  @override
  String get loginCodeCounterBased =>
      'Das ist ein zählerbasierter Code (HOTP). Nur Codes, die sich mit der Zeit ändern (TOTP), werden unterstützt.';

  @override
  String get loginCodeUnknownKind =>
      'Aus einem otpauth://-Link dieser Art lässt sich kein Code berechnen.';

  @override
  String get loginCodeSecret =>
      'Der geheime Schlüssel fehlt oder ist kein Base32: Buchstaben A bis Z und Ziffern 2 bis 7.';

  @override
  String get loginCodeAlgorithm =>
      'Der Link nennt ein anderes Hashverfahren als SHA1, SHA256 und SHA512.';

  @override
  String get loginCodeDigits =>
      'Der Link verlangt Codes, die nicht 6 oder 8 Ziffern haben.';

  @override
  String get loginCodePeriod =>
      'Der Link verlangt Codes, die nicht 1 bis 300 Sekunden gelten.';

  @override
  String get loginHasPasskey => 'Hat einen Passkey';

  @override
  String get loginEmpty => 'Leer';

  @override
  String get loginCopy => 'Kopieren';

  @override
  String get loginChange => 'Ändern';

  @override
  String loginCopiedClears(int seconds) {
    return 'Kopiert. Die Zwischenablage wird in $seconds Sekunden geleert.';
  }

  @override
  String get loginShowPassword => 'Passwort anzeigen';

  @override
  String get loginHidePassword => 'Passwort verbergen';

  @override
  String get loginGenerate => 'Passwort erzeugen';

  @override
  String get loginGenerateLength => 'Länge';

  @override
  String get loginGenerateLetters => 'Buchstaben';

  @override
  String get loginGenerateDigits => 'Ziffern';

  @override
  String get loginGenerateSigns => 'Sonderzeichen';

  @override
  String get loginGenerateKept =>
      'Verwenden ersetzt das Passwort. Das alte bleibt im Verlauf der Notiz.';

  @override
  String get loginGenerateAgain => 'Ein anderes';

  @override
  String get loginGenerateUse => 'Dieses Passwort verwenden';

  @override
  String get makeLogin => 'Zugang anlegen…';

  @override
  String get makeLoginTitle => 'Zugang anlegen';

  @override
  String get makeLoginText =>
      'Jedes Feld bietet die Zeilen dieser Notiz an. Wähle eine oder tippe.';

  @override
  String get makeLoginAddress => 'Webadresse';

  @override
  String get makeLoginLines => 'Zeilen der Notiz';

  @override
  String get passwordsAreaName => 'Passwörter';

  @override
  String get passwordsAreaOfferTitle => 'Ein Bereich für deine Passwörter?';

  @override
  String get passwordsAreaOfferText =>
      'Ein Bereich namens Passwörter hält deine Zugänge beisammen, mit der Bereichssperre gesperrt und vor KI verborgen. Dieser Zugang kommt hinein.';

  @override
  String get passwordsAreaMake => 'Bereich Passwörter anlegen';

  @override
  String get passwordsAreaLocked =>
      'Der Bereich Passwörter ist angelegt und gesperrt.';

  @override
  String get passwordsAreaMadeTitle => 'Bereich Passwörter angelegt';

  @override
  String get passwordsAreaNotLocked =>
      'Er ist vor KI verborgen, aber nicht gesperrt, da noch keine PIN gesetzt ist. Zum Sperren schalte ihn unter Einstellungen, Privatsphäre, Bereichssperren ein: Dort wird zuerst eine neue PIN festgelegt.';

  @override
  String get importPasswords => 'Passwörter importieren';

  @override
  String get importPasswordsDetail =>
      'Jede Zeile eines CSV-Exports von Chrome, Google Passwortmanager, Apple Passwörter, Firefox, Bitwarden oder KeePass wird ein Zugang in einem neuen Bereich.';

  @override
  String get importMail => 'Mail';

  @override
  String get importMailDetail =>
      'Mails, die du an ein eigenes Postfach weiterleitest, kommen als Notizen in den Bereich „Mail“.';

  @override
  String get mailboxMenu => 'Postfach…';

  @override
  String get mailboxTitle => 'Postfach';

  @override
  String get mailboxIntro =>
      'Leite die Mails, die du behalten willst, an ein Postfach mit IMAP oder POP3 weiter. Jede abgeholte Mail wird eine Notiz im Bereich „Mail“. Die Einrichtung geht an alle deine eigenen Geräte; jedes holt selbst ab.';

  @override
  String get mailboxProtocol => 'So wird das Postfach erreicht';

  @override
  String get mailboxImap => 'IMAP';

  @override
  String get mailboxPop3 => 'POP3';

  @override
  String get mailboxPop3Deletes =>
      'Jede abgeholte Mail wird aus dem Postfach gelöscht, sobald ihre Notiz gespeichert ist.';

  @override
  String get mailboxAfterFetch => 'Nach dem Abholen';

  @override
  String get mailboxAfterMove => 'In „Old Brain Fix“ verschieben';

  @override
  String get mailboxAfterDelete => 'Löschen';

  @override
  String get mailboxHost => 'Server';

  @override
  String get mailboxHostHint => 'imap.example.org';

  @override
  String get mailboxPort => 'Port';

  @override
  String get mailboxUsername => 'Benutzername';

  @override
  String get mailboxPassword => 'Passwort';

  @override
  String get mailboxPasswordHelp =>
      'Ein App-Passwort, wo dein Anbieter eines anbietet.';

  @override
  String get mailboxPasswordKept =>
      'Ein Passwort ist gespeichert. Lass das Feld leer, um es zu behalten.';

  @override
  String get mailboxRefused =>
      'Fülle Server und Benutzernamen aus; der Port ist eine Zahl von 1 bis 65535.';

  @override
  String get mailboxSaved => 'Gespeichert.';

  @override
  String get mailboxFetchNow => 'Jetzt abholen';

  @override
  String get mailboxFetching => 'Wird abgeholt …';

  @override
  String get mailboxRemove => 'Postfach entfernen…';

  @override
  String get mailboxRemoveTitle => 'Postfach entfernen?';

  @override
  String get mailboxRemoveAsk =>
      'Keines deiner Geräte holt dann noch daraus ab, und sein Passwort wird vergessen. Der Bereich „Mail“, seine Notizen und die Mails im Postfach bleiben.';

  @override
  String mailboxLast(String time) {
    return 'Zuletzt abgeholt um $time';
  }

  @override
  String get mailFetchedNone => 'Keine neuen Mails.';

  @override
  String mailFetchedTaken(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Mails wurden Notizen.',
      one: '1 Mail wurde eine Notiz.',
    );
    return '$_temp0';
  }

  @override
  String mailFetchedHeld(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Mails waren schon Notizen.',
      one: '1 Mail war schon eine Notiz.',
    );
    return '$_temp0';
  }

  @override
  String mailFetchedTooLarge(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Mails sind zu groß und bleiben im Postfach.',
      one: '1 Mail ist zu groß und bleibt im Postfach.',
    );
    return '$_temp0';
  }

  @override
  String mailFetchedFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Mails ließen sich nicht lesen und bleiben im Postfach.',
      one: '1 Mail ließ sich nicht lesen und bleibt im Postfach.',
    );
    return '$_temp0';
  }

  @override
  String mailFetchedLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Mails warten auf das nächste Abholen.',
      one: '1 Mail wartet auf das nächste Abholen.',
    );
    return '$_temp0';
  }

  @override
  String get mailFetchFailed =>
      'Das Abholen ist fehlgeschlagen. Die Mails bleiben für das nächste Mal im Postfach.';

  @override
  String get mailProblemNotSetUp =>
      'Kein Postfach mit Passwort ist eingerichtet.';

  @override
  String get mailProblemArea =>
      'Dieses Gerät darf im Bereich „Mail“ nicht schreiben.';

  @override
  String get mailProblemUnreachable =>
      'Der Server ist nicht erreichbar. Prüfe Server, Port und Verbindung.';

  @override
  String get mailProblemCertificate =>
      'Dem Zertifikat des Servers wird nicht vertraut.';

  @override
  String get mailProblemLogin =>
      'Der Server hat Benutzernamen oder Passwort abgelehnt.';

  @override
  String get mailProblemServer => 'Der Server hat einen Befehl abgelehnt.';

  @override
  String mailServerSaid(String said) {
    return 'Der Server meldet: $said';
  }

  @override
  String get secretShow => 'Eingabe anzeigen';

  @override
  String get secretHide => 'Eingabe verbergen';

  @override
  String get importPasswordsReading => 'Die Passwörter werden gelesen …';

  @override
  String importPasswordsSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Zeilen wurden übersprungen:',
      one: '1 Zeile wurde übersprungen:',
    );
    return '$_temp0';
  }

  @override
  String importPasswordsSkippedDetails(int noSecret, int notLogin) {
    return 'Kein Passwort und keine Adresse: $noSecret\nKein Zugang, etwa eine Notiz: $notLogin';
  }

  @override
  String get importPasswordsNothing =>
      'Kein Passwort zum Importieren gefunden.';

  @override
  String get importPasswordsNothingCause =>
      'Die Datei enthält keine Zeile mit einem Passwort oder einer Adresse; Zeilen anderer Art, etwa Notizen, werden übersprungen.';

  @override
  String get importPasswordsNothingFix =>
      'Exportiere die Passwörter erneut und wähle diese Datei. Es wurde nichts geändert.';

  @override
  String get importPasswordsNotExport =>
      'Diese Datei ist kein Passwort-Export.';

  @override
  String get importPasswordsNotExportCause =>
      'Ihre erste Zeile nennt keine der Spalten, die Chrome, Google Passwortmanager, Apple Passwörter, Firefox, Bitwarden, KeePassXC oder KeePass schreiben, oder sie ist größer als 16 MB.';

  @override
  String get importPasswordsNotExportFix =>
      'Exportiere die Passwörter aus einem davon als CSV-Datei und wähle diese Datei. Es wurde nichts geändert.';

  @override
  String get importPasswordsFailed =>
      'Die Passwörter konnten nicht importiert werden.';

  @override
  String get importPasswordsFailedCause =>
      'Die Datei konnte nicht gelesen werden.';

  @override
  String get importPasswordsFailedFix =>
      'Es wurde nichts importiert. Speichere die Datei auf dem Telefon und importiere sie von dort.';

  @override
  String get passwordsImportOfferTitle =>
      'Diesen Bereich sperren und vor KI verbergen?';

  @override
  String passwordsImportOfferText(String area) {
    return 'Der Bereich $area enthält die importierten Zugänge. Mit der Bereichssperre öffnet er sich nur mit der PIN, und keine KI liest ihn.';
  }

  @override
  String get passwordsImportOfferMake => 'Sperren und verbergen';

  @override
  String get passwordsImportLocked =>
      'Der Bereich ist gesperrt und vor KI verborgen.';

  @override
  String get passwordsImportHiddenTitle => 'Bereich vor KI verborgen';

  @override
  String loginSecretsTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Passwörter und Einmalcodes von $count Zugängen mitgeben?',
      one: 'Passwort und Einmalcode von 1 Zugang mitgeben?',
    );
    return '$_temp0';
  }

  @override
  String get loginSecretsText =>
      'Ohne sie geht ein Zugang mit Name, Benutzername und Adressen.';

  @override
  String get loginSecretsNo => 'Nein';

  @override
  String get loginSecretsInclude => 'Mitgeben';

  @override
  String get legacyTitle => 'Nachlasskontakte';

  @override
  String get backupLegacyIntro =>
      'Menschen, denen du vertraust, können deine Sicherungen öffnen, wenn du nicht mehr da bist: jeder mit einem eigenen Nachlassblatt und seinem Gerät zusammen.';

  @override
  String backupLegacyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Nachlasskontakte benannt.',
      one: '1 Nachlasskontakt benannt.',
      zero: 'Noch kein Nachlasskontakt benannt.',
    );
    return '$_temp0';
  }

  @override
  String get backupLegacyOpen => 'Nachlasskontakte zeigen';

  @override
  String get legacyIntro =>
      'Ein Nachlasskontakt ist ein Gerät eines anderen Menschen. Immer wenn es sich mit einem deiner Geräte synchronisiert, bekommt es deine neueste Sicherung, für dieses Gerät neu verschlüsselt, und behält nur die neueste. Es öffnet sie nur zusammen mit dem Nachlassblatt dieses Menschen, alle Sperren eingeschlossen; keins von beiden öffnet allein etwas.';

  @override
  String get legacyNoBackups =>
      'Eine Nachlasskopie entsteht mit jeder Sicherung, und Sicherungen sind noch nicht eingerichtet. Ohne sie bekommt ein Nachlasskontakt nichts.';

  @override
  String get legacySetUpBackups => 'Sicherungen einrichten';

  @override
  String get legacyStale =>
      'Die letzte Nachlasskopie wurde für andere Nachlasskontakte gemacht als die jetzt benannten. Die nächste Sicherung macht eine neue.';

  @override
  String get legacyNameTitle => 'Nachlasskontakt benennen';

  @override
  String get legacyNameText =>
      'Das Gerät bekommt bei jeder Synchronisierung deine neueste Sicherung und öffnet sie nur mit dem Nachlassblatt, das du dem Menschen gibst.';

  @override
  String legacyDevice(String name) {
    return 'Gerät: $name';
  }

  @override
  String get legacyPersonUnknown => 'Unbekannter Mensch';

  @override
  String legacyRemoveTitle(String name) {
    return '$name als Nachlasskontakt entfernen?';
  }

  @override
  String get legacyRemoveText =>
      'Das Nachlassblatt öffnet dann keine Sicherung mehr, die danach entsteht. Das Gerät wird aufgefordert, seine Kopie zu löschen.';

  @override
  String get legacyWaitingForBackup => 'Wartet auf die nächste Sicherung.';

  @override
  String get legacyWaitingToMeet =>
      'Wartet auf die nächste Synchronisierung: Dann geht die Kopie an das Gerät dieses Menschen.';

  @override
  String legacySent(String date) {
    return 'Kopie übergeben: die Sicherung vom $date.';
  }

  @override
  String get legacySheetTitle => 'Nachlassblatt';

  @override
  String get legacySheetIntro =>
      'Drucke es für diesen Menschen aus oder bewahre es sicher für ihn auf. Sein Schlüssel öffnet die Kopie nur auf seinem Gerät.';

  @override
  String get legacyNoCandidates =>
      'Benennen lassen sich nur Geräte von Menschen, mit denen du einen Bereich teilst.';

  @override
  String get legacySheetNotOut =>
      'Das Nachlassblatt wurde weder gedruckt noch geteilt.';

  @override
  String get legacySheetNotOutTitle => 'Nachlassblatt nicht übergeben';

  @override
  String get legacySheetNoApp =>
      'Keine App hier kann das Nachlassblatt annehmen.';

  @override
  String get legacySheetFailedCause =>
      'Die Datei für das Nachlassblatt konnte nicht geschrieben werden.';

  @override
  String get legacySheetPdfTitle => 'Old Brain Fix: Nachlassblatt';

  @override
  String legacySheetFrom(String name) {
    return 'Von: $name';
  }

  @override
  String legacySheetFor(String person, String device) {
    return 'Für: $person, Gerät $device';
  }

  @override
  String legacySheetPdfIntro(String owner) {
    return '$owner hat dich als Nachlasskontakt benannt. Dein Gerät bekommt die neueste Sicherung von $owner, sooft es sich mit einem der Geräte von $owner synchronisiert. Dieser Schlüssel und dieses Gerät öffnen sie nur zusammen, alle Sperren eingeschlossen; keins von beiden öffnet allein etwas. Bewahre dieses Blatt getrennt vom Gerät auf.';
  }

  @override
  String get legacySheetKey => 'Nachlassschlüssel';

  @override
  String legacySheetStepOpen(String owner) {
    return 'Wenn es so weit ist, öffne in Old Brain Fix auf diesem Gerät die Nachlasskopie von $owner und tippe diesen Schlüssel ein oder scanne den QR-Code.';
  }

  @override
  String legacySheetStepRemoved(String owner) {
    return 'Entfernt $owner dich als Nachlasskontakt, öffnet dieser Schlüssel keine Sicherung mehr, die danach entsteht.';
  }

  @override
  String get legacyHeldTitle => 'Nachlässe, die du verwahrst';

  @override
  String get legacyHeldIntro =>
      'Kopien der Sicherungen anderer Menschen, die dieses Gerät als ihr Nachlasskontakt verwahrt. Jede öffnet sich mit dem Schlüssel auf dem Nachlassblatt, das du von ihnen hast, in einen eigenen Nachlass neben deinen Notizen.';

  @override
  String legacyHeldBackup(String date) {
    return 'Sicherung vom $date';
  }

  @override
  String get legacyOpen => 'Öffnen';

  @override
  String legacySpaceName(String name) {
    return 'Nachlass $name';
  }

  @override
  String legacySpaceOpenedOn(String date) {
    return 'Geöffnet am $date';
  }

  @override
  String legacySpaceCloseTitle(String space) {
    return '$space schließen?';
  }

  @override
  String get legacySpaceCloseText =>
      'Er wird von diesem Gerät gelöscht. Übernommene Bereiche bleiben bei deinen Notizen, und die verwahrte Kopie öffnet sich mit dem Nachlassblatt wieder.';

  @override
  String get legacySpaceNotClosed => 'Der Nachlass wurde nicht geschlossen.';

  @override
  String get legacySpaceNotClosedTitle => 'Nachlass nicht geschlossen';

  @override
  String get legacySpaceNotClosedCause =>
      'Seine Dateien auf diesem Gerät konnten nicht gelöscht werden.';

  @override
  String legacyOpenTitle(String person) {
    return 'Nachlass $person öffnen';
  }

  @override
  String legacyOpenIntro(String person) {
    return 'Tippe den Nachlassschlüssel vom Nachlassblatt von $person ein oder scanne seinen QR-Code. Der Schlüssel öffnet die Kopie nur auf diesem Gerät.';
  }

  @override
  String get legacyOpenScan => 'Nachlassblatt scannen';

  @override
  String get legacyOpening => 'Wird geöffnet … das dauert einen Moment.';

  @override
  String get legacyOpenNotAKey =>
      'Das ist kein Nachlassschlüssel. Vergleich ihn mit dem Nachlassblatt.';

  @override
  String get legacyOpenWrong =>
      'Dieser Schlüssel öffnet die Kopie auf diesem Gerät nicht. Vergleich ihn mit dem Nachlassblatt dieses Menschen.';

  @override
  String get legacyOpenNoKey =>
      'Im Bild wurde kein Nachlassschlüssel gefunden. Versuch es etwas näher noch einmal oder tippe den Schlüssel ein.';

  @override
  String get legacyNotOpened => 'Der Nachlass wurde nicht geöffnet.';

  @override
  String get legacyNotOpenedTitle => 'Nachlass nicht geöffnet';

  @override
  String get legacyDamagedCause =>
      'Die Nachlasskopie ist beschädigt oder unvollständig.';

  @override
  String get legacyDamagedFix =>
      'Nichts wurde geändert. Eine neue Kopie kommt nur mit einer Sicherung dieses Menschen.';

  @override
  String get legacyOpenFailedCause =>
      'Die Nachlasskopie konnte nicht in einen eigenen Nachlass gelesen werden.';

  @override
  String get legacySpaceUnreadable =>
      'Seine Dateien auf diesem Gerät konnten nicht gelesen werden.';

  @override
  String get legacySpaceUnreadableFix =>
      'Schließ ihn und öffne die verwahrte Kopie noch einmal mit dem Nachlassblatt.';

  @override
  String legacySpaceBand(String space) {
    return '$space: Hier wird nichts synchronisiert, und nichts klingelt.';
  }

  @override
  String get legacySpaceIntro =>
      'Übernimm einen Bereich, um seine Notizen, Logins und Dateien bei deinen eigenen Notizen zu behalten. Routinen, Erinnerungen und Frösche bleiben hier.';

  @override
  String get legacySpaceEmpty => 'Darin sind keine Notizen.';

  @override
  String legacyAreaNotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notizen',
      one: '1 Notiz',
      zero: 'Keine Notizen',
    );
    return '$_temp0';
  }

  @override
  String get legacyShowNotes => 'Notizen zeigen';

  @override
  String get legacyTakeOver => 'In meine Notizen übernehmen';

  @override
  String legacyTakenOver(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notizen übernommen',
      one: '1 Notiz übernommen',
    );
    return '$_temp0';
  }

  @override
  String get legacyNotTakenOver => 'Der Bereich wurde nicht übernommen.';

  @override
  String get legacyNotTakenOverTitle => 'Bereich nicht übernommen';

  @override
  String get legacyNotTakenOverCause =>
      'Ein Foto, eine Aufnahme oder eine Datei daraus fehlt im Nachlass.';

  @override
  String get legacySuffix => 'Nachlass';

  @override
  String get legacyNoArea => 'Aus einem Nachlass';

  @override
  String get legacyNotesReadOnly =>
      'Hier nur zum Lesen. Um diese Notizen zu ändern, übernimm ihren Bereich in deine eigenen Notizen.';

  @override
  String get favouritesTitle => 'Favoriten';

  @override
  String get favourite => 'Favorit';

  @override
  String get addToFavourites => 'Zu Favoriten hinzufügen';

  @override
  String get removeFromFavourites => 'Aus Favoriten entfernen';

  @override
  String get favouritesEmpty =>
      'Markiere Bereiche, Themen und Notizen mit einem Stern, um sie hier zu finden.';

  @override
  String get favouritesAreas => 'Bereiche';

  @override
  String get favouritesTopics => 'Themen';

  @override
  String get favouritesNotes => 'Notizen';

  @override
  String get areaTopicsHeading => 'Themen';

  @override
  String get areaNotesHeading => 'Notizen';

  @override
  String favouritesLocked(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Favoriten in gesperrten Bereichen',
      one: '1 Favorit in gesperrten Bereichen',
    );
    return '$_temp0';
  }

  @override
  String get favouritesUnlock => 'Favoriten in gesperrten Bereichen zeigen';

  @override
  String get areaExport => 'Exportieren';

  @override
  String get groomingTitle => 'Aufräumen';

  @override
  String get groomingUnlock => 'Auch die gesperrten Bereiche durchsuchen';

  @override
  String groomingSection(String section) {
    String _temp0 = intl.Intl.selectLogic(section, {
      'duplicates': 'Gleicher Inhalt',
      'junk': 'Kram',
      'importAreas': 'Import-Bereiche',
      'versions': 'Fassungen',
      'subjects': 'Dieselbe Sache',
      'samePerson': 'Dieselbe Person',
      'sameNames': 'Gleicher Name',
      'other': 'Leere Bereiche',
    });
    return '$_temp0';
  }

  @override
  String get groomingSearching => 'Suche läuft…';

  @override
  String get groomingNothing => 'Nichts aufzuräumen.';

  @override
  String get groomingFailed =>
      'Die Suche wurde nicht fertig. Öffne Aufräumen erneut, um neu zu suchen.';

  @override
  String groomingDuplicates(int count) {
    return '$count Notizen mit demselben Inhalt';
  }

  @override
  String groomingDuplicatesProposal(int others) {
    String _temp0 = intl.Intl.pluralLogic(
      others,
      locale: localeName,
      other:
          'Erledigen behält die erste und verschiebt die anderen $others in den Papierkorb.',
      one: 'Erledigen behält die erste und verschiebt die andere in den Papierkorb.',
    );
    return '$_temp0 Ihre Routinen, Erinnerungen und Links gehen an die behaltene.';
  }

  @override
  String groomingEmpty(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count leere Notizen',
      one: '1 leere Notiz',
    );
    return '$_temp0';
  }

  @override
  String get groomingEmptyNote => 'Leere Notiz';

  @override
  String groomingAllChecked(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Checklisten, alle Zeilen abgehakt',
      one: '1 Checkliste, alle Zeilen abgehakt',
    );
    return '$_temp0';
  }

  @override
  String groomingJunkProposal(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Erledigen verschiebt sie alle in den Papierkorb.',
      one: 'Erledigen verschiebt sie in den Papierkorb.',
    );
    return '$_temp0';
  }

  @override
  String groomingImportArea(String area, int count, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notizen',
      one: '1 Notiz',
    );
    return '$area: $_temp0 seit $date';
  }

  @override
  String get groomingImportProposal =>
      'Erledigen öffnet den Bereich, wo seine Notizen einsortiert oder gelöscht werden können. Von selbst wird nichts verschoben.';

  @override
  String get groomingDoIt => 'Erledigen';

  @override
  String get groomingLater => 'Später';

  @override
  String groomingVersions(int count) {
    return '$count Fassungen einer Notiz';
  }

  @override
  String groomingVersionsProposal(String why, int others) {
    String _temp0 = intl.Intl.selectLogic(why, {
      'copyName': 'Eine ist als Kopie einer anderen benannt, etwa „(conflicted copy)“ oder „(1)“.',
      'lines': 'Eine enthält mindestens 80 % der Zeilen einer anderen.',
      'other': 'Sie sind Fassungen einer Notiz.',
    });
    String _temp1 = intl.Intl.pluralLogic(
      others,
      locale: localeName,
      other:
          'Erledigen führt die anderen $others mit der ersten zusammen, wo sie Abschnitte werden.',
      one: 'Erledigen führt die andere mit der ersten zusammen, wo sie ein Abschnitt wird.',
    );
    return '$_temp0 $_temp1 Ihre Routinen und Erinnerungen erscheinen unter der behaltenen, und Links führen zu ihr.';
  }

  @override
  String groomingSubject(int count) {
    return '$count Notizen über dieselbe Sache';
  }

  @override
  String groomingSubjectProposal(String why, int others) {
    String _temp0 = intl.Intl.selectLogic(why, {
      'title': 'Sie haben denselben Titel.',
      'tags': 'Sie haben dieselben #Wörter.',
      'words': 'Sie haben viele seltene Wörter gemeinsam.',
      'other': 'Sie handeln von derselben Sache.',
    });
    String _temp1 = intl.Intl.pluralLogic(
      others,
      locale: localeName,
      other:
          'Erledigen führt die anderen $others mit der ersten zusammen, wo sie Abschnitte werden.',
      one: 'Erledigen führt die andere mit der ersten zusammen, wo sie ein Abschnitt wird.',
    );
    return '$_temp0 $_temp1 Ihre Routinen und Erinnerungen erscheinen unter der behaltenen, und Links führen zu ihr.';
  }

  @override
  String groomingSamePerson(int count) {
    return '$count Personen, die eine sind';
  }

  @override
  String groomingSamePersonProposal(int others) {
    String _temp0 = intl.Intl.pluralLogic(
      others,
      locale: localeName,
      other: 'Erledigen vereint die zweite mit der ersten und fragt, wo sie sich unterscheiden; die anderen folgen einzeln.',
      one: 'Erledigen vereint die zweite mit der ersten und fragt, wo sie sich unterscheiden.',
    );
    return 'Gleicher Name und eine Telefonnummer oder E-Mail-Adresse gemeinsam oder gar keine. $_temp0';
  }

  @override
  String deskGroomingSamePerson(int others) {
    String _temp0 = intl.Intl.pluralLogic(
      others,
      locale: localeName,
      other: 'Die zweite Person mit der ersten vereinen, dann die anderen einzeln: gleicher Name und eine Telefonnummer oder E-Mail-Adresse gemeinsam oder gar keine',
      one: 'Die zweite Person mit der ersten vereinen: gleicher Name und eine Telefonnummer oder E-Mail-Adresse gemeinsam oder gar keine',
    );
    return '$_temp0';
  }

  @override
  String groomingMerged(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Notizen mit $name zusammengeführt',
      one: '1 Notiz mit $name zusammengeführt',
    );
    return '$_temp0';
  }

  @override
  String groomingSameAreas(String name) {
    return 'Zwei Bereiche namens $name';
  }

  @override
  String groomingSameTopics(String name, String area) {
    return 'Zwei Themen namens $name in $area';
  }

  @override
  String get groomingSameAreasProposal =>
      'Erledigen führt den zweiten Bereich mit dem ersten zusammen: Seine Notizen und Themen kommen in den ersten, ein Thema mit dem Namen eines Themas dort wird mit diesem zusammengeführt, und der zweite Bereich ist weg. Der erste behält Namen, Farbe und Symbol. Das lässt sich nicht rückgängig machen.';

  @override
  String get groomingSameTopicsProposal =>
      'Erledigen führt das zweite Thema mit dem ersten zusammen: Seine Notizen kommen in das erste, und das zweite Thema ist weg. Das erste behält Namen und Symbol. Das lässt sich nicht rückgängig machen.';

  @override
  String get groomingSameApart =>
      'Diese beiden lassen sich hier nicht zusammenführen: Sie sind unterschiedlich geteilt, einer ist gesperrt, oder dieses Gerät verwaltet sie nicht. Ein neuer Name hält sie auseinander.';

  @override
  String groomingSameFirst(String kind, String what) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'area': 'Der erste Bereich',
      'other': 'Das erste Thema',
    });
    return '$_temp0: $what';
  }

  @override
  String groomingSameSecond(String kind, String what) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'area': 'Der zweite Bereich',
      'other': 'Das zweite Thema',
    });
    return '$_temp0: $what';
  }

  @override
  String groomingSameAreaHolds(int notes, int topics) {
    String _temp0 = intl.Intl.pluralLogic(
      notes,
      locale: localeName,
      other: '$notes Notizen',
      one: '1 Notiz',
      zero: 'keine Notiz',
    );
    String _temp1 = intl.Intl.pluralLogic(
      topics,
      locale: localeName,
      other: '$topics Themen',
      one: '1 Thema',
      zero: 'kein Thema',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String groomingSameTopicHolds(int notes) {
    String _temp0 = intl.Intl.pluralLogic(
      notes,
      locale: localeName,
      other: '$notes Notizen',
      one: '1 Notiz',
      zero: 'keine Notiz',
    );
    return '$_temp0';
  }

  @override
  String get groomingSameTurn => 'Umdrehen';

  @override
  String groomingSameRename(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'area': 'Den zweiten umbenennen',
      'other': 'Das zweite umbenennen',
    });
    return '$_temp0';
  }

  @override
  String groomingSameRenameFirst(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'area': 'Den ersten umbenennen',
      'other': 'Das erste umbenennen',
    });
    return '$_temp0';
  }

  @override
  String get splitToOwnNote => 'In eigene Notiz auslagern';

  @override
  String get splitDone => 'In eine eigene Notiz verschoben';

  @override
  String get splitOpen => 'Öffnen';

  @override
  String get sectionTextFormat => 'Textformat dieses Abschnitts';

  @override
  String get spotEditorSplit =>
      'Markiere Text, dann macht „In eigene Notiz auslagern“ daraus eine eigene Notiz.';

  @override
  String get relateTo => 'Beziehung zu …';

  @override
  String get relations => 'Zusammenhänge';

  @override
  String get relateHow => 'Wie hängen sie zusammen?';

  @override
  String get relate => 'In Beziehung setzen';

  @override
  String get relationNoteHint => 'Zu dieser Beziehung (optional)';

  @override
  String get relationNoteTooLong =>
      'Zu lang für eine Beziehung. Kürze den Text.';

  @override
  String get removeRelation => 'Beziehung entfernen';

  @override
  String get undoRelationRemoved => 'Beziehung entfernt';

  @override
  String get noNoteToRelateTo =>
      'Es gibt keine andere Notiz für eine Beziehung.';

  @override
  String relationLine(String kind, String note) {
    return '$kind: $note';
  }

  @override
  String get relationRelated => 'Hängt zusammen mit';

  @override
  String get relationPartOf => 'Teil von';

  @override
  String get relationHasPart => 'Hat als Teil';

  @override
  String get relationAbout => 'Über';

  @override
  String get relationWrittenAboutIn => 'Behandelt in';

  @override
  String get relationMet => 'Getroffen';

  @override
  String get relationFollows => 'Folgt auf';

  @override
  String get relationFollowedBy => 'Gefolgt von';

  @override
  String get spotEditorRelate =>
      'Verbinde diese Notiz mit einer anderen, etwa einen Tag mit seiner Reise.';

  @override
  String get spotEditorMakeLogin =>
      'Mach aus den Zeilen dieser Notiz einen Zugang, jedes Feld gewählt oder getippt.';

  @override
  String get partTakeOut => 'Aus diesem Dokument nehmen';

  @override
  String get spotEditorParts =>
      'Die Teile einer Notiz stehen darunter. Zieh einen am Griff an eine andere Stelle.';

  @override
  String get spotEditorPerson =>
      'Eine Person hält Namen, Geburtstag, Telefonnummern und Adressen; die Suche findet sie daran.';

  @override
  String get spotEditorPersonBirthday =>
      'Ein Geburtstag erinnert jedes Jahr, ganztägig; seine Routine kannst du löschen.';

  @override
  String get spotEditorAccount =>
      'Kontostand und Monatssummen der Buchungen in einer Währung; eine Umbuchung in beiden Konten eintragen.';

  @override
  String get readPageBack => 'Zurück';

  @override
  String get readPageNext => 'Weiter';

  @override
  String readPageOf(int page, int pages) {
    return 'Seite $page von $pages';
  }

  @override
  String get readWholeNote => 'Ganze Notiz';

  @override
  String get readInPages => 'In Seiten lesen';

  @override
  String get spotReadPages =>
      'Eine lange Notiz liest sich in Seiten. Ganze Notiz zeigt sie auf einmal.';

  @override
  String get importPeople => 'Personen';

  @override
  String get importPeopleReading => 'Die Personen werden angelegt …';

  @override
  String get importContacts => 'Kontakte importieren';

  @override
  String get importContactsDetail =>
      'Wähle Leute aus den Kontakten dieses Telefons. Jede wird eine Person im Bereich Personen; nichts bleibt verbunden.';

  @override
  String get importVcards => 'Eine vCard-Datei importieren';

  @override
  String get importVcardsDetail =>
      'Jeder Kontakt einer .vcf-Datei wird eine Person im Bereich Personen.';

  @override
  String get exportVcards => 'Personen als vCard exportieren';

  @override
  String get exportVcardsDetail =>
      'Alle deine Personen in einer .vcf-Datei, für ein Adressbuch.';

  @override
  String get writeAllToPhone => 'Alle ins Telefon schreiben';

  @override
  String get writeAllToPhoneDetail =>
      'Fügt jede Person den Kontakten dieses Telefons hinzu, jedes Mal als neuen Kontakt.';

  @override
  String get writeToPhone => 'Ins Telefon schreiben';

  @override
  String get contactsNone => 'Dieses Telefon hat keine Kontakte.';

  @override
  String get contactsNoName => '(ohne Namen)';

  @override
  String contactsImport(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Personen importieren',
      one: '1 Person importieren',
      zero: 'Importieren',
    );
    return '$_temp0';
  }

  @override
  String get contactsNotAllowed => 'Die Kontakte konnten nicht gelesen werden.';

  @override
  String get contactsNotAllowedCause =>
      'Old Brain Fix darf die Kontakte dieses Telefons nicht nutzen.';

  @override
  String get contactsNotAllowedFix =>
      'Erlaube Old Brain Fix die Kontakte in den Einstellungen des Telefons und versuch es dann noch einmal.';

  @override
  String get contactsWriteNotAllowed =>
      'Nichts wurde in die Kontakte des Telefons geschrieben.';

  @override
  String get contactsWriteFailed =>
      'Die Kontakte konnten nicht geschrieben werden.';

  @override
  String get contactsWriteFailedCause =>
      'Die Kontakte des Telefons haben sie nicht angenommen.';

  @override
  String contactsWritten(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count Personen wurden den Kontakten dieses Telefons hinzugefügt.',
      one: '1 Person wurde den Kontakten dieses Telefons hinzugefügt.',
    );
    return '$_temp0';
  }

  @override
  String peopleAdded(int count, String area) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Personen kamen in den Bereich $area.',
      one: '1 Person kam in den Bereich $area.',
    );
    return '$_temp0';
  }

  @override
  String peopleUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Personen, die es schon gab, bekamen neue Angaben.',
      one: '1 Person, die es schon gab, bekam neue Angaben.',
    );
    return '$_temp0';
  }

  @override
  String peopleSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Karten nannten niemanden und wurden übersprungen.',
      one: '1 Karte nannte niemanden und wurde übersprungen.',
      zero: 'Keine Karte wurde übersprungen.',
    );
    return '$_temp0';
  }

  @override
  String get peopleNothing => 'Keine Person zum Importieren gefunden.';

  @override
  String get peopleNothingCause =>
      'Die Datei hält keine vCard, die eine Person nennt.';

  @override
  String get peopleNothingFix =>
      'Wähle eine .vcf-Datei, die ein Adressbuch exportiert hat. Nichts wurde geändert.';

  @override
  String get vcardsFailed => 'Die vCard-Datei konnte nicht gelesen werden.';

  @override
  String get vcardsFailedCause =>
      'Sie war nicht lesbar oder ist größer als 32 MB.';

  @override
  String get vcardsFailedFix =>
      'Nichts wurde importiert. Exportiere die Kontakte noch einmal und importiere die neue Datei.';

  @override
  String get peopleFailed => 'Die Personen konnten nicht alle angelegt werden.';

  @override
  String get peopleFailedCause =>
      'Sie auf diesem Gerät zu schreiben ist fehlgeschlagen.';

  @override
  String get peopleFailedFix =>
      'Die schon angelegten Personen bleiben. Importiere den Rest noch einmal.';

  @override
  String get vcardsNoPeople => 'Es gibt keine Person zum Schreiben.';

  @override
  String get vcardsNotSent => 'Die vCard-Datei wurde nicht gesendet.';

  @override
  String get vcardsNotSentCause =>
      'Die Datei konnte auf diesem Telefon nicht geschrieben werden.';

  @override
  String get spotImportsPeople =>
      'Personen kommen aus den Kontakten dieses Telefons oder einer vCard-Datei in den Bereich Personen.';

  @override
  String get contactsWrittenDone => 'In die Kontakte des Telefons geschrieben.';

  @override
  String get categoryIncome => 'Einkommen';

  @override
  String get categoryRent => 'Miete';

  @override
  String get categoryFood => 'Lebensmittel';

  @override
  String get categoryTransport => 'Verkehr';

  @override
  String get categoryHealth => 'Gesundheit';

  @override
  String get categoryInsurance => 'Versicherungen';

  @override
  String get categoryLeisure => 'Freizeit';

  @override
  String get categoryShopping => 'Einkäufe';

  @override
  String get settingsCategories => 'Kategorien';

  @override
  String get categoriesHint =>
      'Die Kategorien, nach denen deine Buchungen summiert werden, gleich auf all deinen Geräten. Ein neuer Name zeigt sich an jeder Buchung der Kategorie.';

  @override
  String get categoryAdd => 'Kategorie hinzufügen';

  @override
  String get categoryRenameTitle => 'Kategorie umbenennen';

  @override
  String get categoryTransferBuiltIn =>
      'Eingebaut: Geld zwischen deinen eigenen Konten';

  @override
  String get categoryNameTaken =>
      'Diesen Namen hat schon eine andere Kategorie.';

  @override
  String get categoryNameReserved =>
      'Ein Name darf nicht mit „oldbrainfix.“ beginnen.';

  @override
  String categoryRemoveTitle(String name) {
    return '$name entfernen?';
  }

  @override
  String get categoryRemoveText =>
      'Ihre Buchungen behalten sie. Ihre Zahlungspartnerregeln werden entfernt.';

  @override
  String get payeeRulesHeading => 'Zahlungspartnerregeln';

  @override
  String get payeeRulesHint =>
      'Speicherst du eine Buchung mit Zahlungspartner und Kategorie, bekommt jede spätere Buchung dieses Zahlungspartners diese Kategorie.';

  @override
  String get payeeRulesNone => 'Noch keine Zahlungspartnerregeln.';

  @override
  String get payeeRuleRemoved => 'Zahlungspartnerregel entfernt';

  @override
  String get spotSettingsCategories =>
      'Kategorien deiner Buchungen umbenennen, hinzufügen oder entfernen; Zahlungspartnerregeln füllen sie aus.';

  @override
  String get accountImportStatement => 'Kontoauszug importieren';

  @override
  String get statementColumnsTitle => 'Importspalten';

  @override
  String get statementColumnsHint =>
      'Wähle die Spalten der Datei. Sie werden für dieses Konto gemerkt.';

  @override
  String get statementColumnChoose => 'Spalte wählen';

  @override
  String get statementColumnNone => 'Keine';

  @override
  String get statementFirstRow => 'Erste Zeile';

  @override
  String get statementNoRow => 'Mit diesen Spalten ist keine Zeile lesbar.';

  @override
  String get statementImport => 'Importieren';

  @override
  String statementImported(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Buchungen importiert',
      one: '1 Buchung importiert',
    );
    return '$_temp0';
  }

  @override
  String statementThere(int count) {
    return '$count schon vorhanden';
  }

  @override
  String statementNotRead(int count) {
    return '$count nicht lesbar';
  }

  @override
  String statementPending(int count) {
    return '$count vorgemerkt, nicht übernommen';
  }

  @override
  String get statementColumnPayeeOut => 'Zahlungspartner bei Ausgang';

  @override
  String get statementColumnPayeeIn => 'Zahlungspartner bei Eingang';

  @override
  String get statementColumnStatus => 'Status';

  @override
  String get statementColumnReference => 'Bankreferenz';

  @override
  String get statementColumnTextAdd => 'Textspalte hinzufügen';

  @override
  String get transactionDetails => 'Bankdetails';

  @override
  String get financesAiReadsDetails => 'KI liest die Bankdetails';

  @override
  String get financesAiReadsDetailsDetail =>
      'Fragen und die KI sehen IBAN, Mandat und die übrigen Spalten deiner Kontoauszüge. Aus: nur Tag, Betrag, Zahlungspartner, Kategorie und Text.';

  @override
  String statementNothing(String details) {
    return 'Nichts importiert: $details.';
  }

  @override
  String get statementNoneRead =>
      'Nichts importiert: Keine Zeile des Kontoauszugs war lesbar.';

  @override
  String statementOtherCurrency(String statement, String account) {
    return 'Nichts importiert: Der Kontoauszug ist in $statement, das Konto führt $account.';
  }

  @override
  String get statementNone =>
      'Diese Datei ist kein Kontoauszug (CAMT oder CSV).';

  @override
  String get statementUnreadable => 'Die Datei ließ sich nicht lesen.';

  @override
  String get spotEditorImportStatement =>
      'Den CAMT- oder CSV-Kontoauszug deiner Bank importieren; schon vorhandene Buchungen werden übersprungen.';

  @override
  String get phoneAskModelsNone =>
      'Keine Liste vom Anbieter. Gib den Namen des Modells ein.';

  @override
  String phoneAskModelRemove(String model) {
    return '$model aus der Liste entfernen';
  }

  @override
  String get spotAskModel =>
      'Wähle das Modell aus der Liste des Anbieters oder tippe seinen Namen; es bleibt gewählt.';

  @override
  String get phoneAskNewChat => 'Neue Unterhaltung';

  @override
  String get phoneAskChats => 'Unterhaltungen';

  @override
  String get spotAskNewChat =>
      '„Neue Unterhaltung“ legt diese Unterhaltung unter „Unterhaltungen“ ab, wo du sie später wieder öffnest.';

  @override
  String get spotAskReview =>
      'Unter der Antwort steht, was Fragen geändert hat; nichts bleibt, bevor du es annimmst.';

  @override
  String get spotOwnEmoji =>
      'Tippe oder füge hier ein Emoji ein, und es wird das Symbol.';

  @override
  String get spotSyncNow =>
      'Jedes Gerät zeigt, ob es erreichbar ist; Jetzt synchronisieren gleicht sofort mit ihm ab.';

  @override
  String get spotRunningPause =>
      'Pausieren lässt eine Arbeit warten, wo sie steht; Fortsetzen macht dort weiter.';

  @override
  String groomingEmptyPlaces(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count leere Bereiche und Themen',
      one: '1 leerer Bereich oder leeres Thema',
    );
    return '$_temp0';
  }

  @override
  String get groomingEmptyPlacesProposal =>
      'Erledigen löscht die angehakten. Eine Notiz im Papierkorb bleibt dort.';

  @override
  String get spotGroomingEmptyPlaces =>
      'Bereiche und Themen ohne Notiz stehen hier; „Erledigen“ löscht die angehakten.';

  @override
  String groomingEmptyDeleteQuestion(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count leere Bereiche und Themen löschen?',
      one: '1 leeren Bereich oder leeres Thema löschen?',
    );
    return '$_temp0';
  }

  @override
  String get groomingEmptyDeleteBody =>
      'Das lässt sich nicht rückgängig machen.';

  @override
  String get axtTypePerson => 'Person';

  @override
  String get axtRemember => 'Von diesem Absender immer übernehmen';

  @override
  String get axtAccept => 'Annehmen';

  @override
  String get axtDecline => 'Ablehnen';

  @override
  String axtTakenFrom(int count, String app) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Einträge von $app übernommen',
      one: '1 Eintrag von $app übernommen',
    );
    return '$_temp0';
  }

  @override
  String axtTakenFromNoName(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Einträge von einer App ohne Namen übernommen',
      one: '1 Eintrag von einer App ohne Namen übernommen',
    );
    return '$_temp0';
  }

  @override
  String get nearbyHeading => 'Apps in der Nähe';

  @override
  String get nearbyTake => 'Von einer App in der Nähe übernehmen';

  @override
  String get nearbyTakeDetail =>
      'Eine andere App im selben WLAN scannt einen Code und sendet ihre Einträge hierher.';

  @override
  String get nearbyTakeHint =>
      'Scanne diesen Code in der anderen App; ihre Einträge kommen nach Unsortiert.';

  @override
  String nearbyTakenCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Einträge übernommen',
      one: '1 Eintrag übernommen',
      zero: 'Noch keine Einträge übernommen',
    );
    return '$_temp0';
  }

  @override
  String nearbyAskTitle(String app) {
    return 'Einträge von $app übernehmen?';
  }

  @override
  String get nearbyAskTitleNoName =>
      'Einträge von einer App ohne Namen übernehmen?';

  @override
  String nearbyAskText(String fingerprint) {
    return 'Ihr Schlüssel ist $fingerprint. Nimmst du an, kommen ihre Einträge von nun an ohne Nachfrage.';
  }

  @override
  String get nearbyOwnDevice =>
      'Das war dein eigenes Gerät: Nichts wurde übernommen.';

  @override
  String get nearbyNotListening =>
      'Apps in der Nähe können gerade nichts hierher senden.';

  @override
  String get nearbyNotListeningTitle => 'Kein Empfang';

  @override
  String get nearbyNotListeningCause =>
      'Dieses Telefon konnte in seinem lokalen Netz nicht empfangen.';

  @override
  String get nearbyNotListeningFix =>
      'Verbinde dich mit einem WLAN und öffne die Seite noch einmal.';

  @override
  String get nearbySend => 'An eine App in der Nähe senden…';

  @override
  String get nearbySendTitle => 'An eine App in der Nähe senden';

  @override
  String get nearbySendHint =>
      'Öffne „Von einer App in der Nähe übernehmen“ in der anderen App und scanne ihren Code.';

  @override
  String get nearbyScan => 'Ihren Code scannen';

  @override
  String nearbySending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Wird gesendet… $count Einträge gesendet',
      one: 'Wird gesendet… 1 Eintrag gesendet',
      zero: 'Wird gesendet…',
    );
    return '$_temp0';
  }

  @override
  String nearbySent(int count, int answered) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Einträge gesendet, $answered beantwortet',
      one: '1 Eintrag gesendet, $answered beantwortet',
    );
    return '$_temp0';
  }

  @override
  String get nearbyNotSent => 'Die Notizen wurden nicht gesendet.';

  @override
  String get nearbyNotSentTitle => 'Notizen nicht gesendet';

  @override
  String get nearbyNoCode =>
      'Das Bild enthält keinen Code einer App in der Nähe.';

  @override
  String get nearbyNoCodeFix =>
      'Scanne den Code, den die andere App unter „Von einer App in der Nähe übernehmen“ zeigt.';

  @override
  String get nearbyOwnCode =>
      'Dieser Code gehört zu einem deiner eigenen Geräte; die Notizen sind dort schon.';

  @override
  String get nearbyOwnCodeFix => 'Scanne stattdessen den Code der anderen App.';

  @override
  String get nearbyDeclined => 'Die andere App hat keine davon angenommen.';

  @override
  String get nearbyDeclinedFix =>
      'Sieh nach, was die andere App annimmt, oder sende stattdessen eine AXT-Datei.';

  @override
  String get nearbyNotConnected => 'Die andere App war nicht erreichbar.';

  @override
  String get nearbyNotConnectedFix =>
      'Beide im selben WLAN? Lass ihre Seite offen und scanne noch einmal.';

  @override
  String get nearbyBrokeOff => 'Das Senden brach ab.';

  @override
  String get spotImportsNearby =>
      'Eine andere App im selben WLAN sendet ihre Einträge per Code hierher.';

  @override
  String get spotImportsMail =>
      'Leite Mails an ein eigenes Postfach weiter, und sie kommen als Notizen herein.';

  @override
  String get spotAxtRemember =>
      'Angehakt kommen die späteren Dateien dieser App ohne Nachfrage.';

  @override
  String get dashboardTitle => 'Startseite';

  @override
  String get dashboardNavigation => 'Gehe zu';

  @override
  String get dashboardPeople => 'Personen';

  @override
  String get dashboardFinances => 'Finanzen';

  @override
  String get dashboardImports => 'Importe';

  @override
  String dashboardDueToday(int count) {
    return '$count heute fällig';
  }

  @override
  String dashboardUnsorted(int count) {
    return '$count unsortiert';
  }

  @override
  String dashboardPersons(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Personen',
      one: '1 Person',
    );
    return '$_temp0';
  }

  @override
  String dashboardAccounts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Konten',
      one: '1 Konto',
    );
    return '$_temp0';
  }

  @override
  String get spotDashboardButtons =>
      'Jeder Ort der App beginnt hier; die Zahlen sagen, was wartet.';

  @override
  String get dashboardQuick => 'Schnell';

  @override
  String get spotDashboardQuick =>
      'Jeder Knopf erfasst sofort eine Notiz; Erinnerung richtet eine ein.';

  @override
  String get spotDashboardFavourites =>
      '„Zu Favoriten hinzufügen“ im ⋮ eines Bereichs, Themas oder einer Karte listet es hier.';

  @override
  String get spotDashboardPlaceWidget =>
      'Ein Widget auf dem Startbildschirm öffnet Bereich, Thema oder Notiz mit einem Tipp.';

  @override
  String get spotAskSideBySide =>
      '„Nebeneinander“ zeigt den alten und den neuen Text Seite an Seite.';

  @override
  String get spotEditorTurn =>
      'Dreh breite Tabellen, Code oder ein PDF hier quer, egal wie du das Handy hältst.';

  @override
  String get spotAskWidget =>
      'Mit dem Widget „Fragen“ auf dem Startbildschirm fragst du mit einem Tipp.';

  @override
  String get dashboardLogins => 'Zugänge';

  @override
  String get dashboardTallies => 'Strichlisten';

  @override
  String get dashboardShoppingLists => 'Einkaufslisten';

  @override
  String get dashboardChecklists => 'Checklisten';

  @override
  String dashboardLoginCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Zugänge',
      one: '1 Zugang',
    );
    return '$_temp0';
  }

  @override
  String dashboardTallyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Strichlisten',
      one: '1 Strichliste',
    );
    return '$_temp0';
  }

  @override
  String dashboardShoppingListCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Einkaufslisten',
      one: '1 Einkaufsliste',
    );
    return '$_temp0';
  }

  @override
  String dashboardChecklistCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Checklisten',
      one: '1 Checkliste',
    );
    return '$_temp0';
  }

  @override
  String get dashboardKindUnlock => 'Auch die in gesperrten Bereichen zeigen';

  @override
  String get spotDashboardKinds =>
      'Zugänge, Strichlisten und Listen öffnen jeweils die Suche, nur mit dieser Art.';

  @override
  String get peopleSearchHint => 'Personen durchsuchen';

  @override
  String get peopleAll => 'Alle';

  @override
  String get peopleNew => 'Neue Person';

  @override
  String get peopleNoneYet =>
      'Noch keine Personen. Importiere sie oder lege eine neue Person an.';

  @override
  String get peopleNothingFound => 'Keine Person passt.';

  @override
  String get peopleJoin => 'Zwei Personen vereinen';

  @override
  String get peopleJoinSelect =>
      'Hake die zwei Personen an, die du vereinen willst, dann tippe auf Zwei Personen vereinen.';

  @override
  String get deskPeopleJoinSelect =>
      'Wähle die zwei Personen mit Strg+Klick aus, die du vereinen willst, dann klicke auf Zwei Personen vereinen.';

  @override
  String peopleJoinKeeps(String keep, String other) {
    return '$keep bleibt und übernimmt, was du wählst; $other kommt in den Papierkorb. Die Telefonnummern, E-Mail-Adressen und Anschriften beider bleiben, jede einmal.';
  }

  @override
  String get peopleJoinLeft => 'Links';

  @override
  String get peopleJoinRight => 'Rechts';

  @override
  String get peopleJoinBoth => 'Beide';

  @override
  String get peopleJoinDo => 'Vereinen';

  @override
  String get peopleJoined => 'Personen vereint';

  @override
  String get peopleJoinRefusedSame =>
      'Diese zwei lassen sich nicht vereinen: Es ist zweimal dieselbe Person.';

  @override
  String get peopleJoinRefusedMayNotChange =>
      'Diese zwei lassen sich nicht vereinen: Eine davon darfst du hier nicht ändern.';

  @override
  String get peopleJoinRefusedSharedArea =>
      'Diese zwei lassen sich nicht vereinen: Sie liegen in verschiedenen Bereichen, einer davon ein Geteilter Bereich. Lege sie zuerst in denselben Bereich.';

  @override
  String get peopleJoinRefusedHiddenFromAi =>
      'Diese zwei lassen sich nicht vereinen: Eine ist vor KI verborgen, die andere geteilt. Zeige sie zuerst der KI.';

  @override
  String get spotPeopleActions =>
      'Lege hier eine Person an oder importiere sie; Auswählen wirkt auf mehrere Karten.';

  @override
  String get spotGroomingSamePerson =>
      'Personen, die eine sind, stehen hier; „Erledigen“ vereint sie.';

  @override
  String get spotPeopleJoin =>
      'Wähle zwei Personen, die eine sind; Zwei Personen vereinen macht eine daraus.';

  @override
  String get financesSearchHint => 'Konten durchsuchen';

  @override
  String get financesNewAccount => 'Neues Konto';

  @override
  String get financesImportInto => 'In welches Konto importieren?';

  @override
  String get financesThisMonth => 'Dieser Monat';

  @override
  String get financesIn => 'Rein';

  @override
  String get financesOut => 'Raus';

  @override
  String get financesLeft => 'Übrig';

  @override
  String get financesMostSpent => 'Am meisten ausgegeben für';

  @override
  String get financesNoCurrency => 'Ohne Währung';

  @override
  String get financesNoneYet => 'Noch keine Konten. Lege ein neues Konto an.';

  @override
  String get financesNothingFound => 'Kein Konto passt.';

  @override
  String get spotFinancesActions =>
      'Importiere hier einen Kontoauszug, ordne Kategorien oder lege ein neues Konto an.';

  @override
  String get editRelation => 'Beziehung ändern';

  @override
  String get relationOpenNote => 'Die andere Notiz öffnen';

  @override
  String get routinePause => 'Pausieren…';

  @override
  String get routinePauseTitle => 'Diese Routine pausieren';

  @override
  String get routinePauseBackOnAsk =>
      'An einem Tag von selbst wieder anfangen?';

  @override
  String get routinePauseBackOnHint =>
      'Wähle den ersten Tag, an dem sie wieder läuft, oder keinen, um sie bis zum Fortsetzen zu pausieren.';

  @override
  String get routinePaused => 'Pausiert';

  @override
  String routineBackOn(String day) {
    return 'Wieder ab $day';
  }

  @override
  String get routineUnpause => 'Fortsetzen';

  @override
  String get relationHolds => 'Hält';

  @override
  String get relationHeldBy => 'Gehalten von';

  @override
  String get bankAccounts => 'Bankkonten';

  @override
  String get bankAccountAdd => 'Bankkonto hinzufügen…';

  @override
  String get bankAccountNew => 'Neues Bankkonto';

  @override
  String get bankAccountBank => 'Bank';

  @override
  String get bankAccountIban => 'IBAN';

  @override
  String get bankAccountBic => 'BIC';

  @override
  String get bankAccountHolder => 'Kontoinhaber';

  @override
  String get bankAccountIbanInvalid =>
      'IBAN prüfen: Die Prüfziffern passen nicht.';

  @override
  String get bankAccountNothing =>
      'Gib eine IBAN, eine BIC, einen Inhaber oder eine Bank ein.';

  @override
  String bankAccountHeldBy(String names) {
    return 'Gehalten von $names';
  }

  @override
  String get bankAccountCopyIban => 'IBAN kopieren';

  @override
  String get bankAccountIbanCopied => 'IBAN kopiert';

  @override
  String get accountMine => 'Meins';

  @override
  String get accountMineDetail => 'In den Finanzen und ihren Summen zählen';

  @override
  String get accountDetails => 'Kontodaten';

  @override
  String get accountCard => 'Karte';

  @override
  String get cardAdd => 'Karte hinzufügen…';

  @override
  String get cardNew => 'Neue Karte';

  @override
  String get cardTitle => 'Name';

  @override
  String get cardNumber => 'Kartennummer';

  @override
  String get cardExpiry => 'Gültig bis (MM/JJ)';

  @override
  String get cardNameOnCard => 'Name auf der Karte';

  @override
  String get cardCode => 'Prüfnummer';

  @override
  String get cardNumberInvalid => 'Nummer prüfen: Die Prüfziffer passt nicht.';

  @override
  String get cardNumberBad => 'Eine Kartennummer hat 12 bis 19 Ziffern.';

  @override
  String get cardExpiryBad => 'Gib Monat und Jahr ein, etwa 08/27.';

  @override
  String get cardExpired => 'Abgelaufen';

  @override
  String get cardNothing => 'Gib eine Kartennummer oder einen Namen ein.';

  @override
  String get cardShowNumber => 'Kartennummer zeigen';

  @override
  String get cardHideNumber => 'Kartennummer verbergen';

  @override
  String get cardShowCode => 'Prüfnummer zeigen';

  @override
  String get cardHideCode => 'Prüfnummer verbergen';

  @override
  String get cardCopyNumber => 'Kartennummer kopieren';

  @override
  String get cardCopyExpiry => 'Ablaufdatum kopieren';

  @override
  String get cardCopyName => 'Namen auf der Karte kopieren';

  @override
  String get cardCopyCode => 'Prüfnummer kopieren';

  @override
  String get spotSettingsFirstDay =>
      'Wähle den Tag, an dem deine Wochen beginnen, für Agenda, Routinen und Monatskalender.';

  @override
  String get spotSettingsPictograms =>
      'Schalte Piktogramme ein: Jeder Knopf zeigt ein großes Symbol und darunter klein seinen Text.';

  @override
  String get spotRoutinePause =>
      'Im Urlaub? Pausieren… hält diese Routine an, bis zu einem Tag oder bis Fortsetzen.';

  @override
  String get spotPersonBankAccounts =>
      'Halte hier die Bankkonten dieser Person fest, mit IBAN, BIC und Kontoinhaber.';

  @override
  String get spotFinancesAddCard =>
      'Karte hinzufügen… legt eine Zahlungskarte in einem Konto ab, Nummer und Prüfnummer verborgen.';

  @override
  String attachmentMenu(String name) {
    return 'Mehr für $name';
  }

  @override
  String get attachmentOpen => 'Öffnen';

  @override
  String get attachmentSaveAs => 'Speichern unter…';

  @override
  String get attachmentSaveTitle => 'Anhang speichern';

  @override
  String get attachmentNotShared => 'Ein Anhang wurde nicht geteilt.';

  @override
  String get attachmentNotSharedTitle => 'Anhang nicht geteilt';

  @override
  String get attachmentNotWrittenCause =>
      'Die Datei konnte für die andere App nicht geschrieben werden.';

  @override
  String get attachmentNoAppCause => 'Keine App hier kann die Datei annehmen.';

  @override
  String get attachmentNotSaved => 'Ein Anhang wurde nicht gespeichert.';

  @override
  String get attachmentNotSavedTitle => 'Anhang nicht gespeichert';

  @override
  String get attachmentNotSavedCause =>
      'Die Datei konnte dort nicht geschrieben werden.';

  @override
  String get attachmentNotSavedFix =>
      'Wähle einen anderen Ordner und speichere erneut; der Anhang selbst ist unverändert.';

  @override
  String get spotAttachmentMenu =>
      'Das ⋮ eines Anhangs gibt eine Kopie heraus oder verschiebt ihn in eine andere Notiz.';

  @override
  String get attachmentReadNow => 'Text jetzt lesen';

  @override
  String get attachmentMoveTo => 'In andere Notiz verschieben …';

  @override
  String get attachmentMakeNote => 'Eigene Notiz daraus machen';

  @override
  String attachmentMoved(String title) {
    return 'Nach „$title“ verschoben';
  }

  @override
  String get attachmentImport => 'Importieren …';

  @override
  String get attachmentNoText => 'Im Anhang wurde kein Text gefunden.';

  @override
  String get attachmentReadingNow => 'Der Text wird gelesen …';

  @override
  String get attachmentNotMoved => 'Ein Anhang wurde nicht verschoben.';

  @override
  String get attachmentNotMovedTitle => 'Anhang nicht verschoben';

  @override
  String get attachmentNotMovedCause =>
      'Der Anhang oder eine der Notizen wurde inzwischen geändert.';

  @override
  String get attachmentImportPeopleTitle => 'Diese Kontakte importieren?';

  @override
  String attachmentImportPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Die Datei enthält $count Kontakte. Jeder wird zu einer Person.',
      one: 'Die Datei enthält 1 Kontakt. Er wird zu einer Person.',
    );
    return '$_temp0';
  }

  @override
  String get attachmentImportNoPeople => 'Die Datei enthält keinen Kontakt.';

  @override
  String get attachmentImportEventsTitle => 'Diese Termine importieren?';

  @override
  String get attachmentImportEventsBecome => 'Jeder wird zu einer Erinnerung.';

  @override
  String get attachmentImportEventsSkipped => 'Nicht importiert';

  @override
  String get attachmentImportNoEvents =>
      'Die Datei enthält keinen Termin, der sich importieren lässt.';

  @override
  String attachmentImportedEvents(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Erinnerungen angelegt.',
      one: '1 Erinnerung angelegt.',
    );
    return '$_temp0';
  }

  @override
  String get calendarSkipCancelled => 'Abgesagt';

  @override
  String get calendarSkipNoStart => 'Hat kein Datum';

  @override
  String get calendarSkipNoTitle => 'Hat keinen Titel';

  @override
  String get calendarSkipRepetition =>
      'Wiederholt sich auf eine Art, die Old Brain Fix nicht wiederholen kann';

  @override
  String get calendarSkipPast => 'Ist schon vorbei';

  @override
  String get calendarSkipAlready => 'Ist schon da';

  @override
  String calendarEventZone(String zone) {
    return 'Uhrzeit wie für $zone angegeben, nicht umgerechnet';
  }

  @override
  String get calendarNotRead =>
      'Die Datei ist keine Kalenderdatei, die Old Brain Fix lesen kann.';
}
