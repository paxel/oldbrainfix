import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix'**
  String get appTitle;

  /// No description provided for @noNotesYet.
  ///
  /// In en, this message translates to:
  /// **'Nothing captured yet.'**
  String get noNotesYet;

  /// No description provided for @captureTooltip.
  ///
  /// In en, this message translates to:
  /// **'Capture a Note'**
  String get captureTooltip;

  /// No description provided for @captureHint.
  ///
  /// In en, this message translates to:
  /// **'What\'s on your mind?'**
  String get captureHint;

  /// No description provided for @capturePhotoHint.
  ///
  /// In en, this message translates to:
  /// **'A few words about it (optional)'**
  String get capturePhotoHint;

  /// No description provided for @photo.
  ///
  /// In en, this message translates to:
  /// **'Photo'**
  String get photo;

  /// No description provided for @voice.
  ///
  /// In en, this message translates to:
  /// **'Voice'**
  String get voice;

  /// No description provided for @gallery.
  ///
  /// In en, this message translates to:
  /// **'Gallery'**
  String get gallery;

  /// Capture button and "+" fan way that fills the capture screen from the clipboard.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get paste;

  /// Line above the capture field after Paste found nothing usable on the clipboard.
  ///
  /// In en, this message translates to:
  /// **'Nothing to paste: the clipboard holds no text and no picture.'**
  String get pasteEmpty;

  /// No description provided for @text.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get text;

  /// Topmost entry of the Agenda's "+" fan (obf-1141): opens an empty Note in the full Note editor instead of the quick note.
  ///
  /// In en, this message translates to:
  /// **'Editor'**
  String get captureFanEditor;

  /// No description provided for @captureFanClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get captureFanClose;

  /// Screen reader hint of the long press on the lock screen's + (#282, obf-1277): it opens text capture at once, without the fan. Lowercase, as Android reads it after "Double-tap and hold to".
  ///
  /// In en, this message translates to:
  /// **'write a Note at once'**
  String get captureLongPressHint;

  /// Screen reader action of the lock screen's + on the iPhone (#282, obf-1277), the long press's: opens text capture at once, without the fan.
  ///
  /// In en, this message translates to:
  /// **'Write a Note at once'**
  String get captureLongPressAction;

  /// No description provided for @photoMissing.
  ///
  /// In en, this message translates to:
  /// **'Photo not on this device'**
  String get photoMissing;

  /// No description provided for @morePhotos.
  ///
  /// In en, this message translates to:
  /// **'+{count}'**
  String morePhotos(int count);

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @dismissAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get dismissAnnouncement;

  /// No description provided for @areasTitle.
  ///
  /// In en, this message translates to:
  /// **'Areas'**
  String get areasTitle;

  /// No description provided for @noAreasYet.
  ///
  /// In en, this message translates to:
  /// **'No Areas yet. Tap + to make one.'**
  String get noAreasYet;

  /// No description provided for @noTopicsYet.
  ///
  /// In en, this message translates to:
  /// **'No Topics yet. Notes can sit in the Area itself, or tap + to make a Topic.'**
  String get noTopicsYet;

  /// No description provided for @newArea.
  ///
  /// In en, this message translates to:
  /// **'New Area'**
  String get newArea;

  /// A button of the Areas list's top bar, with two Areas or more (obf-1089, obf-1315): shows a move handle on each Area row until Done.
  ///
  /// In en, this message translates to:
  /// **'Rearrange'**
  String get rearrangeAreas;

  /// The button in the place of ⋮ on the Areas list while rearranging (obf-1089): hides the move handles again; the order is kept.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get rearrangeDone;

  /// No description provided for @newTopic.
  ///
  /// In en, this message translates to:
  /// **'New Topic'**
  String get newTopic;

  /// No description provided for @nameHint.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get nameHint;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @rename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get rename;

  /// Under the name field of New Area or Rename of an Area when another Area has the typed name, whatever its case (obf-1220); the button is greyed out.
  ///
  /// In en, this message translates to:
  /// **'Another Area is called so already.'**
  String get areaNameTaken;

  /// Under the name field of New Topic or Rename of a Topic when another Topic of the same Area has the typed name, whatever its case (obf-1220); the button is greyed out.
  ///
  /// In en, this message translates to:
  /// **'Another Topic of this Area is called so already.'**
  String get topicNameTaken;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @areaLook.
  ///
  /// In en, this message translates to:
  /// **'Colour and icon'**
  String get areaLook;

  /// In a Topic's menu (obf-1156): opens the page that picks its icon, shown in its Area's colour.
  ///
  /// In en, this message translates to:
  /// **'Icon'**
  String get topicLook;

  /// No description provided for @colourHeading.
  ///
  /// In en, this message translates to:
  /// **'Colour'**
  String get colourHeading;

  /// No description provided for @iconHeading.
  ///
  /// In en, this message translates to:
  /// **'Icon'**
  String get iconHeading;

  /// No description provided for @noColour.
  ///
  /// In en, this message translates to:
  /// **'No colour'**
  String get noColour;

  /// No description provided for @noIcon.
  ///
  /// In en, this message translates to:
  /// **'No icon'**
  String get noIcon;

  /// A colour of an Area (obf-1425), for a screen reader and on a long press or hover. The key is its stored value after a c.
  ///
  /// In en, this message translates to:
  /// **'{colour, select, c620E1C{Dark wine red} cC62828{Red} cFF8A65{Salmon} cFF9999{Light pink} c993300{Rust} cEF6C00{Orange} cF9A825{Amber} cD1B275{Sand} c544B1C{Dark olive} c9E9D24{Olive} cD9D4BF{Cream} c669900{Grass green} cAED581{Light green} c1B5E20{Dark green} c2E7D32{Green} c33E600{Bright green} c2A4633{Fir green} c8CBAAB{Sage green} c00838F{Petrol} c00EBC4{Turquoise} c1565C0{Blue} c4FC3F7{Light blue} c283593{Dark blue} c8C75FF{Blue violet} cB2A6F2{Lavender} c6A1B9A{Purple} cC8BFD9{Pale lilac} c462A46{Aubergine} cFF1AD9{Bright pink} cBA68C8{Orchid} cAD1457{Raspberry} cF06292{Pink} cF2A6CC{Pale pink} c202020{Black} c8D6E63{Brown} c546E7A{Blue grey} other{Colour}}'**
  String areaColourName(String colour);

  /// No description provided for @ownEmoji.
  ///
  /// In en, this message translates to:
  /// **'Your own emoji'**
  String get ownEmoji;

  /// No description provided for @ownEmojiHint.
  ///
  /// In en, this message translates to:
  /// **'Type or paste one emoji'**
  String get ownEmojiHint;

  /// No description provided for @ownEmojiRefused.
  ///
  /// In en, this message translates to:
  /// **'Only a single emoji can be the symbol.'**
  String get ownEmojiRefused;

  /// What a symbol of an Area or a Topic shows (obf-1424), for a screen reader and on a long press or hover.
  ///
  /// In en, this message translates to:
  /// **'{icon, select, home{Home} kitchen{Fridge} cleaning{Broom} laundry{Washing machine} bed{Bed} repairs{Spanner} garden{Garden} sofa{Sofa} chair{Chair} bath{Bath} shower{Shower} toilet{Toilet} door{Door} window{Window} stairs{Stairs} heating{Thermometer} water{Water} plug{Plug} recycling{Recycling} tools{Tools} painting{Paint roller} ironing{Iron} tv{TV} flats{Block of flats} lock{Lock} boxes{Box} food{Knife and fork} coffee{Cup} cake{Cake} pizza{Pizza} burger{Burger} icecream{Ice cream} bread{Croissant} egg{Egg} wine{Wine glass} beer{Beer} soup{Soup} grill{Barbecue} cookie{Cookie} health{Heart} doctor{Medical cross} medication{Medicine} relax{Lotus flower} sport{Dumbbell} running{Running} cycling{Cycling} heartbeat{Heartbeat} vaccine{Vaccination} wheelchair{Wheelchair} walking{Walking} sleep{Moon} eye{Eye} ear{Ear} plaster{Plaster} hands{Washing hands} meditation{Meditation} money{Piggy bank} shopping{Shopping trolley} bank{Bank} receipt{Receipt} gift{Present} card{Bank card} cash{Banknotes} wallet{Wallet} bag{Shopping bag} shop{Shop} growth{Rising line} percent{Percent} insurance{Shield} contract{Handshake} diamond{Diamond} clothes{Clothes hanger} ticket{Ticket} family{Family} kids{Child} meetings{Group} party{Party} phone{Mobile phone} mail{Envelope} person{Person} friends{Two people} oldpeople{Old person} pram{Pram} chat{Speech bubble} call{Phone receiver} smile{Smiling face} help{Hand with heart} church{Church} mosque{Mosque} synagogue{Synagogue} temple{Temple} globe{Globe} pets{Paw} plants{Flower} sun{Sun} beetle{Beetle} bird{Bird} rabbit{Rabbit} fish{Fish} tree{Tree} grass{Grass} leaf{Leaf} farm{Tractor} mountain{Mountains} sea{Waves} snow{Snowflake} cloud{Cloud} storm{Thunderstorm} volcano{Volcano} car{Car} travel{Plane} bus{Bus} train{Train} boat{Ship} beach{Beach umbrella} map{Map} hotel{Hotel bed} motorbike{Motorbike} scooter{Scooter} lorry{Lorry} campervan{Van} rocket{Rocket} luggage{Suitcase} rucksack{Rucksack} compass{Compass} pin{Place marker} signpost{Signpost} fuel{Petrol pump} parking{Parking} anchor{Anchor} castle{Castle} idcard{ID card} lights{Traffic light} work{Briefcase} school{Graduation cap} computer{Laptop} book{Book} science{Lab flask} idea{Light bulb} code{Code} document{Document} event{Calendar page} folder{Folder} clip{Paper clip} pencil{Pencil} calculator{Calculator} printer{Printer} clock{Clock} chart{Bar chart} factory{Factory} law{Judge’s hammer} microscope{Microscope} megaphone{Megaphone} languages{Languages} maths{Sum sign} robot{Robot} music{Music note} photo{Camera} movie{Film clapper} games{Game controller} art{Paint palette} crafts{Paintbrush} hiking{Hiking} football{Football} piano{Piano} headphones{Headphones} microphone{Microphone} radio{Radio} theatre{Theatre masks} museum{Museum} puzzle{Puzzle piece} dice{Dice} scissors{Scissors} basketball{Basketball} tennis{Tennis} volleyball{Volleyball} golf{Golf} swimming{Swimming} sailing{Sailing boat} surfing{Surfing} skiing{Skiing} martialarts{Martial arts} fishing{Fish hook} nightout{Drink and music} trophy{Trophy} racing{Chequered flag} star{Star} flag{Flag} bolt{Lightning bolt} key{Key} brain{Head with cogwheel} bell{Bell} warning{Warning} question{Question mark} magic{Sparkles} hourglass{Hourglass} bookmark{Bookmark} fire{Fire} heartbroken{Broken heart} award{Award} pushpin{Drawing pin} other{Icon}}'**
  String iconName(String icon);

  /// Heads the home symbols an Area or a Topic can have (obf-1424).
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get iconThemeHome;

  /// Heads the food and drink symbols an Area or a Topic can have (obf-1424).
  ///
  /// In en, this message translates to:
  /// **'Food and drink'**
  String get iconThemeFood;

  /// Heads the health and fitness symbols an Area or a Topic can have (obf-1424).
  ///
  /// In en, this message translates to:
  /// **'Health and fitness'**
  String get iconThemeHealth;

  /// Heads the money and shopping symbols an Area or a Topic can have (obf-1424).
  ///
  /// In en, this message translates to:
  /// **'Money and shopping'**
  String get iconThemeMoney;

  /// Heads the people symbols an Area or a Topic can have (obf-1424).
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get iconThemePeople;

  /// Heads the animals and nature symbols an Area or a Topic can have (obf-1424).
  ///
  /// In en, this message translates to:
  /// **'Animals and nature'**
  String get iconThemeAnimals;

  /// Heads the travel symbols an Area or a Topic can have (obf-1424).
  ///
  /// In en, this message translates to:
  /// **'Travel'**
  String get iconThemeTravel;

  /// Heads the work and school symbols an Area or a Topic can have (obf-1424).
  ///
  /// In en, this message translates to:
  /// **'Work and school'**
  String get iconThemeWork;

  /// Heads the hobbies symbols an Area or a Topic can have (obf-1424).
  ///
  /// In en, this message translates to:
  /// **'Hobbies'**
  String get iconThemeHobby;

  /// Heads the signs symbols an Area or a Topic can have (obf-1424).
  ///
  /// In en, this message translates to:
  /// **'Signs'**
  String get iconThemeSigns;

  /// No description provided for @deleteAreaQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete the Area “{name}”?'**
  String deleteAreaQuestion(String name);

  /// No description provided for @deleteTopicQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete the Topic “{name}”?'**
  String deleteTopicQuestion(String name);

  /// No description provided for @topicsGoToo.
  ///
  /// In en, this message translates to:
  /// **'Its Topics are deleted with it.'**
  String get topicsGoToo;

  /// No description provided for @notesInside.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Note inside.} other{{count} Notes inside.}}'**
  String notesInside(int count);

  /// No description provided for @whereNotesGo.
  ///
  /// In en, this message translates to:
  /// **'Where should they go?'**
  String get whereNotesGo;

  /// Under an Area's name in the Areas list on the phone while it is deleted beside the app, before its Notes are counted (obf-1093).
  ///
  /// In en, this message translates to:
  /// **'Being deleted…'**
  String get areaDeletingStarted;

  /// Under an Area's name in the Areas list on the phone while it is deleted beside the app (obf-1093): how many of its Notes went to Unsorted or the trash so far.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Being deleted: {moved} of 1 Note moved} other{Being deleted: {moved} of {count} Notes moved}}'**
  String areaDeleting(int moved, int count);

  /// Announced at the top on the phone when deleting an Area beside the app failed (obf-1093).
  ///
  /// In en, this message translates to:
  /// **'The Area could not be deleted.'**
  String get areaDeleteFailed;

  /// Title of the dialog behind 'areaDeleteFailed'.
  ///
  /// In en, this message translates to:
  /// **'Area not deleted'**
  String get areaDeleteFailedTitle;

  /// The cause in the dialog behind 'areaDeleteFailed'.
  ///
  /// In en, this message translates to:
  /// **'Not all of its Notes could be moved.'**
  String get areaDeleteFailedCause;

  /// The fix in the dialog behind 'areaDeleteFailed'.
  ///
  /// In en, this message translates to:
  /// **'The Notes already moved stay where they went. Delete the Area again to move the rest.'**
  String get areaDeleteFailedFix;

  /// No description provided for @moveToUnsorted.
  ///
  /// In en, this message translates to:
  /// **'Move to Unsorted'**
  String get moveToUnsorted;

  /// No description provided for @moveToArea.
  ///
  /// In en, this message translates to:
  /// **'Move to “{area}”'**
  String moveToArea(String area);

  /// No description provided for @unsorted.
  ///
  /// In en, this message translates to:
  /// **'Unsorted'**
  String get unsorted;

  /// No description provided for @fileInto.
  ///
  /// In en, this message translates to:
  /// **'File into…'**
  String get fileInto;

  /// The filter field at the top of File into…
  ///
  /// In en, this message translates to:
  /// **'Filter Areas and Topics'**
  String get fileIntoFilterHint;

  /// Heading over the last three places this Device filed into, at the top of File into…
  ///
  /// In en, this message translates to:
  /// **'Filed into recently'**
  String get fileIntoRecent;

  /// The row at the end of File into… that makes an Area and files into it
  ///
  /// In en, this message translates to:
  /// **'New Area…'**
  String get fileIntoNewArea;

  /// The row under an Area in File into… that makes a Topic there and files into it
  ///
  /// In en, this message translates to:
  /// **'New Topic…'**
  String get fileIntoNewTopic;

  /// The + in front of a folded Area in File into… (obf-1262, obf-1371): shows the Area's Topics under it
  ///
  /// In en, this message translates to:
  /// **'Show its Topics'**
  String get fileIntoUnfold;

  /// The − in front of an open Area in File into… (obf-1262, obf-1371): hides the Area's Topics again
  ///
  /// In en, this message translates to:
  /// **'Hide its Topics'**
  String get fileIntoFold;

  /// The + in front of a folded Area or Topic in Merge into… and Add to Note… (obf-1371): shows what is under it
  ///
  /// In en, this message translates to:
  /// **'Show its Notes'**
  String get mergeIntoUnfold;

  /// The − in front of an open Area or Topic in Merge into… and Add to Note… (obf-1371): hides what is under it again
  ///
  /// In en, this message translates to:
  /// **'Hide its Notes'**
  String get mergeIntoFold;

  /// File into… when nothing matches the filter
  ///
  /// In en, this message translates to:
  /// **'No Area or Topic matches.'**
  String get fileIntoNoMatch;

  /// No description provided for @firstStartTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Old Brain Fix'**
  String get firstStartTitle;

  /// No description provided for @firstStartIntro.
  ///
  /// In en, this message translates to:
  /// **'How does Old Brain Fix start on this Device?'**
  String get firstStartIntro;

  /// No description provided for @firstStartNew.
  ///
  /// In en, this message translates to:
  /// **'New to Old Brain Fix'**
  String get firstStartNew;

  /// No description provided for @firstStartNewDetail.
  ///
  /// In en, this message translates to:
  /// **'Start with a set of Areas to pick from.'**
  String get firstStartNewDetail;

  /// No description provided for @firstStartDevice.
  ///
  /// In en, this message translates to:
  /// **'Add a Device of mine'**
  String get firstStartDevice;

  /// No description provided for @firstStartDeviceDetail.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix runs on another Device of yours. Pair with it, and everything comes over.'**
  String get firstStartDeviceDetail;

  /// No description provided for @hostContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get hostContinue;

  /// No description provided for @starterSetTitle.
  ///
  /// In en, this message translates to:
  /// **'Pick your Areas'**
  String get starterSetTitle;

  /// No description provided for @starterSetIntro.
  ///
  /// In en, this message translates to:
  /// **'Here is a start. Untick what you don\'t need — you can change everything later.'**
  String get starterSetIntro;

  /// No description provided for @starterSetDone.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get starterSetDone;

  /// No description provided for @starterHousehold.
  ///
  /// In en, this message translates to:
  /// **'Household'**
  String get starterHousehold;

  /// No description provided for @starterKitchen.
  ///
  /// In en, this message translates to:
  /// **'Kitchen'**
  String get starterKitchen;

  /// No description provided for @starterGarden.
  ///
  /// In en, this message translates to:
  /// **'Garden'**
  String get starterGarden;

  /// No description provided for @starterCleaning.
  ///
  /// In en, this message translates to:
  /// **'Cleaning'**
  String get starterCleaning;

  /// No description provided for @starterWork.
  ///
  /// In en, this message translates to:
  /// **'Work'**
  String get starterWork;

  /// No description provided for @starterMeetings.
  ///
  /// In en, this message translates to:
  /// **'Meetings'**
  String get starterMeetings;

  /// No description provided for @starterToSortOut.
  ///
  /// In en, this message translates to:
  /// **'To sort out'**
  String get starterToSortOut;

  /// No description provided for @starterCar.
  ///
  /// In en, this message translates to:
  /// **'Car'**
  String get starterCar;

  /// No description provided for @starterService.
  ///
  /// In en, this message translates to:
  /// **'Service'**
  String get starterService;

  /// No description provided for @starterRepairs.
  ///
  /// In en, this message translates to:
  /// **'Repairs'**
  String get starterRepairs;

  /// No description provided for @starterHealth.
  ///
  /// In en, this message translates to:
  /// **'Health'**
  String get starterHealth;

  /// No description provided for @starterDoctor.
  ///
  /// In en, this message translates to:
  /// **'Doctor'**
  String get starterDoctor;

  /// No description provided for @starterMedication.
  ///
  /// In en, this message translates to:
  /// **'Medication'**
  String get starterMedication;

  /// No description provided for @searchAllHint.
  ///
  /// In en, this message translates to:
  /// **'Search all Notes'**
  String get searchAllHint;

  /// No description provided for @searchAreaHint.
  ///
  /// In en, this message translates to:
  /// **'Search this Area'**
  String get searchAreaHint;

  /// No description provided for @searchTopicHint.
  ///
  /// In en, this message translates to:
  /// **'Search this Topic'**
  String get searchTopicHint;

  /// No description provided for @clearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get clearSearch;

  /// Beside a filter word such as +area: in the popup under a search field that completes a search filter (obf-1361): the filter keeps the Notes it names. {filter} is searchFilterKind, searchFilterArea, searchFilterTopic or searchFilterTag.
  ///
  /// In en, this message translates to:
  /// **'Keep: {filter}'**
  String searchFilterKeep(String filter);

  /// Beside a filter word such as -area: in the popup under a search field that completes a search filter (obf-1361): the filter leaves out the Notes it names. {filter} is searchFilterKind, searchFilterArea, searchFilterTopic or searchFilterTag.
  ///
  /// In en, this message translates to:
  /// **'Leave out: {filter}'**
  String searchFilterLeaveOut(String filter);

  /// What the filter word kind: looks at, in searchFilterKeep and searchFilterLeaveOut (obf-1361): a Note's Kind.
  ///
  /// In en, this message translates to:
  /// **'Kind'**
  String get searchFilterKind;

  /// What the filter word area: looks at, in searchFilterKeep and searchFilterLeaveOut (obf-1361): a Note's Area.
  ///
  /// In en, this message translates to:
  /// **'Area'**
  String get searchFilterArea;

  /// What the filter word topic: looks at, in searchFilterKeep and searchFilterLeaveOut (obf-1361): a Note's Topic.
  ///
  /// In en, this message translates to:
  /// **'Topic'**
  String get searchFilterTopic;

  /// What the filter word tag: looks at, in searchFilterKeep and searchFilterLeaveOut (obf-1361): a Note's tags.
  ///
  /// In en, this message translates to:
  /// **'Tag'**
  String get searchFilterTag;

  /// What a screen reader reads for the popup under a search field that completes a search filter (obf-1361).
  ///
  /// In en, this message translates to:
  /// **'Search filters'**
  String get searchFilterSuggestions;

  /// No description provided for @nothingFound.
  ///
  /// In en, this message translates to:
  /// **'No Note matches.'**
  String get nothingFound;

  /// No description provided for @findingsMore.
  ///
  /// In en, this message translates to:
  /// **'+{count} more'**
  String findingsMore(int count);

  /// Name of the button that shows two versions of a text beside each other, the older left, the newer right, and of the page it opens on the phone (obf-1421): in Inspect in the Ask chat, the AI review, a Note's History and a Conflict.
  ///
  /// In en, this message translates to:
  /// **'Side by side'**
  String get sideBySide;

  /// Name of the same button on the desktop while the two versions stand beside each other; shows the changes below each other again.
  ///
  /// In en, this message translates to:
  /// **'One below the other'**
  String get sideBySideOff;

  /// Heading over the right side of two versions beside each other in a Note's History: the text as it is now; the left side is headed by the date of the older one.
  ///
  /// In en, this message translates to:
  /// **'Now'**
  String get sideBySideNow;

  /// Name of the button in the top bar of a PDF or of a Note with a table or code that lays the page on its side, whatever way the phone is held (obf-1420).
  ///
  /// In en, this message translates to:
  /// **'Turn sideways'**
  String get pageTurnSideways;

  /// Name of the same button while the page lies on its side; turns it upright again.
  ///
  /// In en, this message translates to:
  /// **'Turn upright'**
  String get pageTurnUpright;

  /// No description provided for @findInNote.
  ///
  /// In en, this message translates to:
  /// **'Find in Note'**
  String get findInNote;

  /// No description provided for @findCount.
  ///
  /// In en, this message translates to:
  /// **'{at} of {count}'**
  String findCount(int at, int count);

  /// No description provided for @findNone.
  ///
  /// In en, this message translates to:
  /// **'Not in this Note'**
  String get findNone;

  /// No description provided for @findPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous place found'**
  String get findPrevious;

  /// No description provided for @findNext.
  ///
  /// In en, this message translates to:
  /// **'Next place found'**
  String get findNext;

  /// No description provided for @findClose.
  ///
  /// In en, this message translates to:
  /// **'Close the find bar'**
  String get findClose;

  /// No description provided for @noNotesHere.
  ///
  /// In en, this message translates to:
  /// **'No Notes here yet. Tap + to add one.'**
  String get noNotesHere;

  /// No description provided for @noteTitle.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get noteTitle;

  /// No description provided for @importance.
  ///
  /// In en, this message translates to:
  /// **'Importance'**
  String get importance;

  /// No description provided for @importanceUnimportant.
  ///
  /// In en, this message translates to:
  /// **'Unimportant'**
  String get importanceUnimportant;

  /// No description provided for @importanceNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get importanceNormal;

  /// No description provided for @importanceImportant.
  ///
  /// In en, this message translates to:
  /// **'Important'**
  String get importanceImportant;

  /// No description provided for @capturedHeading.
  ///
  /// In en, this message translates to:
  /// **'Captured'**
  String get capturedHeading;

  /// No description provided for @amend.
  ///
  /// In en, this message translates to:
  /// **'Add to Note'**
  String get amend;

  /// No description provided for @amendHint.
  ///
  /// In en, this message translates to:
  /// **'What\'s new?'**
  String get amendHint;

  /// The Note editor's action that opens the box adding a part (a Section) to an existing Note; a Note being made has none (obf-1072).
  ///
  /// In en, this message translates to:
  /// **'Add a part'**
  String get addAPart;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// Heading of the first of the Note editor's four groups under the text (obf-1073), over the badges of the Note's settings: Kind, Importance, Area and Topic, Captured, Show on the Agenda, Hidden from AI.
  ///
  /// In en, this message translates to:
  /// **'This Note'**
  String get editorGroupThisNote;

  /// Heading of the last of the Note editor's four groups (obf-1073), over Merge into…, Add to a Shopping List and Move to trash.
  ///
  /// In en, this message translates to:
  /// **'Tidy'**
  String get editorGroupTidy;

  /// No description provided for @moveToTrash.
  ///
  /// In en, this message translates to:
  /// **'Move to trash'**
  String get moveToTrash;

  /// No description provided for @trashTitle.
  ///
  /// In en, this message translates to:
  /// **'Trash'**
  String get trashTitle;

  /// No description provided for @trashEmpty.
  ///
  /// In en, this message translates to:
  /// **'The trash is empty.'**
  String get trashEmpty;

  /// Bar action of the Trash that deletes everything in it for good at once (obf-1095).
  ///
  /// In en, this message translates to:
  /// **'Empty the trash now'**
  String get trashEmptyNow;

  /// The question before emptying the trash when only Notes go (obf-1095).
  ///
  /// In en, this message translates to:
  /// **'{notes, plural, =1{Delete 1 Note for good? It can\'t come back.} other{Delete {notes} Notes for good? They can\'t come back.}}'**
  String trashEmptyNotes(int notes);

  /// The question before emptying the trash when only Routines and Reminders go (obf-1095).
  ///
  /// In en, this message translates to:
  /// **'{routines, plural, =1{Delete 1 Routine for good? It can\'t come back.} other{Delete {routines} Routines for good? They can\'t come back.}}'**
  String trashEmptyRoutines(int routines);

  /// The question before emptying the trash when Notes and Routines or Reminders go (obf-1095).
  ///
  /// In en, this message translates to:
  /// **'Delete {notes, plural, =1{1 Note} other{{notes} Notes}} and {routines, plural, =1{1 Routine} other{{routines} Routines}} for good? They can\'t come back.'**
  String trashEmptyBoth(int notes, int routines);

  /// The confirm button of the question before emptying the trash (obf-1095).
  ///
  /// In en, this message translates to:
  /// **'Delete for good'**
  String get deleteForGood;

  /// Announced at the top on the phone when emptying the trash beside the app failed (obf-1095).
  ///
  /// In en, this message translates to:
  /// **'The trash could not be emptied.'**
  String get trashEmptyFailed;

  /// Title of the dialog behind 'trashEmptyFailed'.
  ///
  /// In en, this message translates to:
  /// **'Trash not emptied'**
  String get trashEmptyFailedTitle;

  /// The cause in the dialog behind 'trashEmptyFailed'.
  ///
  /// In en, this message translates to:
  /// **'The Notes in the trash could not be deleted for good.'**
  String get trashEmptyFailedCause;

  /// The fix in the dialog behind 'trashEmptyFailed'.
  ///
  /// In en, this message translates to:
  /// **'What was not deleted stays in the trash. Try again.'**
  String get trashEmptyFailedFix;

  /// No description provided for @restore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restore;

  /// No description provided for @goneIn.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Deleted for good within a day} =1{Deleted for good in 1 day} other{Deleted for good in {count} days}}'**
  String goneIn(int count);

  /// No description provided for @trashThem.
  ///
  /// In en, this message translates to:
  /// **'Move to trash'**
  String get trashThem;

  /// No description provided for @orderByImportance.
  ///
  /// In en, this message translates to:
  /// **'Order by Importance'**
  String get orderByImportance;

  /// No description provided for @orderByTime.
  ///
  /// In en, this message translates to:
  /// **'Order by time'**
  String get orderByTime;

  /// No description provided for @hideUnimportant.
  ///
  /// In en, this message translates to:
  /// **'Hide unimportant Notes'**
  String get hideUnimportant;

  /// No description provided for @showUnimportant.
  ///
  /// In en, this message translates to:
  /// **'Show unimportant Notes'**
  String get showUnimportant;

  /// No description provided for @addHere.
  ///
  /// In en, this message translates to:
  /// **'Add here'**
  String get addHere;

  /// In the fan of the browser's '+': a Note, captured as on the Agenda.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get addFanNote;

  /// No description provided for @newChecklist.
  ///
  /// In en, this message translates to:
  /// **'New Checklist'**
  String get newChecklist;

  /// No description provided for @newShoppingList.
  ///
  /// In en, this message translates to:
  /// **'New Shopping List'**
  String get newShoppingList;

  /// No description provided for @newTally.
  ///
  /// In en, this message translates to:
  /// **'New Tally'**
  String get newTally;

  /// No description provided for @newFrog.
  ///
  /// In en, this message translates to:
  /// **'New Frog'**
  String get newFrog;

  /// No description provided for @kindName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get kindName;

  /// No description provided for @kindNameMissing.
  ///
  /// In en, this message translates to:
  /// **'Give it a name.'**
  String get kindNameMissing;

  /// No description provided for @topicChoice.
  ///
  /// In en, this message translates to:
  /// **'Topic'**
  String get topicChoice;

  /// No description provided for @mergeInto.
  ///
  /// In en, this message translates to:
  /// **'Merge into…'**
  String get mergeInto;

  /// No description provided for @noOtherNotes.
  ///
  /// In en, this message translates to:
  /// **'There is no other Note to merge into.'**
  String get noOtherNotes;

  /// Picks another Note and adds the capture to it as a Section; on an Unsorted Note's card, Merge into… under this name (#308)
  ///
  /// In en, this message translates to:
  /// **'Add to Note…'**
  String get addToNote;

  /// Heading over the last three Notes this Device added to, at the top of Add to Note…
  ///
  /// In en, this message translates to:
  /// **'Added to recently'**
  String get addToNoteRecent;

  /// No description provided for @noNoteToAddTo.
  ///
  /// In en, this message translates to:
  /// **'There is no Note to add to.'**
  String get noNoteToAddTo;

  /// No description provided for @locationExplainTitle.
  ///
  /// In en, this message translates to:
  /// **'Remember where you were?'**
  String get locationExplainTitle;

  /// No description provided for @locationExplainBody.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix can note where you are when you capture a Note, so “nees mor sauce” still makes sense days later. Name your own places, like Home or Work, and a Note says “Home” instead of coordinates. The place goes only where its Note goes: to your own Devices, and to the people of a Shared Area you file the Note in. Never to anyone else.'**
  String get locationExplainBody;

  /// No description provided for @notNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get notNow;

  /// No description provided for @allowLocation.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get allowLocation;

  /// No description provided for @locationNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix may not use your location, so it cannot tell where you are.'**
  String get locationNotAllowed;

  /// No description provided for @locationUnknown.
  ///
  /// In en, this message translates to:
  /// **'The phone could not find out where you are.'**
  String get locationUnknown;

  /// No description provided for @namedPlacesTitle.
  ///
  /// In en, this message translates to:
  /// **'Named Places'**
  String get namedPlacesTitle;

  /// No description provided for @noNamedPlacesYet.
  ///
  /// In en, this message translates to:
  /// **'No Named Places yet. Go to a spot like Home or Work and tap + to name it.'**
  String get noNamedPlacesYet;

  /// No description provided for @newNamedPlace.
  ///
  /// In en, this message translates to:
  /// **'Name this place'**
  String get newNamedPlace;

  /// No description provided for @editNamedPlace.
  ///
  /// In en, this message translates to:
  /// **'Rename or resize'**
  String get editNamedPlace;

  /// No description provided for @namedPlaceHint.
  ///
  /// In en, this message translates to:
  /// **'Name, like Home'**
  String get namedPlaceHint;

  /// No description provided for @radiusHeading.
  ///
  /// In en, this message translates to:
  /// **'Counts within'**
  String get radiusHeading;

  /// No description provided for @radiusMetres.
  ///
  /// In en, this message translates to:
  /// **'{metres} m'**
  String radiusMetres(int metres);

  /// No description provided for @deleteNamedPlaceQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete the Named Place “{name}”?'**
  String deleteNamedPlaceQuestion(String name);

  /// No description provided for @deleteNamedPlaceDetail.
  ///
  /// In en, this message translates to:
  /// **'Notes captured there show their coordinates again.'**
  String get deleteNamedPlaceDetail;

  /// No description provided for @agendaToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get agendaToday;

  /// No description provided for @agendaTomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get agendaTomorrow;

  /// No description provided for @nothingToday.
  ///
  /// In en, this message translates to:
  /// **'Nothing due today. Capture a thought from the Dashboard.'**
  String get nothingToday;

  /// Heading of a day on the Agenda after tomorrow: its weekday and date, as in "Thursday, 29 Oct".
  ///
  /// In en, this message translates to:
  /// **'{day}'**
  String agendaDay(DateTime day);

  /// Heading of a folded day on the Agenda (obf-1305): the day's heading (Today, Tomorrow or its weekday and date) and how many entries it holds, as in "Thursday, 18 Dec · 3".
  ///
  /// In en, this message translates to:
  /// **'{day} · {count}'**
  String agendaDayFolded(String day, int count);

  /// Under the heading of a day after tomorrow on the Agenda when nothing is due that day.
  ///
  /// In en, this message translates to:
  /// **'Nothing planned'**
  String get nothingPlanned;

  /// No description provided for @justCaptured.
  ///
  /// In en, this message translates to:
  /// **'Just captured'**
  String get justCaptured;

  /// No description provided for @allNotesTitle.
  ///
  /// In en, this message translates to:
  /// **'All Notes'**
  String get allNotesTitle;

  /// The Agenda's entry in the sidebar of the big-screen layout (obf-1148).
  ///
  /// In en, this message translates to:
  /// **'Agenda'**
  String get sidebarAgenda;

  /// No description provided for @newRoutineTooltip.
  ///
  /// In en, this message translates to:
  /// **'New Routine or Reminder'**
  String get newRoutineTooltip;

  /// No description provided for @routineOrReminder.
  ///
  /// In en, this message translates to:
  /// **'Routine, Reminder, Frog or Session'**
  String get routineOrReminder;

  /// No description provided for @routine.
  ///
  /// In en, this message translates to:
  /// **'Routine'**
  String get routine;

  /// No description provided for @reminder.
  ///
  /// In en, this message translates to:
  /// **'Reminder'**
  String get reminder;

  /// The one entry, in a Note card's menus, the Note editor's "+", the quick note's alarm clock and the desktop's Note dialog, that opens the editor of a new Routine or Reminder for the Note, starting as a Reminder (once).
  ///
  /// In en, this message translates to:
  /// **'Remind me…'**
  String get remindMe;

  /// Entry in every menu that gives a Note a Routine, a Reminder, a Frog or a Session (a card's ⋮ and alarm clock, the Note editor's +), in Advanced, that opens the editor of a new Session run from the Note.
  ///
  /// In en, this message translates to:
  /// **'Session…'**
  String get spawnSession;

  /// No description provided for @newRoutine.
  ///
  /// In en, this message translates to:
  /// **'New Routine'**
  String get newRoutine;

  /// No description provided for @newReminder.
  ///
  /// In en, this message translates to:
  /// **'New Reminder'**
  String get newReminder;

  /// No description provided for @routineWhatHint.
  ///
  /// In en, this message translates to:
  /// **'What is to be done?'**
  String get routineWhatHint;

  /// No description provided for @fromNote.
  ///
  /// In en, this message translates to:
  /// **'From the Note'**
  String get fromNote;

  /// No description provided for @noteGone.
  ///
  /// In en, this message translates to:
  /// **'The Note is gone'**
  String get noteGone;

  /// No description provided for @scheduleSentenceLabel.
  ///
  /// In en, this message translates to:
  /// **'When'**
  String get scheduleSentenceLabel;

  /// No description provided for @scheduleSentenceHint.
  ///
  /// In en, this message translates to:
  /// **'Every day at 08:00'**
  String get scheduleSentenceHint;

  /// No description provided for @scheduleSentenceUnknown.
  ///
  /// In en, this message translates to:
  /// **'Marked words are not understood and change nothing.'**
  String get scheduleSentenceUnknown;

  /// No description provided for @scheduleSentenceAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Switch to Simple to type.'**
  String get scheduleSentenceAdvanced;

  /// The chip that sets a new Reminder to an hour from now, with its time (#271).
  ///
  /// In en, this message translates to:
  /// **'In 1 h, {time}'**
  String quickInAnHour(String time);

  /// The chip that sets a new Reminder to 19:00 today, with its time.
  ///
  /// In en, this message translates to:
  /// **'Tonight {time}'**
  String quickTonight(String time);

  /// The chip that sets a new Reminder to tomorrow when this Device's Quiet Hours end, with its time.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow {time}'**
  String quickTomorrow(String time);

  /// The chip that sets a new Reminder to a week from today when the Quiet Hours end, with its time.
  ///
  /// In en, this message translates to:
  /// **'In a week, {time}'**
  String quickInAWeek(String time);

  /// No description provided for @scheduleSimple.
  ///
  /// In en, this message translates to:
  /// **'Simple'**
  String get scheduleSimple;

  /// No description provided for @scheduleAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get scheduleAdvanced;

  /// No description provided for @repeatOnce.
  ///
  /// In en, this message translates to:
  /// **'Once'**
  String get repeatOnce;

  /// No description provided for @repeatEvery.
  ///
  /// In en, this message translates to:
  /// **'Every …'**
  String get repeatEvery;

  /// No description provided for @repeatWeekdays.
  ///
  /// In en, this message translates to:
  /// **'Weekdays'**
  String get repeatWeekdays;

  /// No description provided for @repeatMonthDay.
  ///
  /// In en, this message translates to:
  /// **'Monthly on a day'**
  String get repeatMonthDay;

  /// No description provided for @repeatMonthWeekday.
  ///
  /// In en, this message translates to:
  /// **'Monthly on a weekday'**
  String get repeatMonthWeekday;

  /// No description provided for @dayOfMonthLabel.
  ///
  /// In en, this message translates to:
  /// **'Day of the month'**
  String get dayOfMonthLabel;

  /// No description provided for @monthDaySkipped.
  ///
  /// In en, this message translates to:
  /// **'Months without this day are skipped.'**
  String get monthDaySkipped;

  /// No description provided for @whichInMonthLabel.
  ///
  /// In en, this message translates to:
  /// **'Which one in the month'**
  String get whichInMonthLabel;

  /// No description provided for @nthOption.
  ///
  /// In en, this message translates to:
  /// **'{which, select, 1{First} 2{Second} 3{Third} 4{Fourth} other{Last}}'**
  String nthOption(String which);

  /// No description provided for @weekdayLabel.
  ///
  /// In en, this message translates to:
  /// **'Weekday'**
  String get weekdayLabel;

  /// No description provided for @endsLabel.
  ///
  /// In en, this message translates to:
  /// **'Ends'**
  String get endsLabel;

  /// No description provided for @endNever.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get endNever;

  /// No description provided for @endOnDay.
  ///
  /// In en, this message translates to:
  /// **'On a day'**
  String get endOnDay;

  /// No description provided for @endAfterCount.
  ///
  /// In en, this message translates to:
  /// **'After a number of times'**
  String get endAfterCount;

  /// No description provided for @endLastDay.
  ///
  /// In en, this message translates to:
  /// **'Last day'**
  String get endLastDay;

  /// No description provided for @endCountLabel.
  ///
  /// In en, this message translates to:
  /// **'How many times'**
  String get endCountLabel;

  /// No description provided for @endCountExplain.
  ///
  /// In en, this message translates to:
  /// **'Each time of day counts separately.'**
  String get endCountExplain;

  /// No description provided for @unitTimes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{time} other{times}}'**
  String unitTimes(int count);

  /// No description provided for @everyLabel.
  ///
  /// In en, this message translates to:
  /// **'Every'**
  String get everyLabel;

  /// No description provided for @fewer.
  ///
  /// In en, this message translates to:
  /// **'Fewer'**
  String get fewer;

  /// No description provided for @more.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get more;

  /// No description provided for @unitMinutes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{minute} other{minutes}}'**
  String unitMinutes(int count);

  /// No description provided for @unitHours.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{hour} other{hours}}'**
  String unitHours(int count);

  /// No description provided for @unitDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{day} other{days}}'**
  String unitDays(int count);

  /// No description provided for @unitWeeks.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{week} other{weeks}}'**
  String unitWeeks(int count);

  /// No description provided for @unitMonths.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{month} other{months}}'**
  String unitMonths(int count);

  /// No description provided for @unitYears.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{year} other{years}}'**
  String unitYears(int count);

  /// No description provided for @startsOn.
  ///
  /// In en, this message translates to:
  /// **'Starts'**
  String get startsOn;

  /// No description provided for @onDay.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get onDay;

  /// No description provided for @timesHeading.
  ///
  /// In en, this message translates to:
  /// **'Times of day'**
  String get timesHeading;

  /// No description provided for @allDay.
  ///
  /// In en, this message translates to:
  /// **'All day'**
  String get allDay;

  /// No description provided for @addTime.
  ///
  /// In en, this message translates to:
  /// **'Add a time'**
  String get addTime;

  /// No description provided for @removeTime.
  ///
  /// In en, this message translates to:
  /// **'Remove {time}'**
  String removeTime(String time);

  /// No description provided for @rruleLabel.
  ///
  /// In en, this message translates to:
  /// **'Repeat rule (RRULE)'**
  String get rruleLabel;

  /// No description provided for @rruleHelper.
  ///
  /// In en, this message translates to:
  /// **'Leave empty for once. Example: FREQ=MONTHLY;BYDAY=1MO'**
  String get rruleHelper;

  /// No description provided for @rruleInvalid.
  ///
  /// In en, this message translates to:
  /// **'Not a rule this app understands: {detail}'**
  String rruleInvalid(String detail);

  /// No description provided for @nextOccurrences.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get nextOccurrences;

  /// No description provided for @neverDue.
  ///
  /// In en, this message translates to:
  /// **'This never comes up.'**
  String get neverDue;

  /// No description provided for @deleteRoutineQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete this Routine? It stays in the trash for 30 days. Its Note stays.'**
  String get deleteRoutineQuestion;

  /// No description provided for @deleteReminderQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete this Reminder? It stays in the trash for 30 days. Its Note stays.'**
  String get deleteReminderQuestion;

  /// No description provided for @routinesHeading.
  ///
  /// In en, this message translates to:
  /// **'Routines and Reminders'**
  String get routinesHeading;

  /// No description provided for @everyNDays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Every day} other{Every {count} days}}'**
  String everyNDays(int count);

  /// No description provided for @everyNWeeks.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Every week} other{Every {count} weeks}}'**
  String everyNWeeks(int count);

  /// No description provided for @everyNMonths.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Every month} other{Every {count} months}}'**
  String everyNMonths(int count);

  /// No description provided for @everyNYears.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Every year} other{Every {count} years}}'**
  String everyNYears(int count);

  /// No description provided for @onWeekdays.
  ///
  /// In en, this message translates to:
  /// **'Every {days}'**
  String onWeekdays(String days);

  /// No description provided for @onceOn.
  ///
  /// In en, this message translates to:
  /// **'Once, {date}'**
  String onceOn(String date);

  /// No description provided for @ruleSummary.
  ///
  /// In en, this message translates to:
  /// **'Rule: {rule}'**
  String ruleSummary(String rule);

  /// No description provided for @everyMonthOnDay.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Every month on day {day}} other{Every {count} months on day {day}}}'**
  String everyMonthOnDay(int count, int day);

  /// No description provided for @everyMonthOnNth.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Every month on the {nth} {weekday}} other{Every {count} months on the {nth} {weekday}}}'**
  String everyMonthOnNth(int count, String nth, String weekday);

  /// No description provided for @nthWord.
  ///
  /// In en, this message translates to:
  /// **'{which, select, 1{first} 2{second} 3{third} 4{fourth} other{last}}'**
  String nthWord(String which);

  /// No description provided for @repeatUntil.
  ///
  /// In en, this message translates to:
  /// **'{repeat}, until {date}'**
  String repeatUntil(String repeat, String date);

  /// No description provided for @repeatCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{repeat}, once} other{{repeat}, {count} times}}'**
  String repeatCount(int count, String repeat);

  /// No description provided for @markDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get markDone;

  /// No description provided for @notFiled.
  ///
  /// In en, this message translates to:
  /// **'Not filed'**
  String get notFiled;

  /// No description provided for @alarmChannel.
  ///
  /// In en, this message translates to:
  /// **'Routines and Reminders'**
  String get alarmChannel;

  /// No description provided for @snooze.
  ///
  /// In en, this message translates to:
  /// **'Snooze'**
  String get snooze;

  /// No description provided for @snoozeQuestion.
  ///
  /// In en, this message translates to:
  /// **'Remind me again in …'**
  String get snoozeQuestion;

  /// No description provided for @snooze10.
  ///
  /// In en, this message translates to:
  /// **'10 min'**
  String get snooze10;

  /// No description provided for @snooze30.
  ///
  /// In en, this message translates to:
  /// **'30 min'**
  String get snooze30;

  /// No description provided for @snooze60.
  ///
  /// In en, this message translates to:
  /// **'1 h'**
  String get snooze60;

  /// A Snooze choice in whole hours (obf-1339), such as 2 h.
  ///
  /// In en, this message translates to:
  /// **'{hours} h'**
  String snoozeHours(int hours);

  /// Settings row (obf-1339): how long Snooze's three choices wait.
  ///
  /// In en, this message translates to:
  /// **'Snooze choices'**
  String get snoozeLevel;

  /// No description provided for @snoozeLevelDetail.
  ///
  /// In en, this message translates to:
  /// **'How long Snooze waits. Longer choices help when you put something off until the evening.'**
  String get snoozeLevelDetail;

  /// No description provided for @snoozeLevelNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get snoozeLevelNormal;

  /// No description provided for @snoozeLevelLazy.
  ///
  /// In en, this message translates to:
  /// **'Lazy'**
  String get snoozeLevelLazy;

  /// No description provided for @snoozeLevelDepression.
  ///
  /// In en, this message translates to:
  /// **'Depression'**
  String get snoozeLevelDepression;

  /// A Snooze level with its three choices, such as Lazy: 1 h, 2 h, 3 h (obf-1339).
  ///
  /// In en, this message translates to:
  /// **'{level}: {choices}'**
  String snoozeLevelChoice(String level, String choices);

  /// Beside Snooze on an Occurrence's notification, in the Agenda row's menu and in the Note editor's Due line (#269): opens Skip and Tomorrow. CONTEXT.md, Not today.
  ///
  /// In en, this message translates to:
  /// **'Not today'**
  String get notToday;

  /// In the menu of an Occurrence's row on the Agenda (#270): opens the Routine or Reminder editor, as a tap on the row opens its Note.
  ///
  /// In en, this message translates to:
  /// **'Edit schedule'**
  String get editSchedule;

  /// The text of an Occurrence's notification once Not today was tapped, above Skip and Tomorrow (#269).
  ///
  /// In en, this message translates to:
  /// **'Skip it, or tomorrow at the same time?'**
  String get notTodayQuestion;

  /// A Not today choice (#269): the Occurrence is neither Done nor Missed, and rings no more. CONTEXT.md, Skip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get skip;

  /// A Not today choice (#269): skips the Occurrence and adds a one-time one of the same Routine the day after, at the same time.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get notTodayTomorrow;

  /// Under a skipped Occurrence on the Agenda, struck through for the day (#269).
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get occurrenceSkipped;

  /// Under an Occurrence on the Agenda that Not today ▸ Tomorrow skipped (#269); its one-time Occurrence shows the day after.
  ///
  /// In en, this message translates to:
  /// **'The day after instead'**
  String get occurrenceTomorrowInstead;

  /// Under the one-time Occurrence that Not today ▸ Tomorrow added, on the Agenda and in the Routine's history log (#269).
  ///
  /// In en, this message translates to:
  /// **'From the day before'**
  String get occurrenceFromDayBefore;

  /// At the top of the Agenda when an Occurrence's notification was tapped and the Occurrence was Done meanwhile, so the Agenda lists it nowhere (obf-1039).
  ///
  /// In en, this message translates to:
  /// **'Already done'**
  String get notificationAlreadyDone;

  /// At the top of the Agenda when an Occurrence's notification was tapped and the Occurrence was skipped meanwhile, so the Agenda lists it nowhere (obf-1039).
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get notificationSkipped;

  /// No description provided for @alarmsBanner.
  ///
  /// In en, this message translates to:
  /// **'Alarms may come late or not at all: a permission is missing. Tap to fix it.'**
  String get alarmsBanner;

  /// No description provided for @setupTitle.
  ///
  /// In en, this message translates to:
  /// **'Set up alarms'**
  String get setupTitle;

  /// No description provided for @setupStep.
  ///
  /// In en, this message translates to:
  /// **'Step {step} of {count}'**
  String setupStep(int step, int count);

  /// No description provided for @setupAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get setupAllow;

  /// No description provided for @setupGranted.
  ///
  /// In en, this message translates to:
  /// **'Allowed'**
  String get setupGranted;

  /// No description provided for @setupNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get setupNext;

  /// No description provided for @setupDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get setupDone;

  /// No description provided for @permNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get permNotifications;

  /// No description provided for @permNotificationsWhy.
  ///
  /// In en, this message translates to:
  /// **'Routines and Reminders show up as notifications. Tick them off as Done or snooze them right there, even on the lock screen.'**
  String get permNotificationsWhy;

  /// No description provided for @permExactAlarms.
  ///
  /// In en, this message translates to:
  /// **'Alarms on the minute'**
  String get permExactAlarms;

  /// No description provided for @permExactAlarmsWhy.
  ///
  /// In en, this message translates to:
  /// **'Without this, Android may bring an alarm up to a quarter of an hour late. Turn it on for Old Brain Fix on the page that opens.'**
  String get permExactAlarmsWhy;

  /// No description provided for @permFullScreen.
  ///
  /// In en, this message translates to:
  /// **'Full-screen alarms'**
  String get permFullScreen;

  /// No description provided for @permFullScreenWhy.
  ///
  /// In en, this message translates to:
  /// **'Lets a Routine you keep ignoring turn into a full-screen alarm you can\'t miss, if you switch that on for it. Turn it on for Old Brain Fix on the page that opens.'**
  String get permFullScreenWhy;

  /// No description provided for @permAlarms.
  ///
  /// In en, this message translates to:
  /// **'Alarms'**
  String get permAlarms;

  /// No description provided for @permAlarmsWhy.
  ///
  /// In en, this message translates to:
  /// **'Lets a Routine you keep ignoring turn into an alarm that rings through silent mode and Focus, if you switch that on for it. Allow it in the dialog that opens, or for Old Brain Fix in Settings.'**
  String get permAlarmsWhy;

  /// No description provided for @catchUpTitle.
  ///
  /// In en, this message translates to:
  /// **'Missed while the phone was off'**
  String get catchUpTitle;

  /// No description provided for @catchUpOne.
  ///
  /// In en, this message translates to:
  /// **'One alarm was Missed. Open the app to see it.'**
  String get catchUpOne;

  /// No description provided for @catchUpMany.
  ///
  /// In en, this message translates to:
  /// **'{count} alarms were Missed. Open the app to see them.'**
  String catchUpMany(String count);

  /// No description provided for @missedTitle.
  ///
  /// In en, this message translates to:
  /// **'Missed'**
  String get missedTitle;

  /// No description provided for @missedTimes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{once} other{{count} times}}'**
  String missedTimes(int count);

  /// No description provided for @missedMore.
  ///
  /// In en, this message translates to:
  /// **'and {count} more'**
  String missedMore(int count);

  /// No description provided for @missedSeen.
  ///
  /// In en, this message translates to:
  /// **'Seen'**
  String get missedSeen;

  /// No description provided for @renagHeading.
  ///
  /// In en, this message translates to:
  /// **'Re-nag'**
  String get renagHeading;

  /// No description provided for @renagSummary.
  ///
  /// In en, this message translates to:
  /// **'Rings again every {minutes} min until Done'**
  String renagSummary(int minutes);

  /// No description provided for @renagExplain.
  ///
  /// In en, this message translates to:
  /// **'An ignored alarm rings again at this interval until it is Done or snoozed, or until the next one is due; then it counts as Missed. A Reminder stops at midnight.'**
  String get renagExplain;

  /// No description provided for @renagThis.
  ///
  /// In en, this message translates to:
  /// **'This one'**
  String get renagThis;

  /// No description provided for @renagDevice.
  ///
  /// In en, this message translates to:
  /// **'Default on this phone'**
  String get renagDevice;

  /// No description provided for @renagDeviceDefault.
  ///
  /// In en, this message translates to:
  /// **'Default ({minutes} min)'**
  String renagDeviceDefault(int minutes);

  /// No description provided for @renagMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String renagMinutes(int minutes);

  /// No description provided for @ringChannel.
  ///
  /// In en, this message translates to:
  /// **'Full-screen alarms'**
  String get ringChannel;

  /// No description provided for @escalatedChannel.
  ///
  /// In en, this message translates to:
  /// **'Escalated alarms'**
  String get escalatedChannel;

  /// No description provided for @quietChannel.
  ///
  /// In en, this message translates to:
  /// **'Routines and Reminders in the Quiet Hours'**
  String get quietChannel;

  /// The button in the Agenda's top bar (obf-1304) that makes today a quiet day: everything shows, nothing notifies (obf-1044).
  ///
  /// In en, this message translates to:
  /// **'Quiet today'**
  String get quietToday;

  /// The line at the top of the Agenda while today is a quiet day (obf-1044).
  ///
  /// In en, this message translates to:
  /// **'Quiet day until midnight'**
  String get quietDayLine;

  /// The button in the Agenda's top bar in the place of Quiet today while today is quiet (obf-1304): ends the quiet day now, as End on its line does. The desktop's Agenda button has the same words.
  ///
  /// In en, this message translates to:
  /// **'End quiet day'**
  String get endQuietDay;

  /// Tooltip and screen reader label of the Agenda's + (obf-1304), which fans out New Reminder, New Routine and, in Advanced, New Session.
  ///
  /// In en, this message translates to:
  /// **'New Reminder, Routine or Session'**
  String get agendaPlus;

  /// The button on the quiet day's line that ends it now (obf-1044).
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get quietDayEnd;

  /// The Android notification channel of the Heads-ups (obf-1046).
  ///
  /// In en, this message translates to:
  /// **'Heads-ups'**
  String get headsUpChannel;

  /// No description provided for @headsUpsHeading.
  ///
  /// In en, this message translates to:
  /// **'Heads-ups'**
  String get headsUpsHeading;

  /// No description provided for @addHeadsUp.
  ///
  /// In en, this message translates to:
  /// **'Add heads-up'**
  String get addHeadsUp;

  /// No description provided for @removeHeadsUp.
  ///
  /// In en, this message translates to:
  /// **'Remove heads-up'**
  String get removeHeadsUp;

  /// The last item of Add heads-up's menu, which opens a dialog for a number and a unit (obf-1087).
  ///
  /// In en, this message translates to:
  /// **'Custom…'**
  String get headsUpCustom;

  /// No description provided for @headsUpCustomTitle.
  ///
  /// In en, this message translates to:
  /// **'Custom heads-up'**
  String get headsUpCustomTitle;

  /// The label of the custom heads-up dialog's number field.
  ///
  /// In en, this message translates to:
  /// **'How long before'**
  String get headsUpCustomCount;

  /// Under the custom heads-up's number: the numbers its unit takes.
  ///
  /// In en, this message translates to:
  /// **'From 1 to {most}.'**
  String headsUpCustomRange(int most);

  /// No description provided for @headsUpMinutesBefore.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min before'**
  String headsUpMinutesBefore(int minutes);

  /// No description provided for @headsUpHoursBefore.
  ///
  /// In en, this message translates to:
  /// **'{hours} h before'**
  String headsUpHoursBefore(int hours);

  /// No description provided for @headsUpHoursMinutesBefore.
  ///
  /// In en, this message translates to:
  /// **'{hours} h {minutes} min before'**
  String headsUpHoursMinutesBefore(int hours, int minutes);

  /// No description provided for @headsUpDaysBefore.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{1 day before} other{{days} days before}}'**
  String headsUpDaysBefore(int days);

  /// No description provided for @headsUpWeeksBefore.
  ///
  /// In en, this message translates to:
  /// **'{weeks, plural, =1{1 week before} other{{weeks} weeks before}}'**
  String headsUpWeeksBefore(int weeks);

  /// No description provided for @headsUpInMinutes.
  ///
  /// In en, this message translates to:
  /// **'in {minutes} min'**
  String headsUpInMinutes(int minutes);

  /// No description provided for @headsUpInHours.
  ///
  /// In en, this message translates to:
  /// **'in {hours} h'**
  String headsUpInHours(int hours);

  /// No description provided for @headsUpInHoursMinutes.
  ///
  /// In en, this message translates to:
  /// **'in {hours} h {minutes} min'**
  String headsUpInHoursMinutes(int hours, int minutes);

  /// No description provided for @headsUpInDays.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{in 1 day} other{in {days} days}}'**
  String headsUpInDays(int days);

  /// No description provided for @headsUpInWeeks.
  ///
  /// In en, this message translates to:
  /// **'{weeks, plural, =1{in 1 week} other{in {weeks} weeks}}'**
  String headsUpInWeeks(int weeks);

  /// No description provided for @escalationHeading.
  ///
  /// In en, this message translates to:
  /// **'Escalation'**
  String get escalationHeading;

  /// No description provided for @escalationOff.
  ///
  /// In en, this message translates to:
  /// **'Off: it only Re-nags'**
  String get escalationOff;

  /// No description provided for @escalationSummary.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Full-screen alarm after 1 ignored Re-nag} other{Full-screen alarm after {count} ignored Re-nags}}'**
  String escalationSummary(int count);

  /// No description provided for @escalationExplain.
  ///
  /// In en, this message translates to:
  /// **'When this one is ignored again and again, it turns into a full-screen alarm with sound, even over the lock screen. It rings for up to 5 minutes, then Re-nags again, until it is Done or snoozed.'**
  String get escalationExplain;

  /// No description provided for @escalationSwitch.
  ///
  /// In en, this message translates to:
  /// **'Escalate to a full-screen alarm'**
  String get escalationSwitch;

  /// escalationSwitch on the iPhone (#244), which has no full-screen alarm: the escalated Occurrence rings as an AlarmKit alarm.
  ///
  /// In en, this message translates to:
  /// **'Escalate to an iPhone alarm'**
  String get escalationSwitchIphone;

  /// escalationSummary on the iPhone (#244).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{iPhone alarm after 1 ignored Re-nag} other{iPhone alarm after {count} ignored Re-nags}}'**
  String escalationSummaryIphone(int count);

  /// escalationExplain on the iPhone (#244): AlarmKit's own alarm screen with Stop and one Snooze of 10 min.
  ///
  /// In en, this message translates to:
  /// **'When this one is ignored again and again, it rings as an iPhone alarm, through silent mode and Focus, also on the lock screen. Stop counts as Done; Snooze rings it again in 10 min.'**
  String get escalationExplainIphone;

  /// No description provided for @escalationAfter.
  ///
  /// In en, this message translates to:
  /// **'After ignored Re-nags'**
  String get escalationAfter;

  /// Heading of the Routine editor's section on how a Routine or Reminder rings (obf-1256, CONTEXT.md: Ring).
  ///
  /// In en, this message translates to:
  /// **'Ring'**
  String get ringHeading;

  /// Under the Ring heading of the Routine editor (obf-1256).
  ///
  /// In en, this message translates to:
  /// **'Android phones and the desktop ring this Routine with this sound in place of their own; an iPhone keeps its own sound for now. A Device with notifications off or in its Quiet Hours stays silent, and Escalation rings the system\'s alarm sound.'**
  String get ringExplain;

  /// Label of the Ring's sound choice in the Routine editor, and the field's name in the AI review (obf-1256).
  ///
  /// In en, this message translates to:
  /// **'Sound'**
  String get ringSound;

  /// The Ring's first choice: no sound of its own, each Device rings with its own alarm sound (obf-1256).
  ///
  /// In en, this message translates to:
  /// **'This Device\'s sound'**
  String get ringDeviceSound;

  /// Button of the Ring section: plays the sound chosen once (obf-1256).
  ///
  /// In en, this message translates to:
  /// **'Listen'**
  String get ringListen;

  /// Shipped sound `chime`, the app's own alarm sound (obf-1256).
  ///
  /// In en, this message translates to:
  /// **'Chime'**
  String get ringSoundChime;

  /// Shipped sound `bell` (obf-1256).
  ///
  /// In en, this message translates to:
  /// **'Bell'**
  String get ringSoundBell;

  /// Shipped sound `marimba` (obf-1256).
  ///
  /// In en, this message translates to:
  /// **'Marimba'**
  String get ringSoundMarimba;

  /// Shipped sound `pulse` (obf-1256).
  ///
  /// In en, this message translates to:
  /// **'Pulse'**
  String get ringSoundPulse;

  /// Shipped sound `rising` (obf-1256).
  ///
  /// In en, this message translates to:
  /// **'Rising beeps'**
  String get ringSoundRising;

  /// Shipped sound `urgent`, the most urgent of the six (obf-1256).
  ///
  /// In en, this message translates to:
  /// **'Urgent'**
  String get ringSoundUrgent;

  /// In the Routine editor's Ring (obf-1258): before Pick a file… and Record; also the name of the notification channel of an Occurrence ringing with a sound of one's own (CONTEXT.md: Ring).
  ///
  /// In en, this message translates to:
  /// **'Own sound'**
  String get ringOwnSound;

  /// In the Routine editor's Ring (obf-1258): the choice of a sound of one's own that was recorded, before its length.
  ///
  /// In en, this message translates to:
  /// **'Recording'**
  String get ringOwnRecording;

  /// In the Routine editor's Ring (obf-1258): opens the system's file picker for a sound file.
  ///
  /// In en, this message translates to:
  /// **'Pick a file…'**
  String get ringOwnPick;

  /// In the Routine editor's Ring (obf-1258): records a sound of one's own, up to 30 seconds.
  ///
  /// In en, this message translates to:
  /// **'Record'**
  String get ringOwnRecord;

  /// In the Routine editor's Ring (obf-1258): ends the recording of a sound of one's own.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get ringOwnStop;

  /// In the Routine editor's Ring (obf-1258): a file picked lasts 30 seconds or more; its length as m:ss.
  ///
  /// In en, this message translates to:
  /// **'This sound lasts {length}. A sound of your own must be under 30 seconds.'**
  String ringOwnTooLong(String length);

  /// In the Routine editor's Ring (obf-1258): a file picked or a recording made that holds no sound.
  ///
  /// In en, this message translates to:
  /// **'This file holds no sound Old Brain Fix can play.'**
  String get ringOwnNoSound;

  /// In the Routine editor's Ring (obf-1258): Record got no microphone: not allowed, or busy.
  ///
  /// In en, this message translates to:
  /// **'No microphone to record with.'**
  String get ringOwnNoMicrophone;

  /// In the Routine editor's Ring (obf-1258), under a sound of one's own of a Routine in a Shared Area.
  ///
  /// In en, this message translates to:
  /// **'Everyone in this Shared Area hears this sound, and it syncs to their Devices.'**
  String get ringOwnShared;

  /// In the Routine editor's Ring on the iPhone (obf-1258), under a sound of one's own set on another Device: the iPhone does not ring it.
  ///
  /// In en, this message translates to:
  /// **'This iPhone still rings with its own notification sound.'**
  String get ringOwnIphone;

  /// No description provided for @nudgeHeading.
  ///
  /// In en, this message translates to:
  /// **'Remind me to sort it in'**
  String get nudgeHeading;

  /// No description provided for @unsortedBanner.
  ///
  /// In en, this message translates to:
  /// **'{count} Unsorted'**
  String unsortedBanner(int count);

  /// No description provided for @noUnsorted.
  ///
  /// In en, this message translates to:
  /// **'Nothing is Unsorted. Well done!'**
  String get noUnsorted;

  /// No description provided for @nudgeScreenTitle.
  ///
  /// In en, this message translates to:
  /// **'Waiting to be sorted'**
  String get nudgeScreenTitle;

  /// No description provided for @nudgeMore.
  ///
  /// In en, this message translates to:
  /// **'+{count}'**
  String nudgeMore(int count);

  /// No description provided for @nudgeMoreTooltip.
  ///
  /// In en, this message translates to:
  /// **'All Unsorted Notes'**
  String get nudgeMoreTooltip;

  /// No description provided for @nudgeChannel.
  ///
  /// In en, this message translates to:
  /// **'Nudges'**
  String get nudgeChannel;

  /// No description provided for @nudgeTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Note is Unsorted} other{{count} Notes are Unsorted}}'**
  String nudgeTitle(int count);

  /// No description provided for @nudgeBody.
  ///
  /// In en, this message translates to:
  /// **'Tap to sort them.'**
  String get nudgeBody;

  /// No description provided for @nudgeSettingsExplain.
  ///
  /// In en, this message translates to:
  /// **'While anything is Unsorted, a Nudge comes again after this long when you ignore it. In the Quiet Hours Nudges wait until they end; Routines and Reminders show on time but without sound, unless Escalation is on for them; only an all-day one waits until they end.'**
  String get nudgeSettingsExplain;

  /// No description provided for @nudgeRepeat.
  ///
  /// In en, this message translates to:
  /// **'Nudge again after'**
  String get nudgeRepeat;

  /// No description provided for @quietHours.
  ///
  /// In en, this message translates to:
  /// **'Quiet Hours'**
  String get quietHours;

  /// No description provided for @quietFrom.
  ///
  /// In en, this message translates to:
  /// **'From'**
  String get quietFrom;

  /// No description provided for @quietUntil.
  ///
  /// In en, this message translates to:
  /// **'Until'**
  String get quietUntil;

  /// No description provided for @yes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get yes;

  /// No description provided for @no.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get no;

  /// No description provided for @deleteNoteLinkedDetail.
  ///
  /// In en, this message translates to:
  /// **'They stay in the trash with it for 30 days and come back when you restore it.'**
  String get deleteNoteLinkedDetail;

  /// No description provided for @noteInTrash.
  ///
  /// In en, this message translates to:
  /// **'The Note is in the trash'**
  String get noteInTrash;

  /// No description provided for @noteDeleted.
  ///
  /// In en, this message translates to:
  /// **'The Note was deleted'**
  String get noteDeleted;

  /// No description provided for @allowAccess.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get allowAccess;

  /// No description provided for @captureContextTitle.
  ///
  /// In en, this message translates to:
  /// **'Capture Context'**
  String get captureContextTitle;

  /// No description provided for @captureContextIntro.
  ///
  /// In en, this message translates to:
  /// **'Besides when and where, a Note can record more of what was going on. This is off until you switch it on, and stays in the Note on your own devices.'**
  String get captureContextIntro;

  /// No description provided for @calendarContextSwitch.
  ///
  /// In en, this message translates to:
  /// **'Note the running appointment'**
  String get calendarContextSwitch;

  /// No description provided for @calendarContextDetail.
  ///
  /// In en, this message translates to:
  /// **'The event running when a Note is captured, like “during: Dentist”.'**
  String get calendarContextDetail;

  /// No description provided for @bluetoothContextSwitch.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth device'**
  String get bluetoothContextSwitch;

  /// No description provided for @bluetoothContextDetail.
  ///
  /// In en, this message translates to:
  /// **'The device connected when a Note is captured, like your car or headphones.'**
  String get bluetoothContextDetail;

  /// No description provided for @calendarExplainTitle.
  ///
  /// In en, this message translates to:
  /// **'Remember your appointment?'**
  String get calendarExplainTitle;

  /// No description provided for @calendarExplainBody.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix can note the calendar event running when you capture a Note, so it says “during: Dentist” days later. It reads your calendar only at that moment. The event goes only where its Note goes: to your own Devices, and to the people of a Shared Area you file the Note in. Never to anyone else.'**
  String get calendarExplainBody;

  /// No description provided for @bluetoothExplainTitle.
  ///
  /// In en, this message translates to:
  /// **'Remember what was connected?'**
  String get bluetoothExplainTitle;

  /// No description provided for @bluetoothExplainBody.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix can note the Bluetooth device connected when you capture a Note, like your car or your headphones. Android calls this “Nearby devices”; Old Brain Fix only reads the names of connected devices and never searches for others. The name goes only where its Note goes: to your own Devices, and to the people of a Shared Area you file the Note in. Never to anyone else.'**
  String get bluetoothExplainBody;

  /// bluetoothExplainBody on the iPhone (#241), which reads the audio route: no Nearby devices permission.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix can note the Bluetooth device the iPhone plays sound through when you capture a Note, like your car or your headphones. It reads only the name of that device and never searches for others. The name goes only where its Note goes: to your own Devices, and to the people of a Shared Area you file the Note in. Never to anyone else.'**
  String get bluetoothExplainBodyIphone;

  /// No description provided for @bluetoothNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix may not see your Bluetooth devices.'**
  String get bluetoothNotAllowed;

  /// No description provided for @contextSourceApp.
  ///
  /// In en, this message translates to:
  /// **'Shared from {app}'**
  String contextSourceApp(String app);

  /// No description provided for @contextDuring.
  ///
  /// In en, this message translates to:
  /// **'During: {events}'**
  String contextDuring(String events);

  /// No description provided for @contextBluetooth.
  ///
  /// In en, this message translates to:
  /// **'Connected: {devices}'**
  String contextBluetooth(String devices);

  /// In the ⋮ of a Note's card: puts the text of the Note and of its Sections on the clipboard, a Checklist's or Shopping List's Lines as a Markdown task list (#323).
  ///
  /// In en, this message translates to:
  /// **'Copy text'**
  String get copyText;

  /// Under a Section of a Note whose text was edited: when it was edited last.
  ///
  /// In en, this message translates to:
  /// **'Edited {when}'**
  String sectionEdited(String when);

  /// Under a Section of a Note whose text was edited: when it was edited last and the Profile name of who edited it.
  ///
  /// In en, this message translates to:
  /// **'Edited {when} by {name}'**
  String sectionEditedBy(String when, String name);

  /// No description provided for @moreCaptureContext.
  ///
  /// In en, this message translates to:
  /// **'More about the capture'**
  String get moreCaptureContext;

  /// No description provided for @recording.
  ///
  /// In en, this message translates to:
  /// **'Recording…'**
  String get recording;

  /// The big button that ends a voice recording on the capture screen; the screen stays.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stopRecording;

  /// No description provided for @voiceRecording.
  ///
  /// In en, this message translates to:
  /// **'Voice recording'**
  String get voiceRecording;

  /// No description provided for @playRecording.
  ///
  /// In en, this message translates to:
  /// **'Play the voice recording'**
  String get playRecording;

  /// No description provided for @stopPlaying.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stopPlaying;

  /// The playing bar at the top in place of the Note's name while the recording playing is of a locked Area or the App Lock is locked (obf-1155).
  ///
  /// In en, this message translates to:
  /// **'Private recording'**
  String get privateRecording;

  /// No description provided for @microphoneExplainTitle.
  ///
  /// In en, this message translates to:
  /// **'Use the microphone?'**
  String get microphoneExplainTitle;

  /// No description provided for @microphoneExplainBody.
  ///
  /// In en, this message translates to:
  /// **'Voice Notes record what you say, so a thought is kept before it is gone. Old Brain Fix uses the microphone only while you record. The recording goes only where its Note goes: to your own Devices, and to the people of a Shared Area you file the Note in. Never to anyone else.'**
  String get microphoneExplainBody;

  /// No description provided for @microphoneMissing.
  ///
  /// In en, this message translates to:
  /// **'Voice Notes need the microphone.'**
  String get microphoneMissing;

  /// No description provided for @typeInstead.
  ///
  /// In en, this message translates to:
  /// **'Type instead'**
  String get typeInstead;

  /// No description provided for @widgetNothingToday.
  ///
  /// In en, this message translates to:
  /// **'Nothing due today.'**
  String get widgetNothingToday;

  /// No description provided for @speechModelTitle.
  ///
  /// In en, this message translates to:
  /// **'Speech model'**
  String get speechModelTitle;

  /// No description provided for @speechModelIntro.
  ///
  /// In en, this message translates to:
  /// **'Voice Notes get a Transcript you can read and search. Whisper writes it on this phone, in English or German, with a speech model it needs once. The recording is always kept.'**
  String get speechModelIntro;

  /// No description provided for @speechModelSource.
  ///
  /// In en, this message translates to:
  /// **'The download is about {megabytes} MB, comes only from Old Brain Fix\'s own release on GitHub, and is checked against a fixed checksum before it is used. Wi-Fi is best. Nothing else is ever sent or fetched.'**
  String speechModelSource(int megabytes);

  /// Credit for the downloaded Whisper model on the speech model page.
  ///
  /// In en, this message translates to:
  /// **'The speech model is the base model of Whisper by OpenAI, Copyright (c) 2022 OpenAI, under the MIT License.'**
  String get speechModelCredit;

  /// No description provided for @speechModelChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking the speech model…'**
  String get speechModelChecking;

  /// No description provided for @speechModelUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Transcripts are not available on this device. Voice recordings are kept as they are.'**
  String get speechModelUnsupported;

  /// No description provided for @speechModelReady.
  ///
  /// In en, this message translates to:
  /// **'The speech model is ready. Voice Notes are transcribed on this phone.'**
  String get speechModelReady;

  /// No description provided for @speechModelMissing.
  ///
  /// In en, this message translates to:
  /// **'No speech model yet'**
  String get speechModelMissing;

  /// No description provided for @speechModelDownload.
  ///
  /// In en, this message translates to:
  /// **'Download ({megabytes} MB)'**
  String speechModelDownload(int megabytes);

  /// No description provided for @speechModelPick.
  ///
  /// In en, this message translates to:
  /// **'Use a file of my own'**
  String get speechModelPick;

  /// No description provided for @speechModelPickDetail.
  ///
  /// In en, this message translates to:
  /// **'It must be whisper.cpp\'s multilingual ggml-base.bin; any other file is rejected.'**
  String get speechModelPickDetail;

  /// No description provided for @speechModelDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading: {received} of {total} MB'**
  String speechModelDownloading(String received, String total);

  /// No description provided for @speechModelFailed.
  ///
  /// In en, this message translates to:
  /// **'The download did not finish, and nothing was kept. Try again later.'**
  String get speechModelFailed;

  /// No description provided for @speechModelMismatch.
  ///
  /// In en, this message translates to:
  /// **'That is not the expected speech model, so it was not kept.'**
  String get speechModelMismatch;

  /// No description provided for @speechModelSourceModels.
  ///
  /// In en, this message translates to:
  /// **'Each download comes only from Old Brain Fix\'s own release on GitHub and is checked against a fixed checksum before it is used. Wi-Fi is best. Nothing else is ever sent or fetched.'**
  String get speechModelSourceModels;

  /// Credit for the downloadable Whisper models on the speech model page.
  ///
  /// In en, this message translates to:
  /// **'The speech models are the base and small models of Whisper by OpenAI, Copyright (c) 2022 OpenAI, under the MIT License.'**
  String get speechModelCreditModels;

  /// Heading above the choice of Whisper model on the speech model page.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get speechModelChoice;

  /// Radio option for Whisper's base model, with its download size.
  ///
  /// In en, this message translates to:
  /// **'Base, {megabytes} MB'**
  String speechModelBase(int megabytes);

  /// No description provided for @speechModelBaseDetail.
  ///
  /// In en, this message translates to:
  /// **'Faster, and enough for English or German alone.'**
  String get speechModelBaseDetail;

  /// Radio option for Whisper's small model, with its download size.
  ///
  /// In en, this message translates to:
  /// **'Small, {megabytes} MB'**
  String speechModelSmall(int megabytes);

  /// No description provided for @speechModelSmallDetail.
  ///
  /// In en, this message translates to:
  /// **'Better with English words in German speech, but slower, and it needs more memory.'**
  String get speechModelSmallDetail;

  /// No description provided for @speechModelKeepsOne.
  ///
  /// In en, this message translates to:
  /// **'Choosing a model downloads it. Only the chosen model is kept: the one before is deleted once the new one is in place.'**
  String get speechModelKeepsOne;

  /// No description provided for @speechModelPickEither.
  ///
  /// In en, this message translates to:
  /// **'It must be whisper.cpp\'s multilingual ggml-base.bin or ggml-small.bin; any other file is rejected.'**
  String get speechModelPickEither;

  /// The name of the app's Agenda, as a word on its own. Whisper is told it so the word is recognised in speech.
  ///
  /// In en, this message translates to:
  /// **'Agenda'**
  String get agenda;

  /// No description provided for @speechOfferQuestion.
  ///
  /// In en, this message translates to:
  /// **'Transcribe voice Notes on the phone?'**
  String get speechOfferQuestion;

  /// No description provided for @speechOfferDetail.
  ///
  /// In en, this message translates to:
  /// **'Download the speech model ({megabytes} MB) once. It downloads in the background while you go on, and Settings offers it any time later.'**
  String speechOfferDetail(int megabytes);

  /// No description provided for @speechOfferMobileData.
  ///
  /// In en, this message translates to:
  /// **'You are on mobile data. The download uses {megabytes} MB of it.'**
  String speechOfferMobileData(int megabytes);

  /// No description provided for @speechOfferRestored.
  ///
  /// In en, this message translates to:
  /// **'The Backup names the speech model used before: {model}. Download it once. It downloads in the background while you go on, and Settings offers it any time later.'**
  String speechOfferRestored(String model);

  /// No description provided for @speechOfferRestoredFile.
  ///
  /// In en, this message translates to:
  /// **'The Backup names the speech model used before: {model}. It came from a file of your own: pick that file again. Settings offers it any time later.'**
  String speechOfferRestoredFile(String model);

  /// No description provided for @speechOfferPickAgain.
  ///
  /// In en, this message translates to:
  /// **'Pick the file again'**
  String get speechOfferPickAgain;

  /// No description provided for @speechRestoredDownload.
  ///
  /// In en, this message translates to:
  /// **'The speech model from the Backup is not on this phone yet. Download'**
  String get speechRestoredDownload;

  /// No description provided for @speechRestoredPick.
  ///
  /// In en, this message translates to:
  /// **'The speech model from the Backup is not on this phone yet. Pick its file'**
  String get speechRestoredPick;

  /// No description provided for @transcribing.
  ///
  /// In en, this message translates to:
  /// **'Transcribing…'**
  String get transcribing;

  /// No description provided for @historyTitle.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get historyTitle;

  /// No description provided for @streakHeading.
  ///
  /// In en, this message translates to:
  /// **'Streak'**
  String get streakHeading;

  /// No description provided for @streakNow.
  ///
  /// In en, this message translates to:
  /// **'Now'**
  String get streakNow;

  /// No description provided for @streakLongest.
  ///
  /// In en, this message translates to:
  /// **'Longest'**
  String get streakLongest;

  /// No description provided for @lastSevenDays.
  ///
  /// In en, this message translates to:
  /// **'Last 7 days'**
  String get lastSevenDays;

  /// No description provided for @dayAllDone.
  ///
  /// In en, this message translates to:
  /// **'{day}: all Done'**
  String dayAllDone(String day);

  /// No description provided for @dayPartlyDone.
  ///
  /// In en, this message translates to:
  /// **'{day}: partly Done, partly Missed'**
  String dayPartlyDone(String day);

  /// No description provided for @dayMissed.
  ///
  /// In en, this message translates to:
  /// **'{day}: Missed'**
  String dayMissed(String day);

  /// No description provided for @dayOpen.
  ///
  /// In en, this message translates to:
  /// **'{day}: still due'**
  String dayOpen(String day);

  /// No description provided for @dayNothing.
  ///
  /// In en, this message translates to:
  /// **'{day}: nothing due'**
  String dayNothing(String day);

  /// No description provided for @adherenceHeading.
  ///
  /// In en, this message translates to:
  /// **'Adherence'**
  String get adherenceHeading;

  /// No description provided for @adherenceThisWeek.
  ///
  /// In en, this message translates to:
  /// **'This week'**
  String get adherenceThisWeek;

  /// No description provided for @adherenceThisMonth.
  ///
  /// In en, this message translates to:
  /// **'This month'**
  String get adherenceThisMonth;

  /// No description provided for @adherenceLast30Days.
  ///
  /// In en, this message translates to:
  /// **'Last 30 days'**
  String get adherenceLast30Days;

  /// No description provided for @adherenceOf.
  ///
  /// In en, this message translates to:
  /// **'{done} of {total} Done'**
  String adherenceOf(int done, int total);

  /// No description provided for @adherenceNone.
  ///
  /// In en, this message translates to:
  /// **'Nothing yet'**
  String get adherenceNone;

  /// No description provided for @showStreaks.
  ///
  /// In en, this message translates to:
  /// **'Show Streaks on this phone'**
  String get showStreaks;

  /// No description provided for @showStreaksDetail.
  ///
  /// In en, this message translates to:
  /// **'Adherence shows either way.'**
  String get showStreaksDetail;

  /// No description provided for @historyLog.
  ///
  /// In en, this message translates to:
  /// **'Log'**
  String get historyLog;

  /// No description provided for @historyEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing was due yet.'**
  String get historyEmpty;

  /// No description provided for @snoozesHere.
  ///
  /// In en, this message translates to:
  /// **'Snoozes show only as this phone recorded them, for about the last month.'**
  String get snoozesHere;

  /// No description provided for @logDone.
  ///
  /// In en, this message translates to:
  /// **'Done: {time}'**
  String logDone(String time);

  /// No description provided for @logDoneEarly.
  ///
  /// In en, this message translates to:
  /// **'Done early: {time}'**
  String logDoneEarly(String time);

  /// No description provided for @logDoneLate.
  ///
  /// In en, this message translates to:
  /// **'Done late: {time}'**
  String logDoneLate(String time);

  /// No description provided for @logMissed.
  ///
  /// In en, this message translates to:
  /// **'Missed'**
  String get logMissed;

  /// No description provided for @logOpen.
  ///
  /// In en, this message translates to:
  /// **'Due, not Done yet'**
  String get logOpen;

  /// A day of the last seven days in a Routine's history whose Occurrences were all skipped (#269).
  ///
  /// In en, this message translates to:
  /// **'{day}: skipped'**
  String daySkipped(String day);

  /// Beside a period's Adherence in a Routine's history, when Occurrences were skipped in it (#269): "92 % · 3 skipped". Skipped ones are not part of the share.
  ///
  /// In en, this message translates to:
  /// **'{count} skipped'**
  String adherenceSkipped(int count);

  /// An Occurrence in a Routine's history log that was skipped (#269).
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get logSkipped;

  /// An Occurrence in a Routine's history log that Not today ▸ Tomorrow skipped (#269).
  ///
  /// In en, this message translates to:
  /// **'Skipped, the day after instead'**
  String get logSkippedTomorrow;

  /// No description provided for @logComing.
  ///
  /// In en, this message translates to:
  /// **'Still to come'**
  String get logComing;

  /// No description provided for @logSnoozed.
  ///
  /// In en, this message translates to:
  /// **'Snoozed until {time}'**
  String logSnoozed(String time);

  /// No description provided for @calendarTooltip.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get calendarTooltip;

  /// No description provided for @addNoteToCalendar.
  ///
  /// In en, this message translates to:
  /// **'Add to calendar at a time you pick'**
  String get addNoteToCalendar;

  /// No description provided for @addToCalendarAt.
  ///
  /// In en, this message translates to:
  /// **'Add to calendar: {when}'**
  String addToCalendarAt(String when);

  /// No description provided for @shareCalendarFile.
  ///
  /// In en, this message translates to:
  /// **'Share as calendar file'**
  String get shareCalendarFile;

  /// No description provided for @noCalendarApp.
  ///
  /// In en, this message translates to:
  /// **'There is no calendar app to add it to.'**
  String get noCalendarApp;

  /// No description provided for @nothingTakesCalendarFile.
  ///
  /// In en, this message translates to:
  /// **'No app can take the calendar file.'**
  String get nothingTakesCalendarFile;

  /// No description provided for @share.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// No description provided for @exportCalendarFile.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get exportCalendarFile;

  /// No description provided for @allRoutinesTitle.
  ///
  /// In en, this message translates to:
  /// **'All Routines and Reminders'**
  String get allRoutinesTitle;

  /// No description provided for @allRoutinesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No Routines or Reminders yet.'**
  String get allRoutinesEmpty;

  /// No description provided for @calendarPageTitle.
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get calendarPageTitle;

  /// Title of the month calendar and its button in the Agenda's bar: a month's days, each marked when a Reminder, a Routine due once a week or rarer, or an appointment lies on it.
  ///
  /// In en, this message translates to:
  /// **'Month calendar'**
  String get monthCalendarTitle;

  /// No description provided for @monthPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous month'**
  String get monthPrevious;

  /// No description provided for @monthNext.
  ///
  /// In en, this message translates to:
  /// **'Next month'**
  String get monthNext;

  /// What a screen reader says of a day of the month calendar with something on it.
  ///
  /// In en, this message translates to:
  /// **'{day}, something planned'**
  String monthDayPlanned(DateTime day);

  /// No description provided for @calendarReadHeading.
  ///
  /// In en, this message translates to:
  /// **'Read from your calendar'**
  String get calendarReadHeading;

  /// No description provided for @calendarWriteHeading.
  ///
  /// In en, this message translates to:
  /// **'Write to your calendar'**
  String get calendarWriteHeading;

  /// No description provided for @calendarMirrorSwitch.
  ///
  /// In en, this message translates to:
  /// **'Write Routines and Reminders into a calendar'**
  String get calendarMirrorSwitch;

  /// No description provided for @calendarMirrorDetail.
  ///
  /// In en, this message translates to:
  /// **'Your Routines and Reminders appear in a calendar of your choice on this device and follow every change.'**
  String get calendarMirrorDetail;

  /// No description provided for @calendarMirrorIn.
  ///
  /// In en, this message translates to:
  /// **'In “{calendar}”. Tap to choose another calendar.'**
  String calendarMirrorIn(String calendar);

  /// No description provided for @calendarMirrorExplainTitle.
  ///
  /// In en, this message translates to:
  /// **'Write them into your calendar?'**
  String get calendarMirrorExplainTitle;

  /// No description provided for @calendarMirrorExplainBody.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix can write your Routines and Reminders into a calendar you choose and keep them up to date. It only ever changes or removes the events it wrote itself, and turning this off removes them. Wherever that calendar syncs to, they show up too.'**
  String get calendarMirrorExplainBody;

  /// No description provided for @calendarMirrorNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix may not write to your calendar.'**
  String get calendarMirrorNotAllowed;

  /// No description provided for @calendarMirrorNoCalendar.
  ///
  /// In en, this message translates to:
  /// **'There is no calendar on this device to write into.'**
  String get calendarMirrorNoCalendar;

  /// No description provided for @calendarMirrorNotRemoved.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix could not remove the events it wrote from the calendar.'**
  String get calendarMirrorNotRemoved;

  /// No description provided for @agendaCalendarSwitch.
  ///
  /// In en, this message translates to:
  /// **'Show my calendar\'s appointments on the Agenda'**
  String get agendaCalendarSwitch;

  /// No description provided for @agendaCalendarDetail.
  ///
  /// In en, this message translates to:
  /// **'The appointments of the calendars you pick show beside your Routines and Reminders. Nothing is copied.'**
  String get agendaCalendarDetail;

  /// No description provided for @agendaCalendarNonePicked.
  ///
  /// In en, this message translates to:
  /// **'No calendar picked yet. Tap to pick calendars.'**
  String get agendaCalendarNonePicked;

  /// No description provided for @agendaCalendarShows.
  ///
  /// In en, this message translates to:
  /// **'From {calendars}. Tap to pick other calendars.'**
  String agendaCalendarShows(String calendars);

  /// No description provided for @agendaCalendarExplainTitle.
  ///
  /// In en, this message translates to:
  /// **'Show your appointments?'**
  String get agendaCalendarExplainTitle;

  /// No description provided for @agendaCalendarExplainBody.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix can show the appointments of the calendars you pick on the Agenda. It reads them whenever the Agenda shows, keeps no copy and sends nothing anywhere.'**
  String get agendaCalendarExplainBody;

  /// No description provided for @agendaCalendarNoCalendar.
  ///
  /// In en, this message translates to:
  /// **'There is no calendar on this device to read from.'**
  String get agendaCalendarNoCalendar;

  /// No description provided for @agendaCalendarsTitle.
  ///
  /// In en, this message translates to:
  /// **'Calendars on the Agenda'**
  String get agendaCalendarsTitle;

  /// No description provided for @agendaCalendarsHint.
  ///
  /// In en, this message translates to:
  /// **'The Agenda shows the appointments of the calendars picked here.'**
  String get agendaCalendarsHint;

  /// No description provided for @appointmentFromCalendar.
  ///
  /// In en, this message translates to:
  /// **'From the calendar “{calendar}”'**
  String appointmentFromCalendar(String calendar);

  /// No description provided for @appointmentCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy into a Note'**
  String get appointmentCopy;

  /// No description provided for @appointmentNoTitle.
  ///
  /// In en, this message translates to:
  /// **'Appointment without a title'**
  String get appointmentNoTitle;

  /// No description provided for @appointmentSince.
  ///
  /// In en, this message translates to:
  /// **'from {time}'**
  String appointmentSince(String time);

  /// No description provided for @appointmentUntil.
  ///
  /// In en, this message translates to:
  /// **'until {time}'**
  String appointmentUntil(String time);

  /// No description provided for @appointmentPlace.
  ///
  /// In en, this message translates to:
  /// **'Place: {place}'**
  String appointmentPlace(String place);

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsIntro.
  ///
  /// In en, this message translates to:
  /// **'Simple or Advanced and the Trash setting sync to your own Devices; the other settings belong to this phone.'**
  String get settingsIntro;

  /// Hint of the search field at the top of Settings (#282), which filters to the matching settings with their headings.
  ///
  /// In en, this message translates to:
  /// **'Search Settings'**
  String get settingsSearchHint;

  /// Shown in Settings when its search finds no setting (#282).
  ///
  /// In en, this message translates to:
  /// **'No setting matches “{query}”.'**
  String settingsSearchNothing(String query);

  /// A group of Settings (obf-1284), its row on the first page and its page's title.
  ///
  /// In en, this message translates to:
  /// **'Agenda and alarms'**
  String get settingsPageAgenda;

  /// A group of Settings (obf-1284), its row on the first page and its page's title.
  ///
  /// In en, this message translates to:
  /// **'Other features'**
  String get settingsPageOther;

  /// A group of Settings (obf-1284), its row on the first page and its page's title.
  ///
  /// In en, this message translates to:
  /// **'Help'**
  String get settingsPageHelp;

  /// No description provided for @settingsLook.
  ///
  /// In en, this message translates to:
  /// **'Look'**
  String get settingsLook;

  /// Settings, under Look: how dates are written in numbers, on all of the person's Devices (obf-1328).
  ///
  /// In en, this message translates to:
  /// **'Date format'**
  String get dateStyle;

  /// No description provided for @dateStyleDetail.
  ///
  /// In en, this message translates to:
  /// **'How dates show on all your Devices.'**
  String get dateStyleDetail;

  /// The first date format choice, the default, that writes dates as the region the phone reports does, naming 15 December 2026 written so, or as the language writes it without a region that has one of the other choices' forms (obf-1377).
  ///
  /// In en, this message translates to:
  /// **'As the phone\'s region: {date}'**
  String dateStyleRegion(String date);

  /// Settings, under Look, below Date format: the day weeks start on wherever weeks are counted and in the Month calendar, on all of the person's Devices (obf-1376).
  ///
  /// In en, this message translates to:
  /// **'First day of the week'**
  String get firstDay;

  /// Under First day of the week in the Settings (obf-1376).
  ///
  /// In en, this message translates to:
  /// **'The day weeks begin on, on all your Devices.'**
  String get firstDayDetail;

  /// The first day of the week choice that follows the region the phone reports, naming that region's first day, or the language's without a region (obf-1376).
  ///
  /// In en, this message translates to:
  /// **'As the phone\'s region: {day}'**
  String firstDayRegion(String day);

  /// A choice of First day of the week, and the day named in firstDayRegion (obf-1376).
  ///
  /// In en, this message translates to:
  /// **'Monday'**
  String get firstDayMonday;

  /// A choice of First day of the week, and the day named in firstDayRegion (obf-1376).
  ///
  /// In en, this message translates to:
  /// **'Sunday'**
  String get firstDaySunday;

  /// A choice of First day of the week, and the day named in firstDayRegion (obf-1376).
  ///
  /// In en, this message translates to:
  /// **'Saturday'**
  String get firstDaySaturday;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// The switch in Settings > Look that shows every action as a large symbol with its words small under it, on this Device (obf-1422).
  ///
  /// In en, this message translates to:
  /// **'Pictograms'**
  String get pictograms;

  /// Under the switch pictograms.
  ///
  /// In en, this message translates to:
  /// **'Every button and menu entry shows a large symbol, with its text small under it.'**
  String get pictogramsDetail;

  /// The switch in Settings > Look that shows text, icons and tap targets 1.3 times their size on this Device (#224). The desktop calls it Bigger text and icons.
  ///
  /// In en, this message translates to:
  /// **'Fat fingers'**
  String get fatFingers;

  /// Under the switch fatFingers.
  ///
  /// In en, this message translates to:
  /// **'Text, icons and buttons show 1.3 times their size, on top of the system\'s font size, on the Agenda\'s widget too.'**
  String get fatFingersDetail;

  /// Switch in Settings ▸ Look (obf-1143, obf-1204), on by default: every tap that does something shows a green exclamation mark above the finger for a moment, and a long action a second one when it is done, red if it failed.
  ///
  /// In en, this message translates to:
  /// **'Show taps'**
  String get tapMarks;

  /// No description provided for @tapMarksDetail.
  ///
  /// In en, this message translates to:
  /// **'A green \"!\" shows above the finger for a moment when a tap does something. Where the action takes longer, a second one shows when it is done, a red one if it failed.'**
  String get tapMarksDetail;

  /// The choice in Settings > Look, on the desktop in Settings > This computer and View > Text size, of how large the text of Notes, Lines, Sections, the Agenda's rows and Ask's answers shows on this Device, apart from Fat fingers (#326, obf-1019).
  ///
  /// In en, this message translates to:
  /// **'Text size'**
  String get textSize;

  /// Under the choice textSize on the phone.
  ///
  /// In en, this message translates to:
  /// **'How large the text of Notes, Lines, the Agenda and Ask\'s answers shows, on top of the system\'s font size and “Fat fingers”.'**
  String get textSizeDetail;

  /// The text size of textSize as it was before, 1 times.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get textSizeNormal;

  /// The text size of textSize at 1.15 times normal.
  ///
  /// In en, this message translates to:
  /// **'Larger'**
  String get textSizeLarger;

  /// The text size of textSize at 1.3 times normal.
  ///
  /// In en, this message translates to:
  /// **'Largest'**
  String get textSizeLargest;

  /// No description provided for @settingsAlarms.
  ///
  /// In en, this message translates to:
  /// **'Alarms'**
  String get settingsAlarms;

  /// The switch at the top of Settings ▸ Alarms (obf-1261), on by default: off, this phone rings for nothing, as the desktop's "Notifications on this computer" (desktop alertsSwitch).
  ///
  /// In en, this message translates to:
  /// **'Notifications on this phone'**
  String get notificationsHere;

  /// Under the switch notificationsHere.
  ///
  /// In en, this message translates to:
  /// **'Routines, Reminders, Heads-ups and Nudges ring here. Off, this phone stays silent, and the Agenda still shows everything.'**
  String get notificationsHereDetail;

  /// No description provided for @settingsAlarmSetupDetail.
  ///
  /// In en, this message translates to:
  /// **'The permissions alarms need to ring on time.'**
  String get settingsAlarmSetupDetail;

  /// No description provided for @settingsRenagDetail.
  ///
  /// In en, this message translates to:
  /// **'How often an ignored alarm rings again, unless its Routine has its own interval.'**
  String get settingsRenagDetail;

  /// No description provided for @allDayFrom.
  ///
  /// In en, this message translates to:
  /// **'All-day items remind from'**
  String get allDayFrom;

  /// No description provided for @allDayFromDetail.
  ///
  /// In en, this message translates to:
  /// **'Before this time an all-day Routine or Reminder only shows on the Agenda. From it on it rings and Re-nags. Quiet Hours win: it waits until they end, and in them it Re-nags without sound unless Escalation is on.'**
  String get allDayFromDetail;

  /// No description provided for @alarmSound.
  ///
  /// In en, this message translates to:
  /// **'Alarm sound'**
  String get alarmSound;

  /// No description provided for @alarmSoundOwn.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix\'s own chime. Tap to choose another sound of the phone.'**
  String get alarmSoundOwn;

  /// No description provided for @alarmSoundChosen.
  ///
  /// In en, this message translates to:
  /// **'A sound of the phone. Tap to choose another, or Old Brain Fix\'s own chime.'**
  String get alarmSoundChosen;

  /// No description provided for @settingsNudges.
  ///
  /// In en, this message translates to:
  /// **'Nudges'**
  String get settingsNudges;

  /// No description provided for @settingsCapture.
  ///
  /// In en, this message translates to:
  /// **'Capture'**
  String get settingsCapture;

  /// No description provided for @settingsNamedPlacesDetail.
  ///
  /// In en, this message translates to:
  /// **'“Home” or “Work” instead of coordinates. Kept with your Notes, not just on this phone.'**
  String get settingsNamedPlacesDetail;

  /// No description provided for @settingsCaptureContextDetail.
  ///
  /// In en, this message translates to:
  /// **'Bluetooth device with each Note.'**
  String get settingsCaptureContextDetail;

  /// No description provided for @settingsSpeechModelDetail.
  ///
  /// In en, this message translates to:
  /// **'For Transcripts of voice Notes.'**
  String get settingsSpeechModelDetail;

  /// Settings ▸ Capture, Android only (#293): the row of the app's print service, with which printing in any app to the printer Old Brain Fix opens Capture with the printed pages as a PDF.
  ///
  /// In en, this message translates to:
  /// **'Print to Old Brain Fix'**
  String get printService;

  /// The print service row's line while Android lists the service as on (#293).
  ///
  /// In en, this message translates to:
  /// **'On. Print in any app and pick Old Brain Fix as the printer to capture the pages as a PDF.'**
  String get printServiceOn;

  /// The print service row's line while Android lists the service as turned off (#293).
  ///
  /// In en, this message translates to:
  /// **'Off. Turn on Old Brain Fix in Android\'s print settings to print pages into a Note.'**
  String get printServiceOff;

  /// The print service row's line where Android does not tell whether the service is on (#293).
  ///
  /// In en, this message translates to:
  /// **'Turn on Old Brain Fix in Android\'s print settings. Then print in any app and pick Old Brain Fix as the printer to capture the pages as a PDF.'**
  String get printServiceUnknown;

  /// The print service row's button (#293): opens Android's print settings, where the service is turned on or off.
  ///
  /// In en, this message translates to:
  /// **'Open print settings'**
  String get printServiceOpen;

  /// The Autofill row's button while it is off (obf-1197): opens Android's screen that makes Old Brain Fix the Autofill service.
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get autofillServiceTurnOn;

  /// Title of the one row in Settings for filling Logins into other apps and passkeys from them (obf-1215).
  ///
  /// In en, this message translates to:
  /// **'Passwords and passkeys'**
  String get passwordsAndPasskeys;

  /// Under the row 'passwordsAndPasskeys' in Settings, after what is on (obf-1215); payment cards are filled by the same service (obf-1379).
  ///
  /// In en, this message translates to:
  /// **'Your Logins fill passwords in other apps and the browser, your cards fill payment forms, and sites save their passkeys in Logins, after the fingerprint or screen lock.'**
  String get passwordsAndPasskeysDetail;

  /// What the row 'passwordsAndPasskeys' says while the app is Android's Autofill service (obf-1215).
  ///
  /// In en, this message translates to:
  /// **'Passwords on'**
  String get passwordsOn;

  /// What the row 'passwordsAndPasskeys' says while the app is not Android's Autofill service (obf-1215).
  ///
  /// In en, this message translates to:
  /// **'Passwords off'**
  String get passwordsOff;

  /// What the row 'passwordsAndPasskeys' says while Android has the app's passkey provider on, from Android 14 (obf-1215).
  ///
  /// In en, this message translates to:
  /// **'Passkeys on'**
  String get passkeysOn;

  /// What the row 'passwordsAndPasskeys' says while Android has the app's passkey provider off, from Android 14 (obf-1215).
  ///
  /// In en, this message translates to:
  /// **'Passkeys off'**
  String get passkeysOff;

  /// The button of the row 'passwordsAndPasskeys' from Android 14: opens Android's list of providers, where passwords and passkeys are turned on and off (obf-1215).
  ///
  /// In en, this message translates to:
  /// **'Change in Android'**
  String get passwordsChangeInAndroid;

  /// The button of the row 'passwordsAndPasskeys' before Android 14 while the app is the Autofill service: stops it being one (obf-1215).
  ///
  /// In en, this message translates to:
  /// **'Turn off'**
  String get passwordsTurnOff;

  /// No description provided for @settingsHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get settingsHistory;

  /// No description provided for @aboutTitle.
  ///
  /// In en, this message translates to:
  /// **'About Old Brain Fix'**
  String get aboutTitle;

  /// No description provided for @aboutTagline.
  ///
  /// In en, this message translates to:
  /// **'Capture a thought in one tap. Get nagged until it is sorted or done.'**
  String get aboutTagline;

  /// No description provided for @versionLabel.
  ///
  /// In en, this message translates to:
  /// **'Version {version} ({build})'**
  String versionLabel(String version, String build);

  /// Announced when seven taps on the version under About switched the frame-time overlay on.
  ///
  /// In en, this message translates to:
  /// **'Frame times on'**
  String get frameTimesOn;

  /// Announced when seven taps on the version under About switched the frame-time overlay off.
  ///
  /// In en, this message translates to:
  /// **'Frame times off'**
  String get frameTimesOff;

  /// First line of the frame-time overlay: the slowest build and raster of the frames drawn lately, in milliseconds.
  ///
  /// In en, this message translates to:
  /// **'Last frames: build {build} ms, raster {raster} ms'**
  String frameTimesLast(String build, String raster);

  /// Second line of the frame-time overlay: the slowest frame of the last second, start to end, in milliseconds.
  ///
  /// In en, this message translates to:
  /// **'Slowest in the last second: {total} ms'**
  String frameTimesWorst(String total);

  /// No description provided for @documentation.
  ///
  /// In en, this message translates to:
  /// **'Documentation'**
  String get documentation;

  /// About: opens the privacy policy on the documentation site.
  ///
  /// In en, this message translates to:
  /// **'Privacy policy'**
  String get privacyPolicy;

  /// No description provided for @sourceCode.
  ///
  /// In en, this message translates to:
  /// **'Source code'**
  String get sourceCode;

  /// No description provided for @reportProblem.
  ///
  /// In en, this message translates to:
  /// **'Report a problem or an idea'**
  String get reportProblem;

  /// No description provided for @githubIssues.
  ///
  /// In en, this message translates to:
  /// **'GitHub issues'**
  String get githubIssues;

  /// No description provided for @writeTheDeveloper.
  ///
  /// In en, this message translates to:
  /// **'Write to the developer'**
  String get writeTheDeveloper;

  /// No description provided for @buyCoffee.
  ///
  /// In en, this message translates to:
  /// **'Buy me a coffee'**
  String get buyCoffee;

  /// No description provided for @coffeeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'On Ko-fi, if Old Brain Fix helps you'**
  String get coffeeSubtitle;

  /// No description provided for @openSourceLicenses.
  ///
  /// In en, this message translates to:
  /// **'Open-source licenses'**
  String get openSourceLicenses;

  /// No description provided for @dangerButton.
  ///
  /// In en, this message translates to:
  /// **'DON\'T PRESS.\nDANGER'**
  String get dangerButton;

  /// No description provided for @dangerThanks.
  ///
  /// In en, this message translates to:
  /// **'Thank you for using Old Brain Fix!'**
  String get dangerThanks;

  /// No description provided for @settingsPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get settingsPrivacy;

  /// No description provided for @appLock.
  ///
  /// In en, this message translates to:
  /// **'App Lock'**
  String get appLock;

  /// No description provided for @appLockDetail.
  ///
  /// In en, this message translates to:
  /// **'Asks for the PIN before showing your Notes. Capture and alarms never need it.'**
  String get appLockDetail;

  /// No description provided for @appLockOff.
  ///
  /// In en, this message translates to:
  /// **'Turn off the App Lock'**
  String get appLockOff;

  /// No description provided for @unlockApp.
  ///
  /// In en, this message translates to:
  /// **'Unlock Old Brain Fix'**
  String get unlockApp;

  /// No description provided for @lockedTitle.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix is locked'**
  String get lockedTitle;

  /// No description provided for @lockedExplain.
  ///
  /// In en, this message translates to:
  /// **'Unlock to see your Notes. You can capture with + right away.'**
  String get lockedExplain;

  /// No description provided for @unlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get unlock;

  /// No description provided for @unlockBiometrics.
  ///
  /// In en, this message translates to:
  /// **'Unlock with fingerprint or screen lock'**
  String get unlockBiometrics;

  /// unlockBiometrics on the iPhone (#244); the iPhone's passcode is the fallback.
  ///
  /// In en, this message translates to:
  /// **'Unlock with Face ID or Touch ID'**
  String get unlockBiometricsIphone;

  /// No description provided for @biometricsDetail.
  ///
  /// In en, this message translates to:
  /// **'The PIN always works as well.'**
  String get biometricsDetail;

  /// No description provided for @pinLabel.
  ///
  /// In en, this message translates to:
  /// **'PIN'**
  String get pinLabel;

  /// No description provided for @pinAgainLabel.
  ///
  /// In en, this message translates to:
  /// **'PIN again'**
  String get pinAgainLabel;

  /// No description provided for @pinWrong.
  ///
  /// In en, this message translates to:
  /// **'Wrong PIN'**
  String get pinWrong;

  /// No description provided for @pinTooShort.
  ///
  /// In en, this message translates to:
  /// **'At least {count} digits'**
  String pinTooShort(int count);

  /// No description provided for @pinMismatch.
  ///
  /// In en, this message translates to:
  /// **'The two PINs differ'**
  String get pinMismatch;

  /// No description provided for @pinNewTitle.
  ///
  /// In en, this message translates to:
  /// **'New PIN'**
  String get pinNewTitle;

  /// No description provided for @pinNewExplain.
  ///
  /// In en, this message translates to:
  /// **'It unlocks the App Lock and the Area Locks on this phone.'**
  String get pinNewExplain;

  /// A button beside every field that asks for the PIN, and the title of the page it opens (obf-1427).
  ///
  /// In en, this message translates to:
  /// **'Forgot PIN?'**
  String get forgotPin;

  /// Top of the page Forgot PIN? while Backups are set up.
  ///
  /// In en, this message translates to:
  /// **'Enter the passphrase of your Backups, or the recovery key on your Recovery Sheet. Then choose a new PIN. Your Notes stay as they are.'**
  String get forgotPinIntro;

  /// Top of the page Forgot PIN? while no Backups are set up.
  ///
  /// In en, this message translates to:
  /// **'With the passphrase or the Recovery Sheet of your Backups you could set a new PIN here. But Backups are not set up on this phone, so there is neither.'**
  String get forgotPinNoBackups;

  /// The button that checks the passphrase or recovery key and then asks for a new PIN.
  ///
  /// In en, this message translates to:
  /// **'Choose a new PIN'**
  String get forgotPinContinue;

  /// Beside a spinner while the passphrase is checked.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get forgotPinChecking;

  /// Under the form when neither matches.
  ///
  /// In en, this message translates to:
  /// **'This is not the passphrase or recovery key of your Backups. An older passphrase or Recovery Sheet no longer works here.'**
  String get forgotPinWrong;

  /// Heading over forgotPinStaysLocked.
  ///
  /// In en, this message translates to:
  /// **'If you have neither'**
  String get forgotPinNeither;

  /// What a forgotten PIN means without passphrase and Recovery Sheet.
  ///
  /// In en, this message translates to:
  /// **'Nobody can reset the PIN for you. What it locks stays locked on this phone. If you sync with other devices, your synced Notes are still there. If you reinstall the app, it starts without your Notes on this phone.'**
  String get forgotPinStaysLocked;

  /// Under a new PIN's fields and under App Lock in the Settings, while no Backups are set up; the button 'backupSetUp' stands below.
  ///
  /// In en, this message translates to:
  /// **'If you forget this PIN, the passphrase or Recovery Sheet of your Backups lets you back in. You have not set up Backups yet.'**
  String get pinNoWayBack;

  /// A Spotlight (obf-1043) on App Lock in the Settings under Privacy (obf-1427): one sentence of what it does. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Forgot the PIN? The passphrase or Recovery Sheet of your Backups lets you back in.'**
  String get spotSettingsAppLock;

  /// No description provided for @pinChange.
  ///
  /// In en, this message translates to:
  /// **'Change PIN'**
  String get pinChange;

  /// No description provided for @relockAfter.
  ///
  /// In en, this message translates to:
  /// **'Lock again after'**
  String get relockAfter;

  /// No description provided for @relockDetail.
  ///
  /// In en, this message translates to:
  /// **'How long the app may be in the background before it locks again.'**
  String get relockDetail;

  /// No description provided for @relockAtOnce.
  ///
  /// In en, this message translates to:
  /// **'At once'**
  String get relockAtOnce;

  /// No description provided for @areaLocksTitle.
  ///
  /// In en, this message translates to:
  /// **'Area Locks'**
  String get areaLocksTitle;

  /// No description provided for @areaLocksDetail.
  ///
  /// In en, this message translates to:
  /// **'Areas that stay locked even while the app is open.'**
  String get areaLocksDetail;

  /// No description provided for @areaLocksExplain.
  ///
  /// In en, this message translates to:
  /// **'A locked Area and its Notes stay hidden until you unlock it. Its alarms show Masked, “Private Routine, 08:00”, unless you choose to show them in full; they can be checked off either way.'**
  String get areaLocksExplain;

  /// No description provided for @areaLocked.
  ///
  /// In en, this message translates to:
  /// **'Locked'**
  String get areaLocked;

  /// No description provided for @unlockArea.
  ///
  /// In en, this message translates to:
  /// **'Unlock {area}'**
  String unlockArea(String area);

  /// No description provided for @areaLockOff.
  ///
  /// In en, this message translates to:
  /// **'Unlock {area} for good'**
  String areaLockOff(String area);

  /// No description provided for @areaShowFull.
  ///
  /// In en, this message translates to:
  /// **'Show the alarms of {area} in full'**
  String areaShowFull(String area);

  /// No description provided for @areaAlarmsShow.
  ///
  /// In en, this message translates to:
  /// **'Alarms and Agenda show'**
  String get areaAlarmsShow;

  /// No description provided for @areaAlarmsMasked.
  ///
  /// In en, this message translates to:
  /// **'Masked'**
  String get areaAlarmsMasked;

  /// No description provided for @areaAlarmsFull.
  ///
  /// In en, this message translates to:
  /// **'In full'**
  String get areaAlarmsFull;

  /// No description provided for @maskedRoutine.
  ///
  /// In en, this message translates to:
  /// **'Private Routine'**
  String get maskedRoutine;

  /// No description provided for @maskedRoutineAt.
  ///
  /// In en, this message translates to:
  /// **'Private Routine, {time}'**
  String maskedRoutineAt(String time);

  /// No description provided for @maskedReminder.
  ///
  /// In en, this message translates to:
  /// **'Private Reminder'**
  String get maskedReminder;

  /// No description provided for @syncTitle.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get syncTitle;

  /// No description provided for @syncSettingsEntry.
  ///
  /// In en, this message translates to:
  /// **'Sync with another Device'**
  String get syncSettingsEntry;

  /// No description provided for @syncSettingsDetail.
  ///
  /// In en, this message translates to:
  /// **'Pair once by code; both then hold the same Notes, Areas and Routines.'**
  String get syncSettingsDetail;

  /// No description provided for @syncJoinIntro.
  ///
  /// In en, this message translates to:
  /// **'Open Sync on the other Device. Scan the code it shows, or type it in.'**
  String get syncJoinIntro;

  /// No description provided for @syncScan.
  ///
  /// In en, this message translates to:
  /// **'Scan the code'**
  String get syncScan;

  /// No description provided for @syncCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Pair code'**
  String get syncCodeLabel;

  /// No description provided for @syncJoin.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get syncJoin;

  /// No description provided for @syncShowIntro.
  ///
  /// In en, this message translates to:
  /// **'Or show a code here for the other Device to scan.'**
  String get syncShowIntro;

  /// No description provided for @syncShowCode.
  ///
  /// In en, this message translates to:
  /// **'Show this Device\'s code'**
  String get syncShowCode;

  /// No description provided for @shareShowIntro.
  ///
  /// In en, this message translates to:
  /// **'Or show a code here for their Device to scan.'**
  String get shareShowIntro;

  /// No description provided for @hostTitle.
  ///
  /// In en, this message translates to:
  /// **'This Device\'s code'**
  String get hostTitle;

  /// No description provided for @hostIntro.
  ///
  /// In en, this message translates to:
  /// **'On the other Device, open Sync and scan this code, or type in the code under it.'**
  String get hostIntro;

  /// No description provided for @hostInviteIntro.
  ///
  /// In en, this message translates to:
  /// **'On their Device, open Sync and scan this code, or type in the code under it. Their Profile then shows here to confirm.'**
  String get hostInviteIntro;

  /// No description provided for @hostTypedCode.
  ///
  /// In en, this message translates to:
  /// **'Code to type'**
  String get hostTypedCode;

  /// No description provided for @hostStays.
  ///
  /// In en, this message translates to:
  /// **'The code holds while this page is open. Go back once the other Device says it synced.'**
  String get hostStays;

  /// No description provided for @hostNoNetwork.
  ///
  /// In en, this message translates to:
  /// **'This Device is on no Wi-Fi. Connect it to the same Wi-Fi as the other Device, then try again.'**
  String get hostNoNetwork;

  /// No description provided for @hostLocked.
  ///
  /// In en, this message translates to:
  /// **'Too many wrong codes were tried. Make a new code to go on.'**
  String get hostLocked;

  /// No description provided for @hostFailed.
  ///
  /// In en, this message translates to:
  /// **'No code could be made. Try again.'**
  String get hostFailed;

  /// No description provided for @hostTryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get hostTryAgain;

  /// No description provided for @hostNewCode.
  ///
  /// In en, this message translates to:
  /// **'New code'**
  String get hostNewCode;

  /// No description provided for @hostAskTitle.
  ///
  /// In en, this message translates to:
  /// **'Let {name} join?'**
  String hostAskTitle(String name);

  /// No description provided for @hostAskUnnamed.
  ///
  /// In en, this message translates to:
  /// **'Let the other Device join?'**
  String get hostAskUnnamed;

  /// No description provided for @hostAskText.
  ///
  /// In en, this message translates to:
  /// **'It gets everything on this Device and syncs with it from then on. Say yes only to a Device of your own.'**
  String get hostAskText;

  /// No description provided for @hostAllow.
  ///
  /// In en, this message translates to:
  /// **'Let it join'**
  String get hostAllow;

  /// No description provided for @syncSyncing.
  ///
  /// In en, this message translates to:
  /// **'Syncing…'**
  String get syncSyncing;

  /// While this Device joins another by its code and waits for that Device's user to let it in (obf-1171).
  ///
  /// In en, this message translates to:
  /// **'Confirm on {name}…'**
  String syncConfirmOn(String name);

  /// syncConfirmOn when this Device does not know the other one's name.
  ///
  /// In en, this message translates to:
  /// **'Confirm on the other Device…'**
  String get syncConfirmOnOther;

  /// No description provided for @syncInvalidCode.
  ///
  /// In en, this message translates to:
  /// **'That is not a pair code. Check it against the other Device\'s screen.'**
  String get syncInvalidCode;

  /// No description provided for @syncNoCode.
  ///
  /// In en, this message translates to:
  /// **'No pair code was found in the photo.'**
  String get syncNoCode;

  /// No description provided for @syncCameIn.
  ///
  /// In en, this message translates to:
  /// **'Synced with {name}: {count, plural, =0{nothing new came in} =1{1 change came in} other{{count} changes came in}}.'**
  String syncCameIn(String name, int count);

  /// No description provided for @syncRefused.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 change was refused: its signature did not match.} other{{count} changes were refused: their signatures did not match.}}'**
  String syncRefused(int count);

  /// No description provided for @syncFailNotPrivate.
  ///
  /// In en, this message translates to:
  /// **'This code points outside your home network. Only Devices on the same network can sync.'**
  String get syncFailNotPrivate;

  /// No description provided for @syncFailUnreachable.
  ///
  /// In en, this message translates to:
  /// **'The other Device did not answer. Does it still show the code, and are both on the same Wi-Fi?'**
  String get syncFailUnreachable;

  /// No description provided for @syncFailWrongHost.
  ///
  /// In en, this message translates to:
  /// **'This is not the Device the code belongs to.'**
  String get syncFailWrongHost;

  /// No description provided for @syncFailWrongPin.
  ///
  /// In en, this message translates to:
  /// **'The PIN does not match. Type the code again.'**
  String get syncFailWrongPin;

  /// No description provided for @syncFailLocked.
  ///
  /// In en, this message translates to:
  /// **'Too many wrong tries. Show a new code on the other Device.'**
  String get syncFailLocked;

  /// No description provided for @syncFailDeclined.
  ///
  /// In en, this message translates to:
  /// **'The other Device said no to this one.'**
  String get syncFailDeclined;

  /// No description provided for @syncFailUpdateHere.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix on this Device needs an update to sync with the other Device.'**
  String get syncFailUpdateHere;

  /// No description provided for @syncFailUpdateThere.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix on the other Device needs an update to sync with this one.'**
  String get syncFailUpdateThere;

  /// No description provided for @syncUpdateHereWith.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix on this Device needs an update to sync with {name}.'**
  String syncUpdateHereWith(String name);

  /// No description provided for @syncUpdateThereWith.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix on {name} needs an update to sync with this Device.'**
  String syncUpdateThereWith(String name);

  /// No description provided for @folderNeedsUpdate.
  ///
  /// In en, this message translates to:
  /// **'Another Device writes a newer format into the shared folder. Old Brain Fix on this Device needs an update to read it.'**
  String get folderNeedsUpdate;

  /// No description provided for @syncFailFailed.
  ///
  /// In en, this message translates to:
  /// **'Sync broke off. Nothing was lost; try again.'**
  String get syncFailFailed;

  /// No description provided for @pairedDevicesTitle.
  ///
  /// In en, this message translates to:
  /// **'Paired Devices'**
  String get pairedDevicesTitle;

  /// No description provided for @pairedNone.
  ///
  /// In en, this message translates to:
  /// **'No paired Devices yet.'**
  String get pairedNone;

  /// A paired Device's row in the paired Devices (obf-1298): it is on the network now, before when it last synced, such as 'Reachable · synced 5 min ago'.
  ///
  /// In en, this message translates to:
  /// **'Reachable'**
  String get pairedReachable;

  /// A paired Device's row in the paired Devices (obf-1298): it is not on the network now, before when it last synced, such as 'Not found · synced yesterday'.
  ///
  /// In en, this message translates to:
  /// **'Not found'**
  String get pairedNotFound;

  /// When a paired Device last synced with this one, less than an hour ago (obf-1298), after 'Reachable · ' or 'Not found · '.
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, =0{synced just now} =1{synced 1 min ago} other{synced {minutes} min ago}}'**
  String pairedSyncedMinutes(int minutes);

  /// When a paired Device last synced with this one, earlier today (obf-1298), after 'Reachable · ' or 'Not found · '.
  ///
  /// In en, this message translates to:
  /// **'{hours, plural, =1{synced 1 hour ago} other{synced {hours} hours ago}}'**
  String pairedSyncedHours(int hours);

  /// When a paired Device last synced with this one, as how many days before today (obf-1298), after 'Reachable · ' or 'Not found · '.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{synced yesterday} other{synced {days} days ago}}'**
  String pairedSyncedDays(int days);

  /// The button on each paired Device's row (obf-1298): syncs with that Device at once; greyed while it is not found.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get pairedSyncNow;

  /// No description provided for @forgetDevice.
  ///
  /// In en, this message translates to:
  /// **'Forget'**
  String get forgetDevice;

  /// No description provided for @syncSettingsStay.
  ///
  /// In en, this message translates to:
  /// **'Simple or Advanced and the Trash setting sync to your own Devices; other settings stay on each Device.'**
  String get syncSettingsStay;

  /// The switch per paired Device: it syncs on its own on the same network.
  ///
  /// In en, this message translates to:
  /// **'Sync automatically'**
  String get syncAutomatically;

  /// No description provided for @syncAutoIntro.
  ///
  /// In en, this message translates to:
  /// **'Paired Devices on the same Wi-Fi sync on their own about once a minute while the app is open, and every quarter of an hour in the background. On mobile data only the shared folder syncs.'**
  String get syncAutoIntro;

  /// No description provided for @conflictsTitle.
  ///
  /// In en, this message translates to:
  /// **'Conflicts'**
  String get conflictsTitle;

  /// No description provided for @conflictsEntry.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No conflicts} =1{1 conflict to settle} other{{count} conflicts to settle}}'**
  String conflictsEntry(int count);

  /// No description provided for @conflictsIntro.
  ///
  /// In en, this message translates to:
  /// **'Two Devices changed the same thing before they synced. Tap the version that stays; until then the newer one shows.'**
  String get conflictsIntro;

  /// No description provided for @conflictsNone.
  ///
  /// In en, this message translates to:
  /// **'No conflicts. Every Device agrees.'**
  String get conflictsNone;

  /// No description provided for @conflictNoteText.
  ///
  /// In en, this message translates to:
  /// **'Note text'**
  String get conflictNoteText;

  /// No description provided for @conflictSectionText.
  ///
  /// In en, this message translates to:
  /// **'Text added to a Note'**
  String get conflictSectionText;

  /// No description provided for @conflictLineText.
  ///
  /// In en, this message translates to:
  /// **'Line of a Checklist'**
  String get conflictLineText;

  /// No description provided for @conflictShoppingLineText.
  ///
  /// In en, this message translates to:
  /// **'Line of a Shopping List'**
  String get conflictShoppingLineText;

  /// No description provided for @conflictAreaName.
  ///
  /// In en, this message translates to:
  /// **'Area name'**
  String get conflictAreaName;

  /// No description provided for @conflictTopicName.
  ///
  /// In en, this message translates to:
  /// **'Topic name'**
  String get conflictTopicName;

  /// No description provided for @conflictPlaceName.
  ///
  /// In en, this message translates to:
  /// **'Named Place name'**
  String get conflictPlaceName;

  /// No description provided for @conflictPlaceRadius.
  ///
  /// In en, this message translates to:
  /// **'Named Place radius'**
  String get conflictPlaceRadius;

  /// No description provided for @conflictSchedule.
  ///
  /// In en, this message translates to:
  /// **'Routine schedule'**
  String get conflictSchedule;

  /// No description provided for @conflictOther.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get conflictOther;

  /// No description provided for @conflictEmpty.
  ///
  /// In en, this message translates to:
  /// **'(empty)'**
  String get conflictEmpty;

  /// On a Conflict about a text when one of its versions is in a text format this version of the app does not know.
  ///
  /// In en, this message translates to:
  /// **'A version was written with a newer version of Old Brain Fix. Update the app to pick one.'**
  String get conflictNewerFormat;

  /// Above a Note's or Section's text in the editor when the text is in a format this version of the app does not know; the text then shows as it is stored and cannot be changed.
  ///
  /// In en, this message translates to:
  /// **'This text was written with a newer version of Old Brain Fix. Update the app to change it.'**
  String get textNewerFormat;

  /// In place of a value a newer version of the app saved in a form this version does not know (ADR 0034): a Routine's schedule in the list of all Routines and Reminders and under its Note, a person's role in a Shared Area, a Profile or the name and picture given to a person; the value is kept as it is and cannot be changed here.
  ///
  /// In en, this message translates to:
  /// **'Saved by a newer version of Old Brain Fix. Update the app to change it.'**
  String get newerVersionNeeded;

  /// The only screen shown, on the phone and the desktop, when this Device's database was saved by a newer version of the app (ADR 0034): the app does not open it, offers no Capture and changes nothing; the desktop's command line prints it too.
  ///
  /// In en, this message translates to:
  /// **'This Device\'s data was saved by a newer Old Brain Fix; install that version again.'**
  String get storeNeedsUpdate;

  /// Under storeNeedsUpdate on the screen shown in place of the app.
  ///
  /// In en, this message translates to:
  /// **'Nothing on this Device was changed.'**
  String get storeNeedsUpdateUnchanged;

  /// No description provided for @conflictOnThisDevice.
  ///
  /// In en, this message translates to:
  /// **'On this Device, {when}'**
  String conflictOnThisDevice(String when);

  /// No description provided for @conflictOnDevice.
  ///
  /// In en, this message translates to:
  /// **'On {device}, {when}'**
  String conflictOnDevice(String device, String when);

  /// No description provided for @conflictOnUnnamed.
  ///
  /// In en, this message translates to:
  /// **'On a Device without a name, {when}'**
  String conflictOnUnnamed(String when);

  /// No description provided for @conflictKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep this version'**
  String get conflictKeep;

  /// No description provided for @folderTitle.
  ///
  /// In en, this message translates to:
  /// **'Shared folder'**
  String get folderTitle;

  /// No description provided for @folderIntro.
  ///
  /// In en, this message translates to:
  /// **'Syncs through a folder that Syncthing, Nextcloud or a USB stick carries between your Devices, wherever they are. Everything in it is encrypted: only Devices paired with this one can read it.'**
  String get folderIntro;

  /// No description provided for @folderPick.
  ///
  /// In en, this message translates to:
  /// **'Choose folder'**
  String get folderPick;

  /// Stops syncing through the shared folder; the folder itself stays as it is.
  ///
  /// In en, this message translates to:
  /// **'Forget'**
  String get folderForget;

  /// No description provided for @folderNotYet.
  ///
  /// In en, this message translates to:
  /// **'Not synced yet'**
  String get folderNotYet;

  /// No description provided for @folderSynced.
  ///
  /// In en, this message translates to:
  /// **'Last synced {when}: {count, plural, =0{nothing new} =1{1 change came in} other{{count} changes came in}}'**
  String folderSynced(String when, int count);

  /// No description provided for @folderUnreachable.
  ///
  /// In en, this message translates to:
  /// **'The folder could not be reached at {when}. It is tried again later.'**
  String folderUnreachable(String when);

  /// No description provided for @folderUnreadable.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file is from a Device this one is not paired with. Pair them first.} other{{count} files are from Devices this one is not paired with. Pair them first.}}'**
  String folderUnreadable(int count);

  /// No description provided for @bundleTitle.
  ///
  /// In en, this message translates to:
  /// **'Sync bundle'**
  String get bundleTitle;

  /// No description provided for @bundleIntro.
  ///
  /// In en, this message translates to:
  /// **'Sends what is new as one file through any messenger or mail, and the other Device imports it. Everything in it is encrypted: only Devices paired with this one can read it.'**
  String get bundleIntro;

  /// Label of the choice which paired Device a bundle is written for.
  ///
  /// In en, this message translates to:
  /// **'For'**
  String get bundleFor;

  /// The bundle carries the whole log, for a Device that holds nothing yet.
  ///
  /// In en, this message translates to:
  /// **'Everything'**
  String get bundleEverything;

  /// No description provided for @bundleSend.
  ///
  /// In en, this message translates to:
  /// **'Send bundle'**
  String get bundleSend;

  /// No description provided for @bundleImport.
  ///
  /// In en, this message translates to:
  /// **'Import bundle'**
  String get bundleImport;

  /// No description provided for @bundleNothingNew.
  ///
  /// In en, this message translates to:
  /// **'Nothing new to send to {name}.'**
  String bundleNothingNew(String name);

  /// No description provided for @bundleCameIn.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Nothing new came in with the bundle.} =1{1 change came in with the bundle.} other{{count} changes came in with the bundle.}}'**
  String bundleCameIn(int count);

  /// No description provided for @bundlePairFirst.
  ///
  /// In en, this message translates to:
  /// **'This bundle is from a Device this one is not paired with, so nothing in it can be read. Pair them first, then import it again.'**
  String get bundlePairFirst;

  /// No description provided for @bundleNotABundle.
  ///
  /// In en, this message translates to:
  /// **'This file is no sync bundle this app can read.'**
  String get bundleNotABundle;

  /// No description provided for @bundleNeedsUpdate.
  ///
  /// In en, this message translates to:
  /// **'This bundle comes from a newer Old Brain Fix. Old Brain Fix on this Device needs an update to read it.'**
  String get bundleNeedsUpdate;

  /// No description provided for @bundleFailed.
  ///
  /// In en, this message translates to:
  /// **'The bundle did not work out. Nothing was lost; try again.'**
  String get bundleFailed;

  /// No description provided for @bundleNoApp.
  ///
  /// In en, this message translates to:
  /// **'No app here can take the bundle.'**
  String get bundleNoApp;

  /// No description provided for @shareArea.
  ///
  /// In en, this message translates to:
  /// **'Share with people…'**
  String get shareArea;

  /// No description provided for @areaShared.
  ///
  /// In en, this message translates to:
  /// **'Shared'**
  String get areaShared;

  /// No description provided for @peopleTitle.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get peopleTitle;

  /// No description provided for @shareTitle.
  ///
  /// In en, this message translates to:
  /// **'Share {area}'**
  String shareTitle(String area);

  /// No description provided for @shareIntro.
  ///
  /// In en, this message translates to:
  /// **'Meet the other person. On their Device, open Sync and show the code; scan it or type it here. Their Profile shows to confirm; then they get this Area and nothing else.'**
  String get shareIntro;

  /// No description provided for @roleHeading.
  ///
  /// In en, this message translates to:
  /// **'They may'**
  String get roleHeading;

  /// No description provided for @roleManager.
  ///
  /// In en, this message translates to:
  /// **'Manager'**
  String get roleManager;

  /// No description provided for @roleMember.
  ///
  /// In en, this message translates to:
  /// **'Member'**
  String get roleMember;

  /// No description provided for @roleManagerDetail.
  ///
  /// In en, this message translates to:
  /// **'Everything in this Area.'**
  String get roleManagerDetail;

  /// No description provided for @roleMemberDetail.
  ///
  /// In en, this message translates to:
  /// **'Add Notes and change their own, add to any Note, check off Routines, Reminders and Frogs, and add and check Lines of Checklists and Shopping Lists.'**
  String get roleMemberDetail;

  /// No description provided for @shareInvite.
  ///
  /// In en, this message translates to:
  /// **'Invite'**
  String get shareInvite;

  /// No description provided for @shareDone.
  ///
  /// In en, this message translates to:
  /// **'{area} is now shared with {name}.'**
  String shareDone(String area, String name);

  /// No description provided for @sharedWithYou.
  ///
  /// In en, this message translates to:
  /// **'{name} shared {area} with you.'**
  String sharedWithYou(String name, String area);

  /// No description provided for @peopleYou.
  ///
  /// In en, this message translates to:
  /// **'{name} (you)'**
  String peopleYou(String name);

  /// No description provided for @makeManager.
  ///
  /// In en, this message translates to:
  /// **'Make Manager'**
  String get makeManager;

  /// No description provided for @makeMember.
  ///
  /// In en, this message translates to:
  /// **'Make Member'**
  String get makeMember;

  /// No description provided for @removePerson.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get removePerson;

  /// No description provided for @removePersonQuestion.
  ///
  /// In en, this message translates to:
  /// **'Remove {name} from {area}?'**
  String removePersonQuestion(String name, String area);

  /// No description provided for @removePersonDetail.
  ///
  /// In en, this message translates to:
  /// **'Nothing more of this Area goes to them. What they already have stays with them.'**
  String get removePersonDetail;

  /// No description provided for @peopleIntro.
  ///
  /// In en, this message translates to:
  /// **'A Manager may do everything here. A Member may add Notes and change their own, add to any Note, check off Routines, Reminders and Frogs, and add and check Lines of Checklists and Shopping Lists.'**
  String get peopleIntro;

  /// No description provided for @onlyManagers.
  ///
  /// In en, this message translates to:
  /// **'Only a Manager of this Area can change this.'**
  String get onlyManagers;

  /// No description provided for @pairedPerson.
  ///
  /// In en, this message translates to:
  /// **'Another person\'s Device'**
  String get pairedPerson;

  /// No description provided for @sendTitle.
  ///
  /// In en, this message translates to:
  /// **'Send this Note'**
  String get sendTitle;

  /// No description provided for @sendWho.
  ///
  /// In en, this message translates to:
  /// **'Who gets it?'**
  String get sendWho;

  /// No description provided for @sendAnyone.
  ///
  /// In en, this message translates to:
  /// **'Anyone, not encrypted'**
  String get sendAnyone;

  /// No description provided for @sendEncrypted.
  ///
  /// In en, this message translates to:
  /// **'{name}, encrypted'**
  String sendEncrypted(String name);

  /// No description provided for @sendPlainHint.
  ///
  /// In en, this message translates to:
  /// **'Not encrypted: whoever gets the file can read it. To encrypt it, share an Area with the person or pair with their Device first.'**
  String get sendPlainHint;

  /// No description provided for @sendWhat.
  ///
  /// In en, this message translates to:
  /// **'It carries the text, the Sections and the Routines and Reminders; no photos, recordings or where it was captured. Sending it again later sends it as an update.'**
  String get sendWhat;

  /// No description provided for @sendAction.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get sendAction;

  /// No description provided for @sendNoApp.
  ///
  /// In en, this message translates to:
  /// **'No app here can take the file.'**
  String get sendNoApp;

  /// No description provided for @sentItemTitle.
  ///
  /// In en, this message translates to:
  /// **'Sent to you'**
  String get sentItemTitle;

  /// No description provided for @sentItemFrom.
  ///
  /// In en, this message translates to:
  /// **'From {name}'**
  String sentItemFrom(String name);

  /// No description provided for @sentItemVerified.
  ///
  /// In en, this message translates to:
  /// **'Verified: code compared in person. Code {code}'**
  String sentItemVerified(String code);

  /// No description provided for @sentItemKnown.
  ///
  /// In en, this message translates to:
  /// **'Not verified: known here, code not compared yet. Code {code}'**
  String sentItemKnown(String code);

  /// No description provided for @sentItemUnknown.
  ///
  /// In en, this message translates to:
  /// **'Not verified: this Profile is new here. Code {code}'**
  String sentItemUnknown(String code);

  /// No description provided for @sentItemCompare.
  ///
  /// In en, this message translates to:
  /// **'Compare codes'**
  String get sentItemCompare;

  /// No description provided for @sentItemCompareHint.
  ///
  /// In en, this message translates to:
  /// **'Ask {name}, in person, to read out the code on their Profile page. It must be {code}.'**
  String sentItemCompareHint(String name, String code);

  /// No description provided for @sentItemCodesMatch.
  ///
  /// In en, this message translates to:
  /// **'Codes match'**
  String get sentItemCodesMatch;

  /// No description provided for @sentItemCodesDiffer.
  ///
  /// In en, this message translates to:
  /// **'Codes differ'**
  String get sentItemCodesDiffer;

  /// No description provided for @sentItemVerifiedOnAccept.
  ///
  /// In en, this message translates to:
  /// **'Marked as verified when you accept.'**
  String get sentItemVerifiedOnAccept;

  /// No description provided for @sentItemCodesDiffered.
  ///
  /// In en, this message translates to:
  /// **'The codes differ: this file may not come from the person it names.'**
  String get sentItemCodesDiffered;

  /// No description provided for @sentItemEncrypted.
  ///
  /// In en, this message translates to:
  /// **'It came encrypted to this Device.'**
  String get sentItemEncrypted;

  /// No description provided for @sentItemPlain.
  ///
  /// In en, this message translates to:
  /// **'It came unencrypted: others may have read it on the way.'**
  String get sentItemPlain;

  /// No description provided for @sentItemAccept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get sentItemAccept;

  /// No description provided for @sentItemDecline.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get sentItemDecline;

  /// No description provided for @sentItemAccepted.
  ///
  /// In en, this message translates to:
  /// **'Added to Unsorted, with its alarms on.'**
  String get sentItemAccepted;

  /// No description provided for @sentItemDeclined.
  ///
  /// In en, this message translates to:
  /// **'Declined: nothing was kept.'**
  String get sentItemDeclined;

  /// No description provided for @sentItemAlready.
  ///
  /// In en, this message translates to:
  /// **'Already up to date: you accepted this version or a newer one before.'**
  String get sentItemAlready;

  /// No description provided for @sentItemUnreadable.
  ///
  /// In en, this message translates to:
  /// **'This file cannot be read: it is damaged, or not signed by the key it names.'**
  String get sentItemUnreadable;

  /// No description provided for @sentItemNotForUs.
  ///
  /// In en, this message translates to:
  /// **'This file is encrypted for someone else.'**
  String get sentItemNotForUs;

  /// No description provided for @sendUpdate.
  ///
  /// In en, this message translates to:
  /// **'Send an update'**
  String get sendUpdate;

  /// No description provided for @sendCancel.
  ///
  /// In en, this message translates to:
  /// **'Send a cancellation instead'**
  String get sendCancel;

  /// No description provided for @sendCancelHint.
  ///
  /// In en, this message translates to:
  /// **'They can then move it to their trash, with its alarms off.'**
  String get sendCancelHint;

  /// No description provided for @sentItemUpdate.
  ///
  /// In en, this message translates to:
  /// **'An update to a Note you accepted before.'**
  String get sentItemUpdate;

  /// No description provided for @sentItemChanges.
  ///
  /// In en, this message translates to:
  /// **'What changes'**
  String get sentItemChanges;

  /// No description provided for @sentItemTextWas.
  ///
  /// In en, this message translates to:
  /// **'Text so far: {text}'**
  String sentItemTextWas(String text);

  /// No description provided for @sentItemTextNow.
  ///
  /// In en, this message translates to:
  /// **'New text: {text}'**
  String sentItemTextNow(String text);

  /// No description provided for @sentItemTextYours.
  ///
  /// In en, this message translates to:
  /// **'You changed this text yourself; the update replaces your version.'**
  String get sentItemTextYours;

  /// No description provided for @sentItemSectionAdded.
  ///
  /// In en, this message translates to:
  /// **'Added: {text}'**
  String sentItemSectionAdded(String text);

  /// No description provided for @sentItemRescheduled.
  ///
  /// In en, this message translates to:
  /// **'{before} → {after}'**
  String sentItemRescheduled(String before, String after);

  /// An update gives a Routine another Ring (obf-1259): its sound, Re-nag or Escalation; only the parts the receiver did not change.
  ///
  /// In en, this message translates to:
  /// **'New Ring: {schedule}'**
  String sentItemRerung(String schedule);

  /// No description provided for @sentItemRoutineAdded.
  ///
  /// In en, this message translates to:
  /// **'New: {schedule}'**
  String sentItemRoutineAdded(String schedule);

  /// No description provided for @sentItemRoutineRemoved.
  ///
  /// In en, this message translates to:
  /// **'Removed: {schedule}'**
  String sentItemRoutineRemoved(String schedule);

  /// No description provided for @sentItemMakesChecklist.
  ///
  /// In en, this message translates to:
  /// **'It becomes a Checklist.'**
  String get sentItemMakesChecklist;

  /// No description provided for @sentItemMakesShoppingList.
  ///
  /// In en, this message translates to:
  /// **'It becomes a Shopping List.'**
  String get sentItemMakesShoppingList;

  /// Under a Line of a Shopping List in a Sent Item's preview; time is shoppingReappearManual, shoppingOnce, shoppingDays, shoppingWeeks, shoppingMonths or shoppingYears.
  ///
  /// In en, this message translates to:
  /// **'Reappear time: {time}'**
  String sentItemLineReappear(String time);

  /// No description provided for @sentItemMakesPlain.
  ///
  /// In en, this message translates to:
  /// **'It becomes a plain Note again.'**
  String get sentItemMakesPlain;

  /// No description provided for @sentItemLineAdded.
  ///
  /// In en, this message translates to:
  /// **'New Line: {text}'**
  String sentItemLineAdded(String text);

  /// No description provided for @sentItemLineRenamed.
  ///
  /// In en, this message translates to:
  /// **'Line: {before} → {after}'**
  String sentItemLineRenamed(String before, String after);

  /// No description provided for @sentItemLineRemoved.
  ///
  /// In en, this message translates to:
  /// **'Line removed: {text}'**
  String sentItemLineRemoved(String text);

  /// No description provided for @sentItemNoChanges.
  ///
  /// In en, this message translates to:
  /// **'Nothing changed.'**
  String get sentItemNoChanges;

  /// No description provided for @sentItemRestores.
  ///
  /// In en, this message translates to:
  /// **'It is in your trash; the update brings it back.'**
  String get sentItemRestores;

  /// No description provided for @sentItemKeeps.
  ///
  /// In en, this message translates to:
  /// **'Your own Sections, Routines and Reminders, Done marks, Importance and where you filed it stay as they are.'**
  String get sentItemKeeps;

  /// No description provided for @sentItemApply.
  ///
  /// In en, this message translates to:
  /// **'Apply update'**
  String get sentItemApply;

  /// No description provided for @sentItemApplied.
  ///
  /// In en, this message translates to:
  /// **'Updated. Your own additions stayed.'**
  String get sentItemApplied;

  /// No description provided for @sentItemCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled: {text}'**
  String sentItemCancelled(String text);

  /// No description provided for @sentItemCancelDetail.
  ///
  /// In en, this message translates to:
  /// **'Accepting moves it and its Routines and Reminders to the trash, alarms off. You can restore it from there.'**
  String get sentItemCancelDetail;

  /// No description provided for @sentItemAcceptCancel.
  ///
  /// In en, this message translates to:
  /// **'Move to trash'**
  String get sentItemAcceptCancel;

  /// No description provided for @sentItemTrashed.
  ///
  /// In en, this message translates to:
  /// **'Moved to the trash with its alarms off. You can restore it from there.'**
  String get sentItemTrashed;

  /// No description provided for @sentItemNothingToCancel.
  ///
  /// In en, this message translates to:
  /// **'Nothing to cancel: this Note is not among yours, or is in the trash already.'**
  String get sentItemNothingToCancel;

  /// No description provided for @sentItemNotFromSender.
  ///
  /// In en, this message translates to:
  /// **'Refused: this file would change a Note someone sent you, but it is not signed by them.'**
  String get sentItemNotFromSender;

  /// No description provided for @sentItemClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get sentItemClose;

  /// No description provided for @backupsTitle.
  ///
  /// In en, this message translates to:
  /// **'Backups'**
  String get backupsTitle;

  /// No description provided for @backupsSettingsEntry.
  ///
  /// In en, this message translates to:
  /// **'Back up this Device'**
  String get backupsSettingsEntry;

  /// No description provided for @backupsSettingsDetail.
  ///
  /// In en, this message translates to:
  /// **'Encrypted files of everything on this Device, in a folder you choose.'**
  String get backupsSettingsDetail;

  /// No description provided for @backupsIntro.
  ///
  /// In en, this message translates to:
  /// **'A Backup is an encrypted file of all your Areas, Notes, photos, voice recordings, Routines and their history. Only your passphrase, or the recovery key on the Recovery Sheet, opens it. It also holds this Device\'s settings, the App Lock, the Area Locks, the paired Devices, the shared folder, the Backup folder and which speech model it uses, not the model itself. The alarm sound is not in it: set it again after a restore. All your Devices share one passphrase and one recovery key, and each writes Backups of its own.'**
  String get backupsIntro;

  /// No description provided for @backupPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Passphrase'**
  String get backupPassphrase;

  /// No description provided for @backupPassphraseAgain.
  ///
  /// In en, this message translates to:
  /// **'Passphrase again'**
  String get backupPassphraseAgain;

  /// No description provided for @backupPassphraseHint.
  ///
  /// In en, this message translates to:
  /// **'At least 8 characters. A short sentence is easy to remember.'**
  String get backupPassphraseHint;

  /// No description provided for @backupPassphraseShort.
  ///
  /// In en, this message translates to:
  /// **'At least 8 characters, please.'**
  String get backupPassphraseShort;

  /// No description provided for @backupPassphraseMismatch.
  ///
  /// In en, this message translates to:
  /// **'The two do not match.'**
  String get backupPassphraseMismatch;

  /// No description provided for @backupSetUp.
  ///
  /// In en, this message translates to:
  /// **'Set up Backups'**
  String get backupSetUp;

  /// No description provided for @backupSettingUp.
  ///
  /// In en, this message translates to:
  /// **'Setting up… this takes a few seconds.'**
  String get backupSettingUp;

  /// No description provided for @backupSetUpElsewhere.
  ///
  /// In en, this message translates to:
  /// **'Set up already on another of your Devices? Sync with it, and this Device takes the same passphrase and recovery key.'**
  String get backupSetUpElsewhere;

  /// No description provided for @backupSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Recovery Sheet'**
  String get backupSheetTitle;

  /// No description provided for @backupSheetIntro.
  ///
  /// In en, this message translates to:
  /// **'Print the Recovery Sheet or save it somewhere safe. Its recovery key opens the Backups of all your Devices when the passphrase is forgotten.'**
  String get backupSheetIntro;

  /// No description provided for @backupSheetPrint.
  ///
  /// In en, this message translates to:
  /// **'Print or save'**
  String get backupSheetPrint;

  /// No description provided for @backupSheetShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get backupSheetShare;

  /// No description provided for @backupSheetFailed.
  ///
  /// In en, this message translates to:
  /// **'The Recovery Sheet could not be made. Try again.'**
  String get backupSheetFailed;

  /// No description provided for @backupSheetNoApp.
  ///
  /// In en, this message translates to:
  /// **'No app here can take the Recovery Sheet.'**
  String get backupSheetNoApp;

  /// No description provided for @backupFolderTitle.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get backupFolderTitle;

  /// No description provided for @backupFolderNone.
  ///
  /// In en, this message translates to:
  /// **'No folder chosen yet. Backups go into a folder you choose: on this Device, on a USB stick or in a cloud app.'**
  String get backupFolderNone;

  /// No description provided for @backupFolderChosen.
  ///
  /// In en, this message translates to:
  /// **'Backups go into {name}.'**
  String backupFolderChosen(String name);

  /// No description provided for @backupChooseFolder.
  ///
  /// In en, this message translates to:
  /// **'Choose folder'**
  String get backupChooseFolder;

  /// No description provided for @backupWeekly.
  ///
  /// In en, this message translates to:
  /// **'Back up every week'**
  String get backupWeekly;

  /// No description provided for @backupWeeklyDetail.
  ///
  /// In en, this message translates to:
  /// **'The last 4 Backups of this Device are kept; older ones go.'**
  String get backupWeeklyDetail;

  /// No description provided for @backupNow.
  ///
  /// In en, this message translates to:
  /// **'Back up now'**
  String get backupNow;

  /// No description provided for @backupWorking.
  ///
  /// In en, this message translates to:
  /// **'Backing up…'**
  String get backupWorking;

  /// No description provided for @backupLast.
  ///
  /// In en, this message translates to:
  /// **'Last Backup: {when}'**
  String backupLast(String when);

  /// No description provided for @backupNotYet.
  ///
  /// In en, this message translates to:
  /// **'No Backup yet.'**
  String get backupNotYet;

  /// No description provided for @backupFailedAt.
  ///
  /// In en, this message translates to:
  /// **'The Backup of {when} could not be written. Is the folder still there?'**
  String backupFailedAt(String when);

  /// No description provided for @backupDone.
  ///
  /// In en, this message translates to:
  /// **'Backup written.'**
  String get backupDone;

  /// No description provided for @backupFailed.
  ///
  /// In en, this message translates to:
  /// **'The Backup could not be written. Is the folder still there?'**
  String get backupFailed;

  /// No description provided for @restoreOffer.
  ///
  /// In en, this message translates to:
  /// **'Restore from a Backup'**
  String get restoreOffer;

  /// No description provided for @restoreOfferDetail.
  ///
  /// In en, this message translates to:
  /// **'Coming from another Device? Bring everything back from a Backup file.'**
  String get restoreOfferDetail;

  /// No description provided for @restoreIntro.
  ///
  /// In en, this message translates to:
  /// **'Choose the Backup file, then open it with your passphrase or with the recovery key from the Recovery Sheet. The settings, the locks, the folders and the paired Devices come back with it.'**
  String get restoreIntro;

  /// No description provided for @restorePick.
  ///
  /// In en, this message translates to:
  /// **'Choose the Backup file'**
  String get restorePick;

  /// No description provided for @restoreNotABackup.
  ///
  /// In en, this message translates to:
  /// **'This file is not a Backup of Old Brain Fix.'**
  String get restoreNotABackup;

  /// No description provided for @restoreFile.
  ///
  /// In en, this message translates to:
  /// **'Backup of {when}'**
  String restoreFile(String when);

  /// No description provided for @restoreOr.
  ///
  /// In en, this message translates to:
  /// **'or'**
  String get restoreOr;

  /// No description provided for @restoreCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Recovery key'**
  String get restoreCodeLabel;

  /// No description provided for @restoreScan.
  ///
  /// In en, this message translates to:
  /// **'Scan the Recovery Sheet'**
  String get restoreScan;

  /// No description provided for @restoreNoCode.
  ///
  /// In en, this message translates to:
  /// **'No recovery key was found in the photo.'**
  String get restoreNoCode;

  /// No description provided for @restoreInvalidCode.
  ///
  /// In en, this message translates to:
  /// **'That is not a recovery key. Check it against the Recovery Sheet.'**
  String get restoreInvalidCode;

  /// No description provided for @restoreStart.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restoreStart;

  /// No description provided for @restoreWorking.
  ///
  /// In en, this message translates to:
  /// **'Restoring… this takes a moment.'**
  String get restoreWorking;

  /// No description provided for @restoreWrong.
  ///
  /// In en, this message translates to:
  /// **'This passphrase or recovery key does not open the Backup.'**
  String get restoreWrong;

  /// No description provided for @restoreDamaged.
  ///
  /// In en, this message translates to:
  /// **'The Backup is damaged or incomplete. Nothing was restored; try an older one.'**
  String get restoreDamaged;

  /// No description provided for @restoreNotEmpty.
  ///
  /// In en, this message translates to:
  /// **'This Device holds Notes already, so nothing was restored.'**
  String get restoreNotEmpty;

  /// No description provided for @restoreFailed.
  ///
  /// In en, this message translates to:
  /// **'The Backup could not be restored. Nothing was changed.'**
  String get restoreFailed;

  /// Behind the tap on Backup restored, after Google's copy or a Backup made before obf-1169, which carry no locks, folders or pairings.
  ///
  /// In en, this message translates to:
  /// **'Restored: {count, plural, =1{1 change} other{{count} changes}}. Set the App Lock, the Area Locks and the alarm sound again, choose the Backup folder again, and pair your other Devices again.'**
  String restoreDone(int count);

  /// Behind the tap on Backup restored, after a Backup file that restored the Device completely (obf-1169).
  ///
  /// In en, this message translates to:
  /// **'Restored: {count, plural, =1{1 change} other{{count} changes}}, with the settings. Set the alarm sound again.'**
  String restoreDoneComplete(int count);

  /// Behind the tap on Backup restored, when the locks came back (obf-1169).
  ///
  /// In en, this message translates to:
  /// **'The App Lock and the Area Locks came back with their PIN.'**
  String get restoreDoneLocks;

  /// Behind the tap on Backup restored, when a folder came back and was chosen again (obf-1169).
  ///
  /// In en, this message translates to:
  /// **'The folders came back.'**
  String get restoreDoneFolders;

  /// Behind the tap on Backup restored, when paired Devices came back (obf-1169).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 paired Device came back} other{{count} paired Devices came back}}: your other Devices take this one in the old one\'s place at their next sync.'**
  String restoreDonePaired(int count);

  /// Title of the step after a restore that brought the shared folder or the Backup folder back (obf-1169).
  ///
  /// In en, this message translates to:
  /// **'Choose the folders again'**
  String get restoreFoldersTitle;

  /// Why the folders are chosen again after a restore: the system does not bring the app's access back (obf-1169).
  ///
  /// In en, this message translates to:
  /// **'The phone lets the app into the shared folder and the Backup folder only once you chose them here. The picker opens at each one; choose it there. A folder you back out of is forgotten and can be chosen later on its page.'**
  String get restoreFoldersText;

  /// Opens the system's folder picker at each folder that came back with the Backup (obf-1169).
  ///
  /// In en, this message translates to:
  /// **'Choose the folders'**
  String get restoreFoldersChoose;

  /// Leaves the folders that came back with the Backup for later: they are forgotten and chosen anew on their pages (obf-1169).
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get restoreFoldersLater;

  /// No description provided for @recoverySheetPdfTitle.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix: Recovery Sheet'**
  String get recoverySheetPdfTitle;

  /// No description provided for @recoverySheetMade.
  ///
  /// In en, this message translates to:
  /// **'Made on {date}'**
  String recoverySheetMade(String date);

  /// No description provided for @recoverySheetProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile: {name}'**
  String recoverySheetProfile(String name);

  /// No description provided for @recoverySheetPdfIntro.
  ///
  /// In en, this message translates to:
  /// **'This recovery key opens the Backups of all your Devices, even when the passphrase is forgotten. Whoever holds it can read them: keep this sheet somewhere safe, in a drawer or a password manager, never next to the Backups.'**
  String get recoverySheetPdfIntro;

  /// No description provided for @recoverySheetKey.
  ///
  /// In en, this message translates to:
  /// **'Recovery key'**
  String get recoverySheetKey;

  /// No description provided for @recoverySheetStepRestore.
  ///
  /// In en, this message translates to:
  /// **'To restore, install Old Brain Fix, choose “Restore from a Backup” on the first screen, pick the newest Backup file and type this key, or scan the QR code.'**
  String get recoverySheetStepRestore;

  /// No description provided for @recoverySheetStepSettings.
  ///
  /// In en, this message translates to:
  /// **'A Backup file brings the settings, the locks, the folders and the paired Devices back. A few, such as the alarm sound, are set again on the new Device.'**
  String get recoverySheetStepSettings;

  /// No description provided for @backupAutoTitle.
  ///
  /// In en, this message translates to:
  /// **'Google backup'**
  String get backupAutoTitle;

  /// No description provided for @backupAutoSwitch.
  ///
  /// In en, this message translates to:
  /// **'Also keep the newest Backup in my Google account'**
  String get backupAutoSwitch;

  /// No description provided for @backupAutoDetail.
  ///
  /// In en, this message translates to:
  /// **'Android\'s own backup then keeps the newest Backup file, encrypted as it is, in your Google account, and nothing else of the app. On a new phone it comes back with your apps, and the app asks for the passphrase or the recovery key.'**
  String get backupAutoDetail;

  /// No description provided for @backupAutoTooBig.
  ///
  /// In en, this message translates to:
  /// **'The newest Backup is larger than the 25 MB Android sends to Google, so Google keeps none. A folder still takes it.'**
  String get backupAutoTooBig;

  /// No description provided for @restoreFoundTitle.
  ///
  /// In en, this message translates to:
  /// **'A Backup came back'**
  String get restoreFoundTitle;

  /// No description provided for @restoreFound.
  ///
  /// In en, this message translates to:
  /// **'This phone brought a Backup back from your Google account. Open it with your passphrase or with the recovery key from the Recovery Sheet.'**
  String get restoreFound;

  /// No description provided for @restoreFoundSkip.
  ///
  /// In en, this message translates to:
  /// **'Start without it'**
  String get restoreFoundSkip;

  /// No description provided for @profileTitle.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profileTitle;

  /// No description provided for @profileNoName.
  ///
  /// In en, this message translates to:
  /// **'No name'**
  String get profileNoName;

  /// No description provided for @profileName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get profileName;

  /// No description provided for @profileCode.
  ///
  /// In en, this message translates to:
  /// **'Your code'**
  String get profileCode;

  /// No description provided for @profilePictureChange.
  ///
  /// In en, this message translates to:
  /// **'Change the picture'**
  String get profilePictureChange;

  /// No description provided for @profilePictureChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose a picture'**
  String get profilePictureChoose;

  /// No description provided for @profilePictureTake.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get profilePictureTake;

  /// No description provided for @profilePictureInitials.
  ///
  /// In en, this message translates to:
  /// **'Show initials instead'**
  String get profilePictureInitials;

  /// No description provided for @profilePictureUnreadable.
  ///
  /// In en, this message translates to:
  /// **'This picture cannot be read.'**
  String get profilePictureUnreadable;

  /// No description provided for @profileCropTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose the square'**
  String get profileCropTitle;

  /// No description provided for @profileCropHint.
  ///
  /// In en, this message translates to:
  /// **'Drag the square to move it. The slider sets its size.'**
  String get profileCropHint;

  /// No description provided for @profileCropSize.
  ///
  /// In en, this message translates to:
  /// **'Size of the square'**
  String get profileCropSize;

  /// No description provided for @profileCropUse.
  ///
  /// In en, this message translates to:
  /// **'Use this part'**
  String get profileCropUse;

  /// No description provided for @profileBackups.
  ///
  /// In en, this message translates to:
  /// **'Backups and recovery'**
  String get profileBackups;

  /// No description provided for @profileDevices.
  ///
  /// In en, this message translates to:
  /// **'Your Devices'**
  String get profileDevices;

  /// No description provided for @profileDeviceSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings of this Device'**
  String get profileDeviceSettings;

  /// No description provided for @profileDeviceSettingsDetail.
  ///
  /// In en, this message translates to:
  /// **'Most belong to this Device; Simple or Advanced and the Trash setting sync to your own Devices.'**
  String get profileDeviceSettingsDetail;

  /// No description provided for @profileWhichTitle.
  ///
  /// In en, this message translates to:
  /// **'Which one is you?'**
  String get profileWhichTitle;

  /// No description provided for @profileWhichText.
  ///
  /// In en, this message translates to:
  /// **'Both Devices had a Profile of their own. The one you pick is kept on all of your Devices.'**
  String get profileWhichText;

  /// No description provided for @profileWhichThisDevice.
  ///
  /// In en, this message translates to:
  /// **'On this Device'**
  String get profileWhichThisDevice;

  /// No description provided for @profileWhichOtherDevice.
  ///
  /// In en, this message translates to:
  /// **'On the other Device'**
  String get profileWhichOtherDevice;

  /// No description provided for @profileWhichPick.
  ///
  /// In en, this message translates to:
  /// **'This is me'**
  String get profileWhichPick;

  /// No description provided for @profileWhichLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get profileWhichLater;

  /// No description provided for @profileWhichWaiting.
  ///
  /// In en, this message translates to:
  /// **'Your Devices have two Profiles. Pick yours.'**
  String get profileWhichWaiting;

  /// Over the other person's Profile while inviting them to a Shared Area.
  ///
  /// In en, this message translates to:
  /// **'Share {area} with this person?'**
  String inviteConfirmTitle(String area);

  /// No description provided for @inviteConfirmText.
  ///
  /// In en, this message translates to:
  /// **'Compare the code with the one on their Profile page. Only then is anything shared.'**
  String get inviteConfirmText;

  /// No description provided for @inviteConfirmShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get inviteConfirmShare;

  /// No description provided for @profileTheirCode.
  ///
  /// In en, this message translates to:
  /// **'Their code'**
  String get profileTheirCode;

  /// Read out for another person's picture on a Note's card.
  ///
  /// In en, this message translates to:
  /// **'Written by {name}'**
  String authorPicture(String name);

  /// No description provided for @shareCancelled.
  ///
  /// In en, this message translates to:
  /// **'Nothing was shared.'**
  String get shareCancelled;

  /// No description provided for @personVerified.
  ///
  /// In en, this message translates to:
  /// **'Verified: code compared in person.'**
  String get personVerified;

  /// No description provided for @personNotVerified.
  ///
  /// In en, this message translates to:
  /// **'Not verified: compare codes in person to be sure.'**
  String get personNotVerified;

  /// No description provided for @personCodesDiffered.
  ///
  /// In en, this message translates to:
  /// **'The codes differ: this Profile may not be the person it names.'**
  String get personCodesDiffered;

  /// No description provided for @personForMe.
  ///
  /// In en, this message translates to:
  /// **'Name and picture for me'**
  String get personForMe;

  /// No description provided for @personForMeDetail.
  ///
  /// In en, this message translates to:
  /// **'Only you see them, on your own Devices. Their own name and picture stay as they are.'**
  String get personForMeDetail;

  /// No description provided for @personForMeName.
  ///
  /// In en, this message translates to:
  /// **'Name for me'**
  String get personForMeName;

  /// No description provided for @personForMePicture.
  ///
  /// In en, this message translates to:
  /// **'Change the picture for me'**
  String get personForMePicture;

  /// No description provided for @personTheirPicture.
  ///
  /// In en, this message translates to:
  /// **'Use their own picture'**
  String get personTheirPicture;

  /// No description provided for @profilePeopleEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nobody yet. The people you add from their Profile card, share an Area with or accept Sent Items from show here.'**
  String get profilePeopleEmpty;

  /// The browser's button for the person filter: a menu of "Me" and every person, each one put in or out.
  ///
  /// In en, this message translates to:
  /// **'Show Notes by…'**
  String get personFilter;

  /// No description provided for @personFilterMe.
  ///
  /// In en, this message translates to:
  /// **'Me'**
  String get personFilterMe;

  /// No description provided for @personFilterEveryone.
  ///
  /// In en, this message translates to:
  /// **'Everyone'**
  String get personFilterEveryone;

  /// No description provided for @personFilterShowing.
  ///
  /// In en, this message translates to:
  /// **'Only Notes by'**
  String get personFilterShowing;

  /// Announcement at the top after "+" of an Area, a Topic or All Notes made a Note that the person filter (Show Notes by…) hides (obf-1070); it ends with showHidden.
  ///
  /// In en, this message translates to:
  /// **'Made, hidden by the filter'**
  String get madeHiddenByFilter;

  /// The word at the end of the announcement madeHiddenByFilter: its tap clears the person filter, so the Note made shows.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get showHidden;

  /// On another person's Profile: opens All Notes with only the Notes this person wrote.
  ///
  /// In en, this message translates to:
  /// **'Their Notes'**
  String get personTheirNotes;

  /// Title of the crash screen that replaces the app after an unexpected error.
  ///
  /// In en, this message translates to:
  /// **'That should not have happened'**
  String get crashTitle;

  /// Text of the crash screen, under its title.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix ran into an unexpected error. Your saved Notes are safe. Restart the app, and if this happens again, send the report so it can be fixed.'**
  String get crashBody;

  /// Crash screen button: starts the app again.
  ///
  /// In en, this message translates to:
  /// **'Restart the app'**
  String get crashRestart;

  /// Crash screen button: opens a mail to the developer with the error report.
  ///
  /// In en, this message translates to:
  /// **'Send report to the developer'**
  String get crashSendReport;

  /// Announcement at the next start after the app died; tapping it opens the dialog of what happened, with Close and Report.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix stopped unexpectedly last time. Tap for details.'**
  String get crashLastRunBody;

  /// Title of the dialog the announcement after an unexpected stop opens.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix stopped unexpectedly'**
  String get crashLastRunTitle;

  /// Cause in the dialog after an unexpected stop, when a crash log or the system's exit record says what happened.
  ///
  /// In en, this message translates to:
  /// **'The last run ended with an error or was ended by the system; the text below says how.'**
  String get crashLastRunErrorCause;

  /// Cause in the dialog after an unexpected stop, when nothing recorded why the app ended.
  ///
  /// In en, this message translates to:
  /// **'The last run was ended while on screen without leaving an error behind, most likely because the phone ran short of memory.'**
  String get crashLastRunKilledCause;

  /// Fix sentence in the dialog after an unexpected stop, after the cause.
  ///
  /// In en, this message translates to:
  /// **'Your saved Notes are safe. “Report” sends this text to the developer by mail; “Close” sends nothing.'**
  String get crashLastRunFix;

  /// No description provided for @sendToPerson.
  ///
  /// In en, this message translates to:
  /// **'Send to a person'**
  String get sendToPerson;

  /// No description provided for @addToCalendar.
  ///
  /// In en, this message translates to:
  /// **'Add to calendar'**
  String get addToCalendar;

  /// No description provided for @deleteNoteQuestion.
  ///
  /// In en, this message translates to:
  /// **'Move this Note to the trash?'**
  String get deleteNoteQuestion;

  /// No description provided for @deleteNoteDetail.
  ///
  /// In en, this message translates to:
  /// **'It stays in the trash for 30 days.'**
  String get deleteNoteDetail;

  /// No description provided for @deleteNoteLinkedQuestion.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Move this Note and its 1 Routine to the trash?} other{Move this Note and its {count} Routines and Reminders to the trash?}}'**
  String deleteNoteLinkedQuestion(int count);

  /// No description provided for @deleteNoteReminderQuestion.
  ///
  /// In en, this message translates to:
  /// **'Move this Note and its 1 Reminder to the trash?'**
  String get deleteNoteReminderQuestion;

  /// Button under a voice recording, and entry of the card's menu: removes the recording only; its Transcript stays in the Note's text (obf-1207, obf-1234).
  ///
  /// In en, this message translates to:
  /// **'Remove recording'**
  String get removeRecording;

  /// No description provided for @removePhotoKeepText.
  ///
  /// In en, this message translates to:
  /// **'Remove photo'**
  String get removePhotoKeepText;

  /// No description provided for @removeRecordingQuestion.
  ///
  /// In en, this message translates to:
  /// **'Remove this recording?'**
  String get removeRecordingQuestion;

  /// No description provided for @removePhotoQuestion.
  ///
  /// In en, this message translates to:
  /// **'Remove this photo?'**
  String get removePhotoQuestion;

  /// No description provided for @removeAttachmentDetail.
  ///
  /// In en, this message translates to:
  /// **'The file goes from all your Devices and from everyone you share the Note\'s Area with. The text stays on the Note.'**
  String get removeAttachmentDetail;

  /// No description provided for @removeRecordingDetail.
  ///
  /// In en, this message translates to:
  /// **'The recording goes from all your Devices and from everyone you share the Note\'s Area with.'**
  String get removeRecordingDetail;

  /// No description provided for @remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// What a screen reader says for the Remove at the end of a captured detail's line in the Captured badge's dialog.
  ///
  /// In en, this message translates to:
  /// **'{detail, select, place{Remove the place} event{Remove the calendar events} device{Remove the Bluetooth devices} other{Remove the app}}'**
  String removeCapturedLabel(String detail);

  /// No description provided for @removeCapturedQuestion.
  ///
  /// In en, this message translates to:
  /// **'{detail, select, place{Remove the place from this Note?} event{Remove the calendar events from this Note?} device{Remove the Bluetooth devices from this Note?} other{Remove the app from this Note?}}'**
  String removeCapturedQuestion(String detail);

  /// No description provided for @removeCapturedSectionQuestion.
  ///
  /// In en, this message translates to:
  /// **'{detail, select, place{Remove the place from this Section?} event{Remove the calendar events from this Section?} device{Remove the Bluetooth devices from this Section?} other{Remove the app from this Section?}}'**
  String removeCapturedSectionQuestion(String detail);

  /// No description provided for @removeCapturedDetail.
  ///
  /// In en, this message translates to:
  /// **'It goes from all your Devices and from everyone you share the Note\'s Area with. The time it was captured stays.'**
  String get removeCapturedDetail;

  /// Announcement when Remove in the Captured badge's dialog was refused.
  ///
  /// In en, this message translates to:
  /// **'A captured detail could not be removed.'**
  String get removeCapturedFailed;

  /// No description provided for @removeCapturedFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Not removed'**
  String get removeCapturedFailedTitle;

  /// No description provided for @removeCapturedFailedCause.
  ///
  /// In en, this message translates to:
  /// **'This Device may not change this Note any more, for example because a role in its Area changed.'**
  String get removeCapturedFailedCause;

  /// No description provided for @removeCapturedFailedFix.
  ///
  /// In en, this message translates to:
  /// **'The detail stays on the Note. A Manager of the Area can remove it.'**
  String get removeCapturedFailedFix;

  /// Button under a voice recording that transcribes it again and appends the Transcript to the Note's text as one more block (obf-1234).
  ///
  /// In en, this message translates to:
  /// **'Transcribe again'**
  String get transcribeAgain;

  /// Button under a photo or file that reads its text again and appends it to the Note's text as one more block (obf-1234).
  ///
  /// In en, this message translates to:
  /// **'Read the text again'**
  String get readTextAgain;

  /// No description provided for @removePhotoTextQuestion.
  ///
  /// In en, this message translates to:
  /// **'Remove this Photo Text?'**
  String get removePhotoTextQuestion;

  /// No description provided for @removeGeneratedTextDetail.
  ///
  /// In en, this message translates to:
  /// **'Search no longer finds the text, on all your Devices. The file stays, and the text can be made from it again.'**
  String get removeGeneratedTextDetail;

  /// Announcement when Transcribe again brought no Transcript.
  ///
  /// In en, this message translates to:
  /// **'A recording could not be transcribed.'**
  String get transcribeAgainFailed;

  /// No description provided for @transcribeAgainFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Recording not transcribed'**
  String get transcribeAgainFailedTitle;

  /// No description provided for @transcribeAgainFailedCause.
  ///
  /// In en, this message translates to:
  /// **'Whisper made no text from this recording.'**
  String get transcribeAgainFailedCause;

  /// Announcement when Read the text again brought no Photo Text.
  ///
  /// In en, this message translates to:
  /// **'The text in a photo could not be read.'**
  String get readTextAgainFailed;

  /// No description provided for @readTextAgainFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Photo not read'**
  String get readTextAgainFailedTitle;

  /// No description provided for @readTextAgainFailedCause.
  ///
  /// In en, this message translates to:
  /// **'The text recognition could not read this photo.'**
  String get readTextAgainFailedCause;

  /// No description provided for @generatedTextAgainFix.
  ///
  /// In en, this message translates to:
  /// **'The file stays on the Note; try again later.'**
  String get generatedTextAgainFix;

  /// Heading of the menu that chooses how fast recordings play.
  ///
  /// In en, this message translates to:
  /// **'Playback speed'**
  String get playbackSpeed;

  /// The current playback speed beside a play button, as in "1.5×"; speed is the number as the locale writes it.
  ///
  /// In en, this message translates to:
  /// **'{speed}×'**
  String playbackSpeedLabel(String speed);

  /// One speed in the playback speed menu, as in "×1.5"; speed is the number as the locale writes it.
  ///
  /// In en, this message translates to:
  /// **'×{speed}'**
  String playbackSpeedOption(String speed);

  /// What a screen reader says for the speed label.
  ///
  /// In en, this message translates to:
  /// **'Playback speed {speed} times'**
  String playbackSpeedSemantics(String speed);

  /// Closes a dialog.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// Button in a failure dialog that mails its details to the developer.
  ///
  /// In en, this message translates to:
  /// **'Report'**
  String get report;

  /// Announcement after a sound file was shared in that this phone cannot transcribe; the Note is kept. The count only picks the grammar and is never shown.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{A shared recording cannot be transcribed.} other{Shared recordings cannot be transcribed.}}'**
  String sharedRecordingFailed(int count);

  /// Title of the dialog explaining why a shared recording cannot be transcribed.
  ///
  /// In en, this message translates to:
  /// **'Recording not transcribed'**
  String get sharedRecordingFailedTitle;

  /// Cause of a shared recording that cannot be transcribed.
  ///
  /// In en, this message translates to:
  /// **'No sound was found in the shared file: it is not a sound file, or it is damaged.'**
  String get sharedRecordingUnreadable;

  /// Cause of a shared recording that cannot be transcribed.
  ///
  /// In en, this message translates to:
  /// **'This phone cannot decode the format of the shared file.'**
  String get sharedRecordingUnsupported;

  /// What to do about a shared recording that cannot be transcribed.
  ///
  /// In en, this message translates to:
  /// **'The file stays in the Note as it is; type what it says into the Note, or share it again as m4a or mp3.'**
  String get sharedRecordingFix;

  /// On another person's Profile page: blocks them, so nothing they write is kept or shown on the user's Devices.
  ///
  /// In en, this message translates to:
  /// **'Block'**
  String get personBlock;

  /// On a blocked person's Profile page: ends the block.
  ///
  /// In en, this message translates to:
  /// **'Unblock'**
  String get personUnblock;

  /// Line on a blocked person's Profile page.
  ///
  /// In en, this message translates to:
  /// **'Blocked: nothing they write is kept or shown, only their check-offs.'**
  String get personBlocked;

  /// Title of the dialog that confirms blocking a person.
  ///
  /// In en, this message translates to:
  /// **'Block {name}?'**
  String personBlockQuestion(String name);

  /// Body of the dialog that confirms blocking a person who manages no Shared Area the user is in.
  ///
  /// In en, this message translates to:
  /// **'Everything {name} wrote is deleted from your Devices, except their check-offs, and nothing more of theirs is kept. A shared folder can still hold their encrypted files, which the app never opens; leaving the folder removes them.'**
  String personBlockDetail(String name);

  /// Body of the dialog that confirms blocking a person who manages Shared Areas the user is in; areas are their names, separated by commas.
  ///
  /// In en, this message translates to:
  /// **'Everything {name} wrote is deleted from your Devices, except their check-offs, and you leave {areas}, which they manage. A shared folder can still hold their encrypted files, which the app never opens; leaving the folder removes them.'**
  String personBlockLeaveDetail(String name, String areas);

  /// Confirms blocking a person together with leaving the Shared Areas they manage.
  ///
  /// In en, this message translates to:
  /// **'Block and leave'**
  String get personBlockLeave;

  /// Title of the dialog that confirms ending a block.
  ///
  /// In en, this message translates to:
  /// **'Unblock {name}?'**
  String personUnblockQuestion(String name);

  /// No description provided for @personUnblockDetail.
  ///
  /// In en, this message translates to:
  /// **'What they wrote comes back with the next sync with a Device that still holds it.'**
  String get personUnblockDetail;

  /// The folded section of People that lists the blocked people.
  ///
  /// In en, this message translates to:
  /// **'Blocked'**
  String get peopleBlocked;

  /// In a Sent Item's preview: keeps nothing of it and blocks its sender.
  ///
  /// In en, this message translates to:
  /// **'Decline and block'**
  String get sentItemBlock;

  /// No description provided for @sentItemBlocked.
  ///
  /// In en, this message translates to:
  /// **'Declined and blocked: nothing was kept.'**
  String get sentItemBlocked;

  /// The cause in the dialog behind 'sentItemNotTaken' when a Sent Item comes from a blocked person; shows nothing of it.
  ///
  /// In en, this message translates to:
  /// **'This file comes from a person you blocked.'**
  String get sentItemFromBlocked;

  /// In the hidden preview of a stranger's Sent Item, under who it is from.
  ///
  /// In en, this message translates to:
  /// **'An unknown person: not among your People.'**
  String get sentItemStranger;

  /// No description provided for @sentItemHidden.
  ///
  /// In en, this message translates to:
  /// **'What they sent stays hidden until you tap Show.'**
  String get sentItemHidden;

  /// Reveals what a stranger's Sent Item holds.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get sentItemShow;

  /// No description provided for @sentItemGone.
  ///
  /// In en, this message translates to:
  /// **'This Sent Item is no longer waiting: it was accepted or declined.'**
  String get sentItemGone;

  /// Agenda line while strangers' Sent Items wait to be shown, accepted or declined.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Sent Item waiting} other{{count} Sent Items waiting}}'**
  String sentItemsWaiting(int count);

  /// No description provided for @sentItemsWaitingTitle.
  ///
  /// In en, this message translates to:
  /// **'Sent Items waiting'**
  String get sentItemsWaitingTitle;

  /// No description provided for @sentItemsNoneWaiting.
  ///
  /// In en, this message translates to:
  /// **'No Sent Items are waiting.'**
  String get sentItemsNoneWaiting;

  /// On the Profile page: shares the own Profile card as a link through the app the user picks.
  ///
  /// In en, this message translates to:
  /// **'Send my Profile'**
  String get profileCardSend;

  /// Under 'Send my Profile'.
  ///
  /// In en, this message translates to:
  /// **'As a small file, through any messenger.'**
  String get profileCardSendDetail;

  /// On the Profile page: shows the own Profile card as a QR code.
  ///
  /// In en, this message translates to:
  /// **'Show my QR'**
  String get profileCardShowQr;

  /// Under 'Show my QR'.
  ///
  /// In en, this message translates to:
  /// **'For someone next to you to scan.'**
  String get profileCardShowQrDetail;

  /// On the Profile page, beside 'Send my Profile' and under People: opens the page to exchange Profiles with someone next to you, the own QR above the camera (obf-1331); also that page's title.
  ///
  /// In en, this message translates to:
  /// **'Exchange in person'**
  String get profileExchangeInPerson;

  /// Under 'Exchange in person'.
  ///
  /// In en, this message translates to:
  /// **'Your QR and the camera, for someone next to you.'**
  String get profileExchangeInPersonDetail;

  /// The fix in the dialog behind 'profileCardNotMade': this Device's key is not bound to the Profile until it synced with another of the user's Devices.
  ///
  /// In en, this message translates to:
  /// **'Sync with your other Device first, then try again.'**
  String get profileCardNotYet;

  /// The cause in the dialog behind 'profileCardNotSent': no app took the shared Profile card.
  ///
  /// In en, this message translates to:
  /// **'No app here can take the file.'**
  String get profileCardNoApp;

  /// Title of the page showing the own Profile card as a QR code.
  ///
  /// In en, this message translates to:
  /// **'My Profile QR'**
  String get profileQrTitle;

  /// Under the Profile card's QR code.
  ///
  /// In en, this message translates to:
  /// **'The other person scans this in Old Brain Fix, under Profile, Add a person. Scanned in person, you are verified for them at once.'**
  String get profileQrHint;

  /// On the QR page when the card does not fit a QR code.
  ///
  /// In en, this message translates to:
  /// **'Your Profile has too many Devices for one QR. Send it as a link instead.'**
  String get profileQrTooLong;

  /// In People on the Profile page: opens the page to add a person from their Profile card.
  ///
  /// In en, this message translates to:
  /// **'Add a person'**
  String get personAdd;

  /// Under 'Add a person'.
  ///
  /// In en, this message translates to:
  /// **'From a QR in a picture or their link.'**
  String get personAddDetail;

  /// At the top of the 'Add a person' page.
  ///
  /// In en, this message translates to:
  /// **'Ask the person to send their Profile through a messenger; the file opens in Old Brain Fix. A QR in a picture or a pasted link adds them here too. Next to you, use Exchange in person.'**
  String get personAddIntro;

  /// On Exchange in person, under the own QR: takes a photo of the other person's QR with the camera (obf-1331).
  ///
  /// In en, this message translates to:
  /// **'Scan their QR'**
  String get personAddScan;

  /// Reads a Profile QR from a picture the user picks, such as a screenshot.
  ///
  /// In en, this message translates to:
  /// **'QR from a picture'**
  String get personAddPicture;

  /// Label of the field the user pastes a Profile card link into.
  ///
  /// In en, this message translates to:
  /// **'Their Profile link'**
  String get personAddLink;

  /// Opens the pasted Profile card link.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get personAddOpen;

  /// The cause in the dialog behind 'cardNotRead': a photo or picture shows no QR code.
  ///
  /// In en, this message translates to:
  /// **'No QR code was found in the picture.'**
  String get cardNoQr;

  /// When a Profile card cannot be read or its signature does not hold.
  ///
  /// In en, this message translates to:
  /// **'This is not a Profile card, or it was changed on the way. Ask for the link again.'**
  String get cardUnreadable;

  /// When the user opens their own Profile card.
  ///
  /// In en, this message translates to:
  /// **'This is your own Profile card.'**
  String get cardOwn;

  /// When the Profile card is a blocked person's.
  ///
  /// In en, this message translates to:
  /// **'This card is from a person you blocked.'**
  String get cardBlocked;

  /// When the Profile card names a person kept here under other keys.
  ///
  /// In en, this message translates to:
  /// **'This card names a person in People but was not made by them.'**
  String get cardRefused;

  /// On a person's Profile just added from their card: shares the own Profile card back.
  ///
  /// In en, this message translates to:
  /// **'Send yours back'**
  String get personSendBack;

  /// Above 'Send yours back'.
  ///
  /// In en, this message translates to:
  /// **'So {name} can add you too.'**
  String personSendBackDetail(String name);

  /// On the Share page: heading of sharing with a person in People through a file.
  ///
  /// In en, this message translates to:
  /// **'Someone not nearby'**
  String get shareAfarHeading;

  /// Under 'Someone not nearby' on the Share page.
  ///
  /// In en, this message translates to:
  /// **'Share it with a person in People. They get a file through any messenger and accept or decline it.'**
  String get shareAfarIntro;

  /// Button on the Share page: opens the list of People to share the Area with.
  ///
  /// In en, this message translates to:
  /// **'Share with…'**
  String get shareAfarPick;

  /// On the Share page when no person in People can be sent an Area.
  ///
  /// In en, this message translates to:
  /// **'Nobody in People can get it yet. Add the person from their Profile card first.'**
  String get shareAfarNobody;

  /// Title of the page that lists the People an Area can be shared with.
  ///
  /// In en, this message translates to:
  /// **'Share {area} with…'**
  String shareWithTitle(String area);

  /// Under a person's name in 'Share with…' when their code was never compared in person.
  ///
  /// In en, this message translates to:
  /// **'Not verified'**
  String get shareNotVerified;

  /// Dialog title, asked once per person when sharing an Area with them from afar.
  ///
  /// In en, this message translates to:
  /// **'How do changes travel with {name}?'**
  String transportTitle(String name);

  /// Choice in 'How do changes travel'.
  ///
  /// In en, this message translates to:
  /// **'A shared folder you both reach'**
  String get transportFolder;

  /// Under 'A shared folder you both reach'.
  ///
  /// In en, this message translates to:
  /// **'Nextcloud, Syncthing or a USB folder; changes travel on their own.'**
  String get transportFolderDetail;

  /// Choice in 'How do changes travel'.
  ///
  /// In en, this message translates to:
  /// **'Files through a messenger'**
  String get transportBundle;

  /// Under 'Files through a messenger'.
  ///
  /// In en, this message translates to:
  /// **'You send changes as a file from their Profile page.'**
  String get transportBundleDetail;

  /// Announced when sharing an Area from afar failed; the tap opens the dialog with the cause and the fix.
  ///
  /// In en, this message translates to:
  /// **'The Area could not be shared.'**
  String get shareAfarFailed;

  /// Announced when a box or Line ticked at once could not be saved afterwards and shows as before again (#338); the tap opens the dialog with the cause and the fix.
  ///
  /// In en, this message translates to:
  /// **'A tick could not be saved.'**
  String get tickFailed;

  /// Title of the dialog opened from the tickFailed announcement.
  ///
  /// In en, this message translates to:
  /// **'Tick not saved'**
  String get tickFailedTitle;

  /// Cause in the tickFailed dialog when the core refused the tick.
  ///
  /// In en, this message translates to:
  /// **'A sync took the box away, or this Device\'s role in the Shared Area, while the tick waited.'**
  String get tickRefusedCause;

  /// Fix in the tickFailed dialog when the core refused the tick.
  ///
  /// In en, this message translates to:
  /// **'Look at the Note again and tick once more, or ask a Manager of the Area for a role.'**
  String get tickRefusedFix;

  /// Cause in the tickFailed dialog when writing the tick failed.
  ///
  /// In en, this message translates to:
  /// **'This Device could not write to its storage.'**
  String get tickStorageCause;

  /// Fix in the tickFailed dialog when writing the tick failed.
  ///
  /// In en, this message translates to:
  /// **'Free some storage, then tick again.'**
  String get tickStorageFix;

  /// The cause in the dialog behind 'areaOfferNotTaken' when a received Area file was sealed for other Devices.
  ///
  /// In en, this message translates to:
  /// **'This shared Area is meant for another person or another of your Devices.'**
  String get areaOfferNotForUs;

  /// The cause in the dialog behind 'areaOfferNotTaken' when a received Area file comes from a blocked person.
  ///
  /// In en, this message translates to:
  /// **'This shared Area comes from a person you blocked.'**
  String get areaOfferFromBlocked;

  /// The cause in the dialog behind 'areaOfferNotTaken' when a received Area file offers an Area this Device holds as its own.
  ///
  /// In en, this message translates to:
  /// **'This Area is your own on this Device already.'**
  String get areaOfferRefused;

  /// The cause in the dialog behind 'areaOfferNotTaken' when a received Area file is damaged or not signed by its sender.
  ///
  /// In en, this message translates to:
  /// **'This file holds no shared Area this app can read.'**
  String get notAnAreaOffer;

  /// Announcement when an Area file came in while the app was locked.
  ///
  /// In en, this message translates to:
  /// **'A shared Area is waiting on the Agenda.'**
  String get areaOfferWaits;

  /// Title of the preview of an Area shared with the user from afar.
  ///
  /// In en, this message translates to:
  /// **'Shared Area'**
  String get areaOfferTitle;

  /// Preview of an Area shared from afar, e.g. 'Ann shares Household with you as Member'.
  ///
  /// In en, this message translates to:
  /// **'{name} shares {area} with you as {role}'**
  String areaOfferText(String name, String area, String role);

  /// Stands for the Area's name in 'shares … with you' when the Area has none.
  ///
  /// In en, this message translates to:
  /// **'an Area'**
  String get areaOfferNoName;

  /// In the preview of a shared Area.
  ///
  /// In en, this message translates to:
  /// **'Changes travel through a shared folder you both reach.'**
  String get areaOfferByFolder;

  /// In the preview of a shared Area.
  ///
  /// In en, this message translates to:
  /// **'Changes travel as files through a messenger.'**
  String get areaOfferByBundle;

  /// In the preview of a shared Area.
  ///
  /// In en, this message translates to:
  /// **'Nothing of the Area is kept until you accept.'**
  String get areaOfferKeepsNothing;

  /// Announcement after accepting a shared Area.
  ///
  /// In en, this message translates to:
  /// **'Shared Area accepted.'**
  String get areaOfferAccepted;

  /// Announcement when a waiting shared Area was decided meanwhile.
  ///
  /// In en, this message translates to:
  /// **'This shared Area is no longer waiting: it was accepted or declined.'**
  String get areaOfferGone;

  /// Dialog after accepting a shared Area whose changes travel by a folder, when none is chosen here.
  ///
  /// In en, this message translates to:
  /// **'Choose the shared folder?'**
  String get areaOfferFolderQuestion;

  /// Body of 'Choose the shared folder?'.
  ///
  /// In en, this message translates to:
  /// **'Changes of {area} travel through a folder you both reach. Choose it now, or later under Sync.'**
  String areaOfferFolderDetail(String area);

  /// Button in 'Choose the shared folder?'.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get areaOfferFolderLater;

  /// Agenda line while Areas shared from afar wait to be accepted or declined.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 shared Area waiting} other{{count} shared Areas waiting}}'**
  String areaOffersWaiting(int count);

  /// Title of the list of Areas shared from afar that wait.
  ///
  /// In en, this message translates to:
  /// **'Shared Areas waiting'**
  String get areaOffersWaitingTitle;

  /// Empty list of waiting shared Areas.
  ///
  /// In en, this message translates to:
  /// **'No shared Areas are waiting.'**
  String get areaOffersNoneWaiting;

  /// On a person's Profile page when changes travel with them by files: shares a bundle of the Shared Areas.
  ///
  /// In en, this message translates to:
  /// **'Send changes to {name}'**
  String personSendChanges(String name);

  /// Under 'Send changes to …'.
  ///
  /// In en, this message translates to:
  /// **'As a file through any messenger.'**
  String get personSendChangesDetail;

  /// The Changes Nudge's notification: people synced by bundles lack changes. names is a list such as 'Bob and Carol'.
  ///
  /// In en, this message translates to:
  /// **'Changes for {names}'**
  String changesNudgeTitle(String names);

  /// Under the Changes Nudge's title.
  ///
  /// In en, this message translates to:
  /// **'Tap to send them.'**
  String get changesNudgeBody;

  /// The Changes Nudge on the lock screen, without the names.
  ///
  /// In en, this message translates to:
  /// **'Changes are waiting to be sent'**
  String get changesNudgePublic;

  /// Joins a list of names: first holds all but the last, separated by commas.
  ///
  /// In en, this message translates to:
  /// **'{first} and {last}'**
  String namesAnd(String first, String last);

  /// A Note's job with no time, done once (CONTEXT.md: Frog).
  ///
  /// In en, this message translates to:
  /// **'Frog'**
  String get frog;

  /// Heading of the Agenda section that offers two Frogs a day; tapping it opens the Frog view.
  ///
  /// In en, this message translates to:
  /// **'Eat a frog'**
  String get eatAFrog;

  /// Swaps a Frog offered on the Agenda for the next one.
  ///
  /// In en, this message translates to:
  /// **'Another one'**
  String get anotherFrog;

  /// No description provided for @frogsTitle.
  ///
  /// In en, this message translates to:
  /// **'Frogs'**
  String get frogsTitle;

  /// The folded section of the Frog view with the Frogs checked off.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get frogsDone;

  /// No description provided for @frogDoneOn.
  ///
  /// In en, this message translates to:
  /// **'Done on {date}'**
  String frogDoneOn(String date);

  /// No description provided for @frogsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No open Frogs. \"Routine, Reminder, Frog or Session\" on a Note\'s card makes one.'**
  String get frogsEmpty;

  /// A Frog from a locked Area set to Masked, on the Agenda.
  ///
  /// In en, this message translates to:
  /// **'Private Frog'**
  String get maskedFrog;

  /// No description provided for @deleteFrogQuestion.
  ///
  /// In en, this message translates to:
  /// **'Move this Frog to the trash? Its Note stays.'**
  String get deleteFrogQuestion;

  /// The Frog badge's value in the Note editor while the Frog is not eaten (#259).
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get frogOpen;

  /// No description provided for @frogEatenToday.
  ///
  /// In en, this message translates to:
  /// **'Eaten today'**
  String get frogEatenToday;

  /// No description provided for @frogEatenYesterday.
  ///
  /// In en, this message translates to:
  /// **'Eaten yesterday'**
  String get frogEatenYesterday;

  /// The Frog badge's menu: checks the Frog off.
  ///
  /// In en, this message translates to:
  /// **'Eat now'**
  String get frogEatNow;

  /// The Frog badge's menu: moves the Frog to the trash after asking; its Note stays.
  ///
  /// In en, this message translates to:
  /// **'Remove the Frog'**
  String get frogRemove;

  /// A Note card's menu entry that gives the Note its first Tally field (CONTEXT.md: Tally).
  ///
  /// In en, this message translates to:
  /// **'Make it a Tally'**
  String get makeTally;

  /// Records a new entry in a Tally (CONTEXT.md: Entry).
  ///
  /// In en, this message translates to:
  /// **'Add entry'**
  String get addTallyEntry;

  /// In a Tally card's menu on Android: puts a shortcut to the Tally's entry page on the home screen (#284).
  ///
  /// In en, this message translates to:
  /// **'Add to home screen'**
  String get addToHomeScreen;

  /// In a Tally card's menu on the iPhone: puts the Tally's entry page among the actions of the app icon's long press (#284).
  ///
  /// In en, this message translates to:
  /// **'Add to the app icon'**
  String get addToHomeScreenIphone;

  /// Announced when the phone's home screen cannot take a Tally's shortcut (#284).
  ///
  /// In en, this message translates to:
  /// **'This home screen takes no shortcuts.'**
  String get tallyShortcutNotTaken;

  /// Announced on the iPhone after Add to the app icon (#284).
  ///
  /// In en, this message translates to:
  /// **'{name} is in the app icon\'s menu: touch and hold the icon on the Home Screen.'**
  String tallyShortcutOnIcon(String name);

  /// Announced when a Tally's home-screen shortcut is tapped after the Tally was deleted or trashed (#284).
  ///
  /// In en, this message translates to:
  /// **'This Tally is no longer there.'**
  String get tallyShortcutGone;

  /// Makes a Note a Checklist: every line becomes a Line, unless the first looks like a heading, which stays as its name (CONTEXT.md: Checklist, Line, Name).
  ///
  /// In en, this message translates to:
  /// **'Make it a Checklist'**
  String get makeChecklist;

  /// Turns a Checklist back into a plain Note, every Line a line of its text.
  ///
  /// In en, this message translates to:
  /// **'Back to a plain Note'**
  String get checklistToPlain;

  /// Unchecks every Line of a Checklist, to use it again.
  ///
  /// In en, this message translates to:
  /// **'Uncheck all'**
  String get checklistUncheckAll;

  /// No description provided for @checklistHeading.
  ///
  /// In en, this message translates to:
  /// **'Checklist'**
  String get checklistHeading;

  /// The compact view of a Checklist's card (#189): how many of its Lines are open.
  ///
  /// In en, this message translates to:
  /// **'{open} of {count} open'**
  String checklistOpenCount(int open, int count);

  /// The detailed view of a Shopping List's card (#189): the folded struck Lines, how many; a tap shows or hides them.
  ///
  /// In en, this message translates to:
  /// **'{count} struck through'**
  String shoppingStruckCount(int count);

  /// The compact view of a Tally's card (#189): a field's name, its total today as a number and its target with the unit, such as 'Steps 7000 / 10000 steps'.
  ///
  /// In en, this message translates to:
  /// **'{field} {total} / {target}'**
  String tallyCardTotal(String field, String total, String target);

  /// The compact view of a Tally's card (#189): a field without a target, its name and its total today with the unit, such as 'Books 1 books'.
  ///
  /// In en, this message translates to:
  /// **'{field} {total}'**
  String tallyCardTotalOnly(String field, String total);

  /// Under a Tally's Check field, on its card and its compact view (obf-1203): the day it was last ticked, as how many days before today, such as 'Last: 12 days ago'.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =0{Last: today} =1{Last: yesterday} other{Last: {days} days ago}}'**
  String tallyCheckLast(int days);

  /// Under a Tally's Check field, on its card and its compact view (obf-1203), in place of 'Last: 12 days ago' while no entry ticks it.
  ///
  /// In en, this message translates to:
  /// **'Not yet'**
  String get tallyCheckNever;

  /// Under a Tally's Check field, on its card and its compact view (obf-1203): how often it was ticked in this calendar week, month and year, each from its first day up to today.
  ///
  /// In en, this message translates to:
  /// **'This week {week} · this month {month} · this year {year}'**
  String tallyCheckCounts(int week, int month, int year);

  /// Read out for a day of a Check field's grid of the last three weeks (obf-1375) on which the field was ticked; the day is its short weekday and date, such as 'Tue 20 Oct'.
  ///
  /// In en, this message translates to:
  /// **'{day}: ticked'**
  String tallyCheckDayTicked(String day);

  /// Read out for a day up to today of a Check field's grid of the last three weeks (obf-1375) on which the field was not ticked; the day is its short weekday and date, such as 'Tue 20 Oct'.
  ///
  /// In en, this message translates to:
  /// **'{day}: not ticked'**
  String tallyCheckDayNotTicked(String day);

  /// A button at the top of the New Tally page opened from '+' (obf-1203): asks a person's name and makes a Tally of the times the user met them.
  ///
  /// In en, this message translates to:
  /// **'Met with someone…'**
  String get tallyMetWith;

  /// The title of the dialog that asks the person's name for 'Met with someone…' (obf-1203).
  ///
  /// In en, this message translates to:
  /// **'Who did you meet?'**
  String get tallyMetWithTitle;

  /// What the name of a Tally made by 'Met with someone…' starts with, followed by the person's name, such as 'Met with Anna' (obf-1203).
  ///
  /// In en, this message translates to:
  /// **'Met with'**
  String get tallyMetWithPrefix;

  /// The name of the one Check field of a Tally made by 'Met with someone…' (obf-1203): ticked in an entry when the user met the person.
  ///
  /// In en, this message translates to:
  /// **'Met'**
  String get tallyMetField;

  /// The hint in the name field of 'Who did you meet?' (obf-1244): a name typed makes a new Person; the Persons listed under it, matching what is typed, can be picked instead.
  ///
  /// In en, this message translates to:
  /// **'Name, or pick a Person below'**
  String get tallyMetWithHint;

  /// The button of 'Who did you meet?' (obf-1244) that makes a new Person of the name typed and the Tally of meeting them, linked by the Relation 'Met'.
  ///
  /// In en, this message translates to:
  /// **'New Person'**
  String get tallyMetWithNewPerson;

  /// The compact view of the card of a Note that runs a Session (#189): its next run, a date and a time.
  ///
  /// In en, this message translates to:
  /// **'Next: {when}'**
  String sessionCardNext(String when);

  /// The compact view of the card of a Note that runs a Session (#189): how many of its runs were Done and how many skipped (#269) since the week began.
  ///
  /// In en, this message translates to:
  /// **'done {done} / skipped {skipped} this week'**
  String sessionCardWeek(int done, int skipped);

  /// The heading over a Session Note's history on its detailed card (#191): how often its Routines were Done and Missed in each of the last four weeks.
  ///
  /// In en, this message translates to:
  /// **'Last 4 weeks'**
  String get sessionHistory;

  /// One week of a Session Note's history on its detailed card (#191): the day the week starts, and how many runs of all its Routines were Done and how many skipped (#269) in it.
  ///
  /// In en, this message translates to:
  /// **'Week of {day}: done {done} / skipped {skipped}'**
  String sessionHistoryWeek(String day, int done, int skipped);

  /// A Session's past runs on its card and its page (#264): each Occurrence before today with a pick, newest first, its date and each picked Tally done or not done.
  ///
  /// In en, this message translates to:
  /// **'Past runs'**
  String get sessionRuns;

  /// No description provided for @sessionRunsNone.
  ///
  /// In en, this message translates to:
  /// **'No past runs yet.'**
  String get sessionRunsNone;

  /// No description provided for @sessionRunDone.
  ///
  /// In en, this message translates to:
  /// **'{name}: done'**
  String sessionRunDone(String name);

  /// No description provided for @sessionRunNotDone.
  ///
  /// In en, this message translates to:
  /// **'{name}: not done'**
  String sessionRunNotDone(String name);

  /// No description provided for @sessionOlderRuns.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 older run on the Session\'s page} other{{count} older runs on the Session\'s page}}'**
  String sessionOlderRuns(int count);

  /// No description provided for @checklistRenameTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename Line'**
  String get checklistRenameTitle;

  /// No description provided for @checklistMoveUp.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get checklistMoveUp;

  /// No description provided for @checklistMoveDown.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get checklistMoveDown;

  /// No description provided for @checklistIndent.
  ///
  /// In en, this message translates to:
  /// **'Put under the Line above'**
  String get checklistIndent;

  /// Takes a Line out of the group it is in.
  ///
  /// In en, this message translates to:
  /// **'Back to the top level'**
  String get checklistOutdent;

  /// No description provided for @checklistDeleteQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete this Line?'**
  String get checklistDeleteQuestion;

  /// Makes a Note a Shopping List: every line becomes a Line that comes back a while after it is checked, unless the first looks like a heading, which stays as its name (CONTEXT.md: Shopping List, Line, Name).
  ///
  /// In en, this message translates to:
  /// **'Make it a Shopping List'**
  String get makeShoppingList;

  /// No description provided for @shoppingHeading.
  ///
  /// In en, this message translates to:
  /// **'Shopping List'**
  String get shoppingHeading;

  /// A compact card of a Shopping List: how many of its Lines are not struck through.
  ///
  /// In en, this message translates to:
  /// **'{count} open'**
  String shoppingOpenCount(int count);

  /// Faint beside a struck Line of a Shopping List (#328): it is open again this many days from today, 1 to 13; the struck Lines show the soonest back first.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{tomorrow} other{in {count} days}}'**
  String shoppingBackDays(int count);

  /// Faint beside a struck Line of a Shopping List (#328): it is open again in about this many weeks, from 14 to 59 days from today.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{in 1 week} other{in {count} weeks}}'**
  String shoppingBackWeeks(int count);

  /// Faint beside a struck Line of a Shopping List (#328): it is open again in about this many months, from 60 days to under a year from today.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{in 1 month} other{in {count} months}}'**
  String shoppingBackMonths(int count);

  /// Faint beside a struck Line of a Shopping List (#328): it is open again in about this many years, a year or more from today.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{in 1 year} other{in {count} years}}'**
  String shoppingBackYears(int count);

  /// The setting a Shopping List Line's badge shows and the title of its dialog (#195): how long the Line stays struck once checked (CONTEXT.md: Shopping List).
  ///
  /// In en, this message translates to:
  /// **'Reappear time'**
  String get shoppingReappear;

  /// Reappear time of a Line that is gone once checked and does not come back.
  ///
  /// In en, this message translates to:
  /// **'Once'**
  String get shoppingOnce;

  /// Reappear time of a Line: it comes back this many weeks after it was checked.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 week} other{{count} weeks}}'**
  String shoppingWeeks(int count);

  /// Reappear time of a Line without a time (#195, stored as none; obf-1357 named it Manual): once checked it stays struck through until it is unchecked by hand or a time is set. A choice in the reappear time dialog, and the words of the time on the badge and in a Sent Item's preview. A new Line is Once instead (obf-1356).
  ///
  /// In en, this message translates to:
  /// **'Manual'**
  String get shoppingReappearManual;

  /// In the reappear time dialog of a Shopping List Line (#195), the choice whose number and unit follow below it: the Line comes back this long after it was checked.
  ///
  /// In en, this message translates to:
  /// **'After'**
  String get shoppingReappearAfter;

  /// The setting badge of a Shopping List in the Note editor and the desktop's Note dialog, and the title of its dialog, a Line's reappear time dialog (obf-1358): the reappear time the Lines added to the list from now on get; the Lines it has keep theirs. Once until set (CONTEXT.md: Shopping List).
  ///
  /// In en, this message translates to:
  /// **'Reappear time for new Lines'**
  String get shoppingNewLinesReappear;

  /// In the ⋮ of a Shopping List's Note editor on the phone and of its Note dialog on the desktop (obf-1359): puts a box on each Line this Device may change, to set the reappear time of the ticked ones in one dialog.
  ///
  /// In en, this message translates to:
  /// **'Select Lines'**
  String get shoppingSelectLines;

  /// Screen-reader name of the box of a Shopping List Line while Select Lines is on (obf-1359); line is the Line's text.
  ///
  /// In en, this message translates to:
  /// **'Select {line}'**
  String shoppingSelectLine(String line);

  /// The tooltip of the ⋮ beside a Section's format button in the phone's Note editor and the desktop's Note dialog and a Note's own window (obf-1349); it offers Delete and, for a merged Note, Undo Merge.
  ///
  /// In en, this message translates to:
  /// **'More for this Section'**
  String get sectionMore;

  /// An entry of a merged Note's Section ⋮ in the Note editor (obf-1349): makes the merged Note a Note of its own again.
  ///
  /// In en, this message translates to:
  /// **'Undo Merge'**
  String get sectionUndoMerge;

  /// The announcement with Undo at the top after Delete in a Section's ⋮ on the phone (obf-1349).
  ///
  /// In en, this message translates to:
  /// **'The Section was deleted'**
  String get undoSectionDeleted;

  /// The announcement with Undo at the top after Undo Merge in a Section's ⋮ on the phone (obf-1349).
  ///
  /// In en, this message translates to:
  /// **'The Merge was undone'**
  String get undoSectionUnmerged;

  /// Under a deleted Section's text in the trash (obf-1349): the Note it comes back to when restored.
  ///
  /// In en, this message translates to:
  /// **'Section of {note}'**
  String trashedSectionOf(String note);

  /// The heading of the desktop trash's box of Sections deleted on their own (obf-1349), beside the boxes of Routines and Frogs.
  ///
  /// In en, this message translates to:
  /// **'Sections'**
  String get trashedSectionsHeading;

  /// A Spotlight (obf-1043) on the first Section's ⋮ in the Note editor (obf-1349): Delete moves the Section to the trash, Undo Merge makes a merged Note its own again. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'A Section\'s ⋮ deletes it or undoes its Merge.'**
  String get spotEditorSectionMore;

  /// Reappear time of a Line: it comes back this many days after it was checked (#195).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day} other{{count} days}}'**
  String shoppingDays(int count);

  /// Reappear time of a Line: it comes back on the same day of the month this many months after it was checked (#195).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 month} other{{count} months}}'**
  String shoppingMonths(int count);

  /// Reappear time of a Line: it comes back on the same day this many years after it was checked (#195).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 year} other{{count} years}}'**
  String shoppingYears(int count);

  /// Short text on a Shopping List Line's badge (#195): a reappear time of this many days.
  ///
  /// In en, this message translates to:
  /// **'{count}d'**
  String shoppingShortDays(int count);

  /// Short text on a Shopping List Line's badge (#195): a reappear time of this many weeks.
  ///
  /// In en, this message translates to:
  /// **'{count}w'**
  String shoppingShortWeeks(int count);

  /// Short text on a Shopping List Line's badge (#195): a reappear time of this many months.
  ///
  /// In en, this message translates to:
  /// **'{count}m'**
  String shoppingShortMonths(int count);

  /// Short text on a Shopping List Line's badge (#195): a reappear time of this many years.
  ///
  /// In en, this message translates to:
  /// **'{count}y'**
  String shoppingShortYears(int count);

  /// On the desktop, in a Shopping List Line's menu and on its confirm button: moves the Line to the trash, as a Checklist's Delete does (ADR 0030). The phone uses delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get shoppingDeleteForGood;

  /// No description provided for @tallyHeading.
  ///
  /// In en, this message translates to:
  /// **'Tally'**
  String get tallyHeading;

  /// No description provided for @tallyNewField.
  ///
  /// In en, this message translates to:
  /// **'New field'**
  String get tallyNewField;

  /// No description provided for @tallyField.
  ///
  /// In en, this message translates to:
  /// **'Field'**
  String get tallyField;

  /// No description provided for @tallyFieldName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get tallyFieldName;

  /// No description provided for @tallyFieldNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Push-ups, Pages read'**
  String get tallyFieldNameHint;

  /// No description provided for @tallyFieldNameMissing.
  ///
  /// In en, this message translates to:
  /// **'Give the field a name.'**
  String get tallyFieldNameMissing;

  /// No description provided for @tallyUnit.
  ///
  /// In en, this message translates to:
  /// **'Unit'**
  String get tallyUnit;

  /// The unit option that takes a unit as typed, such as pages or times.
  ///
  /// In en, this message translates to:
  /// **'Another unit'**
  String get tallyUnitTyped;

  /// No description provided for @tallyUnitFixed.
  ///
  /// In en, this message translates to:
  /// **'Entries hold values for this field, so its kind of unit stays.'**
  String get tallyUnitFixed;

  /// Hint in the one field a Tally field's unit is typed into; suggestions of known units show under it as chips.
  ///
  /// In en, this message translates to:
  /// **'e.g. kg, min, pages'**
  String get tallyUnitHint;

  /// No description provided for @tallyUnitHelper.
  ///
  /// In en, this message translates to:
  /// **'Tap a suggestion for a known unit; anything else stays as typed.'**
  String get tallyUnitHelper;

  /// Not shown: the names, separated by commas, that a typed unit is matched against to suggest this known unit (ADR 0028). Every language's names are matched in every language. The unitNames keys name kg, g, km, m, cm, km/h, °C, °, h, min, s and, in imperial, lb, oz, mi, ft, in, mph, °F.
  ///
  /// In en, this message translates to:
  /// **'kilogram, kilograms, kilogramme, kilo, kilos'**
  String get unitNamesKg;

  /// No description provided for @unitNamesG.
  ///
  /// In en, this message translates to:
  /// **'gram, grams, gramme'**
  String get unitNamesG;

  /// No description provided for @unitNamesKm.
  ///
  /// In en, this message translates to:
  /// **'kilometre, kilometres, kilometer, kilometers'**
  String get unitNamesKm;

  /// No description provided for @unitNamesM.
  ///
  /// In en, this message translates to:
  /// **'metre, metres, meter, meters'**
  String get unitNamesM;

  /// No description provided for @unitNamesCm.
  ///
  /// In en, this message translates to:
  /// **'centimetre, centimetres, centimeter, centimeters'**
  String get unitNamesCm;

  /// No description provided for @unitNamesKmh.
  ///
  /// In en, this message translates to:
  /// **'kilometres per hour, kilometers per hour, kmh, kph'**
  String get unitNamesKmh;

  /// No description provided for @unitNamesCelsius.
  ///
  /// In en, this message translates to:
  /// **'degrees Celsius, Celsius'**
  String get unitNamesCelsius;

  /// No description provided for @unitNamesDegree.
  ///
  /// In en, this message translates to:
  /// **'degree, degrees'**
  String get unitNamesDegree;

  /// No description provided for @unitNamesHour.
  ///
  /// In en, this message translates to:
  /// **'hour, hours, hr'**
  String get unitNamesHour;

  /// No description provided for @unitNamesMinute.
  ///
  /// In en, this message translates to:
  /// **'minute, minutes'**
  String get unitNamesMinute;

  /// No description provided for @unitNamesSecond.
  ///
  /// In en, this message translates to:
  /// **'second, seconds, sec'**
  String get unitNamesSecond;

  /// No description provided for @unitNamesPound.
  ///
  /// In en, this message translates to:
  /// **'pound, pounds, lbs'**
  String get unitNamesPound;

  /// No description provided for @unitNamesOunce.
  ///
  /// In en, this message translates to:
  /// **'ounce, ounces'**
  String get unitNamesOunce;

  /// No description provided for @unitNamesMile.
  ///
  /// In en, this message translates to:
  /// **'mile, miles'**
  String get unitNamesMile;

  /// No description provided for @unitNamesFoot.
  ///
  /// In en, this message translates to:
  /// **'foot, feet'**
  String get unitNamesFoot;

  /// No description provided for @unitNamesInch.
  ///
  /// In en, this message translates to:
  /// **'inch, inches'**
  String get unitNamesInch;

  /// No description provided for @unitNamesMph.
  ///
  /// In en, this message translates to:
  /// **'miles per hour'**
  String get unitNamesMph;

  /// No description provided for @unitNamesFahrenheit.
  ///
  /// In en, this message translates to:
  /// **'degrees Fahrenheit, Fahrenheit'**
  String get unitNamesFahrenheit;

  /// No description provided for @unitKindMass.
  ///
  /// In en, this message translates to:
  /// **'Mass'**
  String get unitKindMass;

  /// No description provided for @unitKindDistance.
  ///
  /// In en, this message translates to:
  /// **'Distance'**
  String get unitKindDistance;

  /// No description provided for @unitKindSpeed.
  ///
  /// In en, this message translates to:
  /// **'Speed'**
  String get unitKindSpeed;

  /// No description provided for @unitKindTemperature.
  ///
  /// In en, this message translates to:
  /// **'Temperature'**
  String get unitKindTemperature;

  /// No description provided for @unitKindAngle.
  ///
  /// In en, this message translates to:
  /// **'Angle'**
  String get unitKindAngle;

  /// No description provided for @unitKindTime.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get unitKindTime;

  /// No description provided for @tallyTarget.
  ///
  /// In en, this message translates to:
  /// **'Target (optional)'**
  String get tallyTarget;

  /// No description provided for @tallyTargetHint.
  ///
  /// In en, this message translates to:
  /// **'Per bar of the chart, prefilled in every new entry'**
  String get tallyTargetHint;

  /// No description provided for @tallyNotANumber.
  ///
  /// In en, this message translates to:
  /// **'Not a number. Type it like 12, 2.5 or 1:30.'**
  String get tallyNotANumber;

  /// No description provided for @tallyRule.
  ///
  /// In en, this message translates to:
  /// **'Several sets or entries in a bar count'**
  String get tallyRule;

  /// No description provided for @tallyRuleSum.
  ///
  /// In en, this message translates to:
  /// **'Their sum'**
  String get tallyRuleSum;

  /// No description provided for @tallyRuleMax.
  ///
  /// In en, this message translates to:
  /// **'The largest'**
  String get tallyRuleMax;

  /// No description provided for @tallyHideField.
  ///
  /// In en, this message translates to:
  /// **'Hide field'**
  String get tallyHideField;

  /// No description provided for @tallyHideFieldDetail.
  ///
  /// In en, this message translates to:
  /// **'Its values stay stored and return when it is shown again.'**
  String get tallyHideFieldDetail;

  /// No description provided for @tallyShowField.
  ///
  /// In en, this message translates to:
  /// **'Show field again'**
  String get tallyShowField;

  /// No description provided for @tallyFieldHidden.
  ///
  /// In en, this message translates to:
  /// **'Hidden'**
  String get tallyFieldHidden;

  /// No description provided for @tallyAddField.
  ///
  /// In en, this message translates to:
  /// **'Add field'**
  String get tallyAddField;

  /// No description provided for @tallyFieldsMissing.
  ///
  /// In en, this message translates to:
  /// **'Give at least one field a name.'**
  String get tallyFieldsMissing;

  /// Value of a field's rule badge on the New Tally page, after the sign Σ.
  ///
  /// In en, this message translates to:
  /// **'Sum'**
  String get tallyRuleSumShort;

  /// No description provided for @tallyRuleMaxShort.
  ///
  /// In en, this message translates to:
  /// **'Largest'**
  String get tallyRuleMaxShort;

  /// No description provided for @tallyNoUnit.
  ///
  /// In en, this message translates to:
  /// **'No unit'**
  String get tallyNoUnit;

  /// No description provided for @tallyTargetBadge.
  ///
  /// In en, this message translates to:
  /// **'Target'**
  String get tallyTargetBadge;

  /// No description provided for @tallyNoTarget.
  ///
  /// In en, this message translates to:
  /// **'No target'**
  String get tallyNoTarget;

  /// Whether a Tally counts in sets (#264), as the setting an older app switches, named in the AI review and on a field that counted sets as a multiplier did (CONTEXT.md: Set).
  ///
  /// In en, this message translates to:
  /// **'Counts in sets'**
  String get tallyCountsInSets;

  /// A Tally's setting (obf-1159), a badge in its setup: how many sets a new entry starts with, 1 for none, each a row across the Tally's number fields (CONTEXT.md: Set).
  ///
  /// In en, this message translates to:
  /// **'Sets'**
  String get tallySets;

  /// No description provided for @tallySetsDetail.
  ///
  /// In en, this message translates to:
  /// **'How many sets a new entry starts with, 1 for none. Each set repeats the fields, such as 60 kg × 10 three times, and Add set adds more. Each field totals the sets of an entry by its rule: reps by their sum, a weight by the largest.'**
  String get tallySetsDetail;

  /// After a Tally's targets (obf-1159), its number of sets while above 1, such as Bench 10 ×3.
  ///
  /// In en, this message translates to:
  /// **'×{count}'**
  String tallySetsTimes(int count);

  /// Under an entry with fewer sets than its Tally's number of sets (obf-1159), such as 2/3 sets.
  ///
  /// In en, this message translates to:
  /// **'{held}/{target} sets'**
  String tallyEntrySets(int held, int target);

  /// The button under the sets of a Tally entry (#264): adds a set that starts with the values of the set before.
  ///
  /// In en, this message translates to:
  /// **'Add set'**
  String get tallyAddSet;

  /// The heading of one set of a Tally entry (#264).
  ///
  /// In en, this message translates to:
  /// **'Set {number}'**
  String tallySet(int number);

  /// No description provided for @tallyRemoveSet.
  ///
  /// In en, this message translates to:
  /// **'Remove set {number}'**
  String tallyRemoveSet(int number);

  /// No description provided for @tallyFieldKind.
  ///
  /// In en, this message translates to:
  /// **'Kind of field'**
  String get tallyFieldKind;

  /// No description provided for @tallyFieldKindNumber.
  ///
  /// In en, this message translates to:
  /// **'Number'**
  String get tallyFieldKindNumber;

  /// A Tally field that is a box in each entry, a tick counting as 1 (#264, CONTEXT.md: Check field).
  ///
  /// In en, this message translates to:
  /// **'Check field'**
  String get tallyFieldKindCheck;

  /// No description provided for @tallyFieldKindCheckDetail.
  ///
  /// In en, this message translates to:
  /// **'A box in each entry. A tick counts as 1, so a bar shows how often it was done. Its kind stays once it is added.'**
  String get tallyFieldKindCheckDetail;

  /// Badge of a Tally field that multiplied another field before sets replaced multipliers (#264): its value in older entries is their number of sets.
  ///
  /// In en, this message translates to:
  /// **'Counts the sets of older entries'**
  String get tallySetCounter;

  /// No description provided for @tallyBarHint.
  ///
  /// In en, this message translates to:
  /// **'The target counts per bar.'**
  String get tallyBarHint;

  /// No description provided for @tallyFields.
  ///
  /// In en, this message translates to:
  /// **'Fields'**
  String get tallyFields;

  /// No description provided for @tallyNewEntry.
  ///
  /// In en, this message translates to:
  /// **'New entry'**
  String get tallyNewEntry;

  /// No description provided for @tallyEntry.
  ///
  /// In en, this message translates to:
  /// **'Entry'**
  String get tallyEntry;

  /// No description provided for @tallyEntryDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get tallyEntryDate;

  /// No description provided for @tallyEntryLine.
  ///
  /// In en, this message translates to:
  /// **'Line of text'**
  String get tallyEntryLine;

  /// No description provided for @tallyEntryEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter a value or a line of text.'**
  String get tallyEntryEmpty;

  /// No description provided for @tallyPeriod.
  ///
  /// In en, this message translates to:
  /// **'One bar per'**
  String get tallyPeriod;

  /// No description provided for @tallyPeriodDay.
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get tallyPeriodDay;

  /// No description provided for @tallyPeriodWeek.
  ///
  /// In en, this message translates to:
  /// **'Week'**
  String get tallyPeriodWeek;

  /// No description provided for @tallyPeriodMonth.
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get tallyPeriodMonth;

  /// No description provided for @tallyPeriodYear.
  ///
  /// In en, this message translates to:
  /// **'Year'**
  String get tallyPeriodYear;

  /// No description provided for @tallyShowEntries.
  ///
  /// In en, this message translates to:
  /// **'Show entries'**
  String get tallyShowEntries;

  /// No description provided for @tallyEntriesMine.
  ///
  /// In en, this message translates to:
  /// **'Mine'**
  String get tallyEntriesMine;

  /// No description provided for @tallyEntriesEveryone.
  ///
  /// In en, this message translates to:
  /// **'Everyone\'s'**
  String get tallyEntriesEveryone;

  /// No description provided for @tallyEntries.
  ///
  /// In en, this message translates to:
  /// **'Entries'**
  String get tallyEntries;

  /// No description provided for @tallyNoEntries.
  ///
  /// In en, this message translates to:
  /// **'No entries yet.'**
  String get tallyNoEntries;

  /// No description provided for @tallyChartEmpty.
  ///
  /// In en, this message translates to:
  /// **'No values yet.'**
  String get tallyChartEmpty;

  /// No description provided for @tallyChartRange.
  ///
  /// In en, this message translates to:
  /// **'{from} to {to}'**
  String tallyChartRange(String from, String to);

  /// No description provided for @tallyChartHighest.
  ///
  /// In en, this message translates to:
  /// **'Highest bar: {value}'**
  String tallyChartHighest(String value);

  /// No description provided for @tallyChartLabel.
  ///
  /// In en, this message translates to:
  /// **'Chart of {field}, {bars} bars'**
  String tallyChartLabel(String field, int bars);

  /// The detailed view of a Tally's card (#190): the older entries folded under the latest five, how many; a tap shows or hides them.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 older entry} other{{count} older entries}}'**
  String tallyOlderEntries(int count);

  /// No description provided for @tallyRemovedEntries.
  ///
  /// In en, this message translates to:
  /// **'Removed entries'**
  String get tallyRemovedEntries;

  /// No description provided for @deleteEntryQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete this entry? It can be restored under \"Removed entries\".'**
  String get deleteEntryQuestion;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @settingsUnits.
  ///
  /// In en, this message translates to:
  /// **'Units'**
  String get settingsUnits;

  /// No description provided for @settingsUnitsDetail.
  ///
  /// In en, this message translates to:
  /// **'How Tallies show known units. Values are stored in metric either way.'**
  String get settingsUnitsDetail;

  /// No description provided for @unitSystemRegion.
  ///
  /// In en, this message translates to:
  /// **'As the phone\'s region: {system}'**
  String unitSystemRegion(String system);

  /// No description provided for @unitSystemMetric.
  ///
  /// In en, this message translates to:
  /// **'Metric (kg, km, °C)'**
  String get unitSystemMetric;

  /// No description provided for @unitSystemImperial.
  ///
  /// In en, this message translates to:
  /// **'Imperial (lb, mi, °F)'**
  String get unitSystemImperial;

  /// Fills unitSystemRegion.
  ///
  /// In en, this message translates to:
  /// **'metric'**
  String get unitSystemMetricName;

  /// No description provided for @unitSystemImperialName.
  ///
  /// In en, this message translates to:
  /// **'imperial'**
  String get unitSystemImperialName;

  /// A Note that picks Tallies from its pool for each Occurrence of its Routines (CONTEXT.md: Session); also the kind's name in the kind badge (#191).
  ///
  /// In en, this message translates to:
  /// **'Session'**
  String get session;

  /// No description provided for @newSession.
  ///
  /// In en, this message translates to:
  /// **'New Session'**
  String get newSession;

  /// The Tallies a Session picks from (CONTEXT.md: Session).
  ///
  /// In en, this message translates to:
  /// **'Pool'**
  String get sessionPool;

  /// No description provided for @sessionPoolExplain.
  ///
  /// In en, this message translates to:
  /// **'The Tallies it picks from.'**
  String get sessionPoolExplain;

  /// No description provided for @sessionPoolOrder.
  ///
  /// In en, this message translates to:
  /// **'Rolling goes through them from the top; drag a handle to change the order.'**
  String get sessionPoolOrder;

  /// No description provided for @sessionPoolNone.
  ///
  /// In en, this message translates to:
  /// **'No Tallies yet. \"Make it a Tally\" in a Note\'s ⋮ makes one.'**
  String get sessionPoolNone;

  /// No description provided for @sessionPoolMissing.
  ///
  /// In en, this message translates to:
  /// **'Choose at least one Tally.'**
  String get sessionPoolMissing;

  /// Under a Session's pool filtered by tags (#220): how many ticked Tallies the filter hides; they stay ticked.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 more ticked, hidden by the filter} other{{count} more ticked, hidden by the filter}}'**
  String sessionPoolHidden(int count);

  /// No description provided for @sessionSchedule.
  ///
  /// In en, this message translates to:
  /// **'Schedule'**
  String get sessionSchedule;

  /// The drag handle of a Tally in a Session's pool.
  ///
  /// In en, this message translates to:
  /// **'Move {name}'**
  String sessionMove(String name);

  /// No description provided for @sessionCount.
  ///
  /// In en, this message translates to:
  /// **'How many it picks each time'**
  String get sessionCount;

  /// No description provided for @sessionWeekdayCounts.
  ///
  /// In en, this message translates to:
  /// **'Count per weekday'**
  String get sessionWeekdayCounts;

  /// No description provided for @sessionWeekdayCountsSummary.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Every day the same} =1{1 weekday with its own count} other{{count} weekdays with their own count}}'**
  String sessionWeekdayCountsSummary(int count);

  /// No description provided for @sessionWeekdayCountsExplain.
  ///
  /// In en, this message translates to:
  /// **'A weekday without its own count picks as many as every day.'**
  String get sessionWeekdayCountsExplain;

  /// No description provided for @sessionWeekdayCountHint.
  ///
  /// In en, this message translates to:
  /// **'As every day'**
  String get sessionWeekdayCountHint;

  /// No description provided for @sessionRule.
  ///
  /// In en, this message translates to:
  /// **'How it picks'**
  String get sessionRule;

  /// No description provided for @sessionRuleRandom.
  ///
  /// In en, this message translates to:
  /// **'Random'**
  String get sessionRuleRandom;

  /// No description provided for @sessionRuleRandomDetail.
  ///
  /// In en, this message translates to:
  /// **'A new random pick each time.'**
  String get sessionRuleRandomDetail;

  /// No description provided for @sessionRuleRolling.
  ///
  /// In en, this message translates to:
  /// **'Rolling'**
  String get sessionRuleRolling;

  /// No description provided for @sessionRuleRollingDetail.
  ///
  /// In en, this message translates to:
  /// **'Through the pool in its order, continuing where it stopped.'**
  String get sessionRuleRollingDetail;

  /// No description provided for @sessionRuleLeast.
  ///
  /// In en, this message translates to:
  /// **'Least selected'**
  String get sessionRuleLeast;

  /// No description provided for @sessionRuleLeastDetail.
  ///
  /// In en, this message translates to:
  /// **'The Tallies with the fewest entries first.'**
  String get sessionRuleLeastDetail;

  /// Swaps a Tally a Session picked on the Agenda for the next by its rule.
  ///
  /// In en, this message translates to:
  /// **'Another one'**
  String get sessionAnother;

  /// A Session's row on a later day of the Agenda.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Picks 1 Tally} other{Picks {count} Tallies}}'**
  String sessionPicks(int count);

  /// No description provided for @sessionNothingToPick.
  ///
  /// In en, this message translates to:
  /// **'None of its Tallies is left to pick.'**
  String get sessionNothingToPick;

  /// A Tally a Session picked from a locked Area set to Masked, on the Agenda.
  ///
  /// In en, this message translates to:
  /// **'Private Tally'**
  String get maskedTally;

  /// On a capture screen: the Area or Topic picked for the Note, saved with it.
  ///
  /// In en, this message translates to:
  /// **'→ {place}'**
  String captureChoicePlace(String place);

  /// On a capture screen: a Routine set up for the Note, saved with it.
  ///
  /// In en, this message translates to:
  /// **'Routine: {schedule}'**
  String captureChoiceRoutine(String schedule);

  /// No description provided for @captureChoiceReminder.
  ///
  /// In en, this message translates to:
  /// **'Reminder: {schedule}'**
  String captureChoiceReminder(String schedule);

  /// No description provided for @captureChoiceSession.
  ///
  /// In en, this message translates to:
  /// **'Session: {schedule}'**
  String captureChoiceSession(String schedule);

  /// On a capture screen: the first field of the Tally the Note becomes.
  ///
  /// In en, this message translates to:
  /// **'Tally: {field}'**
  String captureChoiceTally(String field);

  /// In the ⋮ of a capture screen, and the title of the page it opens: makes each line of the Note being captured a Line of a Shopping List picked there, and keeps no Note (CONTEXT.md: Shopping List, Line).
  ///
  /// In en, this message translates to:
  /// **'Add to a Shopping List'**
  String get addToShoppingList;

  /// In the ⋮ of a capture screen while there is one Shopping List to add to, by its title: makes each line of the Note being captured a Line of it at once, with no page to pick from (CONTEXT.md: Shopping List, Line).
  ///
  /// In en, this message translates to:
  /// **'Add to {list}'**
  String addToNamedShoppingList(String list);

  /// On a capture screen: the Shopping List the lines being captured go into, by its title.
  ///
  /// In en, this message translates to:
  /// **'Shopping List: {list}'**
  String captureChoiceShopping(String list);

  /// Announcement after a capture sorted into a Shopping List that was deleted or changed meanwhile: the Note stays.
  ///
  /// In en, this message translates to:
  /// **'Kept as a Note: that Shopping List can no longer be added to.'**
  String get captureShoppingGone;

  /// Title of the dialog behind captureShoppingGone.
  ///
  /// In en, this message translates to:
  /// **'Not added to the Shopping List'**
  String get captureShoppingNotAddedTitle;

  /// Cause in the dialog behind captureShoppingGone.
  ///
  /// In en, this message translates to:
  /// **'The Shopping List was deleted or made a plain Note meanwhile, here or on another Device.'**
  String get captureShoppingGoneCause;

  /// Fix in the dialog behind captureShoppingGone: nothing is lost.
  ///
  /// In en, this message translates to:
  /// **'The Note keeps all of it: add its lines to a Shopping List by hand.'**
  String get captureShoppingKeptFix;

  /// In the Routine editor opened from a capture screen, for a Note without text yet.
  ///
  /// In en, this message translates to:
  /// **'The Note being captured'**
  String get noteBeingCaptured;

  /// Bar button of a Note list that shows every card in its compact view (#189).
  ///
  /// In en, this message translates to:
  /// **'Show compact views'**
  String get showNotesCompact;

  /// Bar button of a Note list that shows every card in its detailed view (#189).
  ///
  /// In en, this message translates to:
  /// **'Show detailed views'**
  String get showNotesFull;

  /// Section title in Settings for how text is typed.
  ///
  /// In en, this message translates to:
  /// **'Typing'**
  String get settingsTyping;

  /// Switch in Settings for the two-row text editor of the Note editor and Amend.
  ///
  /// In en, this message translates to:
  /// **'Type in two rows'**
  String get twoRowEditor;

  /// No description provided for @twoRowEditorDetail.
  ///
  /// In en, this message translates to:
  /// **'In the Note editor and when adding to a Note, a line above the keyboard shows the text around the cursor, with buttons that move it one character.'**
  String get twoRowEditorDetail;

  /// Screen reader label of the left button of the line above the keyboard.
  ///
  /// In en, this message translates to:
  /// **'Cursor back one character'**
  String get cursorBack;

  /// No description provided for @cursorForward.
  ///
  /// In en, this message translates to:
  /// **'Cursor forward one character'**
  String get cursorForward;

  /// Screen reader label of the left button while selecting.
  ///
  /// In en, this message translates to:
  /// **'Selection end back one character'**
  String get selectionBack;

  /// No description provided for @selectionForward.
  ///
  /// In en, this message translates to:
  /// **'Selection end forward one character'**
  String get selectionForward;

  /// Screen reader label of the line above the keyboard.
  ///
  /// In en, this message translates to:
  /// **'Text around the cursor'**
  String get cursorLine;

  /// Screen reader hint of the long press on the line above the keyboard.
  ///
  /// In en, this message translates to:
  /// **'start selecting'**
  String get cursorLineSelect;

  /// No description provided for @cursorLineStopSelecting.
  ///
  /// In en, this message translates to:
  /// **'stop selecting'**
  String get cursorLineStopSelecting;

  /// Spoken when the cursor passes a space.
  ///
  /// In en, this message translates to:
  /// **'Space'**
  String get cursorSpace;

  /// Spoken when the cursor passes a line break.
  ///
  /// In en, this message translates to:
  /// **'New line'**
  String get cursorNewLine;

  /// Announced when no Profile card can be made yet; the tap opens the dialog with the cause and the fix.
  ///
  /// In en, this message translates to:
  /// **'Your Profile card could not be made.'**
  String get profileCardNotMade;

  /// Title of the dialog behind 'profileCardNotMade'.
  ///
  /// In en, this message translates to:
  /// **'No Profile card yet'**
  String get profileCardNotMadeTitle;

  /// The cause in the dialog behind 'profileCardNotMade'.
  ///
  /// In en, this message translates to:
  /// **'This Device joins your Profile only once it has synced with another of your Devices.'**
  String get profileCardNotYetCause;

  /// Announced when no app takes the shared Profile card; the tap opens the dialog with the cause and the fix.
  ///
  /// In en, this message translates to:
  /// **'Your Profile card was not sent.'**
  String get profileCardNotSent;

  /// Title of the dialog behind 'profileCardNotSent'.
  ///
  /// In en, this message translates to:
  /// **'Profile card not sent'**
  String get profileCardNotSentTitle;

  /// The cause in the dialog behind 'profileCardNotSent': the card file could not be written before sharing.
  ///
  /// In en, this message translates to:
  /// **'The file for your Profile card could not be written.'**
  String get profileCardNotWrittenCause;

  /// The fix in the dialog behind 'profileCardNotSent'.
  ///
  /// In en, this message translates to:
  /// **'Use Exchange in person with someone next to you instead, or install a messenger and send it again.'**
  String get profileCardNoAppFix;

  /// Announced when an opened Profile card added nobody to People; the tap opens the dialog with the cause and the fix.
  ///
  /// In en, this message translates to:
  /// **'Nobody was added from the card.'**
  String get cardNotAdded;

  /// Title of the dialog behind 'cardNotAdded'.
  ///
  /// In en, this message translates to:
  /// **'Nobody added'**
  String get cardNotAddedTitle;

  /// The fix in the dialog when the user opened their own Profile card.
  ///
  /// In en, this message translates to:
  /// **'To add someone, open their card, not yours.'**
  String get cardOwnFix;

  /// The fix in the dialog when a card names a person in People but was not made by them.
  ///
  /// In en, this message translates to:
  /// **'Ask the person for their card again, in person if you can.'**
  String get cardRefusedFix;

  /// The cause in the dialog when an opened text is no Profile card.
  ///
  /// In en, this message translates to:
  /// **'This is not a Profile card, or it was changed on the way.'**
  String get cardUnreadableCause;

  /// The fix in the dialog when an opened file or text is no Profile card.
  ///
  /// In en, this message translates to:
  /// **'Ask the person to send their Profile again.'**
  String get cardAskAgainFix;

  /// Announced when no QR code is found in a photo or picture; the tap opens the dialog with the cause and the fix.
  ///
  /// In en, this message translates to:
  /// **'The picture could not be read.'**
  String get cardNotRead;

  /// Title of the dialog behind 'cardNotRead'.
  ///
  /// In en, this message translates to:
  /// **'No QR code found'**
  String get cardNotReadTitle;

  /// The fix in the dialog behind 'cardNotRead'.
  ///
  /// In en, this message translates to:
  /// **'Try a picture taken a little closer, or ask the person to send their Profile.'**
  String get cardNoQrFix;

  /// On Exchange in person, under the own Profile's QR code for an exchange of Profiles nearby (obf-1332, obf-1331).
  ///
  /// In en, this message translates to:
  /// **'Whoever scans first starts it: the other person scans this QR under Exchange in person, or you scan theirs. Both Profiles go both ways at once, pictures included, and the one who scans takes the other as verified.'**
  String get profileExchangeHint;

  /// Under the own Profile's QR code: an exchange of Profiles runs over the local network.
  ///
  /// In en, this message translates to:
  /// **'Both Devices need the same network, such as the same Wi-Fi.'**
  String get profileExchangeNetwork;

  /// Announced when the page of the own Profile's QR code could not listen on the local network.
  ///
  /// In en, this message translates to:
  /// **'Your Profile\'s code cannot be shown now.'**
  String get profileExchangeNotListening;

  /// On Exchange in person while the Profiles are exchanged with the phone whose code was scanned.
  ///
  /// In en, this message translates to:
  /// **'Exchanging Profiles…'**
  String get profileExchanging;

  /// Announced when an exchange of Profiles nearby added the other person and the own Profile reached them.
  ///
  /// In en, this message translates to:
  /// **'The other person has your Profile now too.'**
  String get profileExchangeSent;

  /// Announced when an exchange of Profiles nearby added the other person but the own Profile did not reach them.
  ///
  /// In en, this message translates to:
  /// **'Your Profile did not reach the other person.'**
  String get profileExchangeNotSent;

  /// Announced when an exchange of Profiles nearby added nobody.
  ///
  /// In en, this message translates to:
  /// **'The Profiles were not exchanged.'**
  String get profileExchangeFailed;

  /// Title of the dialog behind 'profileExchangeFailed'.
  ///
  /// In en, this message translates to:
  /// **'Profiles not exchanged'**
  String get profileExchangeFailedTitle;

  /// The cause in the dialog behind 'profileExchangeFailed': no address of the scanned code answered.
  ///
  /// In en, this message translates to:
  /// **'The other Device could not be reached.'**
  String get profileExchangeNotConnected;

  /// The cause in the dialog behind 'profileExchangeFailed': the connection ended before the other Profile came.
  ///
  /// In en, this message translates to:
  /// **'The other Device\'s Profile did not come.'**
  String get profileExchangeNothingCame;

  /// The fix in the dialog behind 'profileExchangeFailed' when the other Device was not reached.
  ///
  /// In en, this message translates to:
  /// **'Put both Devices on the same network, then scan the code again.'**
  String get profileExchangeNetworkFix;

  /// The cause in the dialog behind 'profileExchangeFailed': the code or the connection is one of the user's own Devices.
  ///
  /// In en, this message translates to:
  /// **'The other side is one of your own Devices.'**
  String get profileExchangeOwn;

  /// The fix in the dialog behind 'profileExchangeFailed' for one of the user's own Devices.
  ///
  /// In en, this message translates to:
  /// **'Exchange with the other person\'s Device instead.'**
  String get profileExchangeOwnFix;

  /// The cause in the dialog behind 'profileExchangeFailed': the scanned QR code is neither a Profile card nor a code to exchange Profiles.
  ///
  /// In en, this message translates to:
  /// **'This QR code holds no Profile, or it was changed on the way.'**
  String get profileExchangeNoCode;

  /// The fix in the dialog behind 'profileExchangeFailed' for a QR code that holds no Profile.
  ///
  /// In en, this message translates to:
  /// **'Scan the QR code under Exchange in person on the other person\'s phone.'**
  String get profileExchangeNoCodeFix;

  /// The fix in a failure dialog when something comes from a person the user blocked.
  ///
  /// In en, this message translates to:
  /// **'To take what they send, unblock them on their Profile under People, then ask them to send it again.'**
  String get blockedFix;

  /// Announced when sharing an Area in person finished; the tap shows with whom.
  ///
  /// In en, this message translates to:
  /// **'Sharing finished.'**
  String get hostShareDone;

  /// Announced when a sync in person finished; the tap shows with which Device and how much came in.
  ///
  /// In en, this message translates to:
  /// **'Sync finished.'**
  String get hostSyncDone;

  /// Announced when a sync in person refused changes; the tap opens the dialog with the count, cause and fix. The count only picks the grammar and is never shown.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{A change was refused.} other{Changes were refused.}}'**
  String hostRefused(int count);

  /// Title of the dialog behind 'hostRefused'.
  ///
  /// In en, this message translates to:
  /// **'Changes refused'**
  String get hostRefusedTitle;

  /// The fix in the dialog behind 'hostRefused'.
  ///
  /// In en, this message translates to:
  /// **'Nothing of them was kept; the rest came in. If it happens again, report it.'**
  String get hostRefusedFix;

  /// Announced when a sync in person found Conflicts; the tap opens them. The count only picks the grammar and is never shown.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Something was changed on both Devices. Tap to pick which version stays.} other{Some things were changed on both Devices. Tap to pick which versions stay.}}'**
  String hostConflicts(int count);

  /// Announced when a shared Area is refused; the tap opens the dialog with the cause and the fix.
  ///
  /// In en, this message translates to:
  /// **'The shared Area was not taken.'**
  String get areaOfferNotTaken;

  /// Title of the dialog behind 'areaOfferNotTaken'.
  ///
  /// In en, this message translates to:
  /// **'Shared Area not taken'**
  String get areaOfferNotTakenTitle;

  /// The fix in the dialog when a shared Area is meant for someone else or cannot be read.
  ///
  /// In en, this message translates to:
  /// **'Ask the sender to share it again with you.'**
  String get areaOfferAskAgainFix;

  /// The fix in the dialog when a shared Area is the user's own already.
  ///
  /// In en, this message translates to:
  /// **'It is among your Areas already; nothing needs doing.'**
  String get areaOfferOwnFix;

  /// Announced when a Sent Item is refused; the tap opens the dialog with the cause and the fix.
  ///
  /// In en, this message translates to:
  /// **'The file was not taken.'**
  String get sentItemNotTaken;

  /// Title of the dialog behind 'sentItemNotTaken'.
  ///
  /// In en, this message translates to:
  /// **'File not taken'**
  String get sentItemNotTakenTitle;

  /// The fix in the dialog when a Sent Item cannot be read, is for someone else or is not signed by its sender.
  ///
  /// In en, this message translates to:
  /// **'Ask the sender to send it again.'**
  String get sentItemAskAgainFix;

  /// Title of the dialog behind 'shareAfarFailed'.
  ///
  /// In en, this message translates to:
  /// **'Area not shared'**
  String get shareAfarFailedTitle;

  /// The cause in the dialog behind 'shareAfarFailed' when writing the file failed.
  ///
  /// In en, this message translates to:
  /// **'The file for the shared Area could not be written.'**
  String get shareAfarFailedCause;

  /// The fix in the dialog behind 'shareAfarFailed' when writing the file failed.
  ///
  /// In en, this message translates to:
  /// **'Nothing was lost; try again.'**
  String get shareAfarFailedFix;

  /// The fix in the dialog behind 'shareAfarFailed' when no app takes the file.
  ///
  /// In en, this message translates to:
  /// **'Install a messenger, or choose a shared folder, then share again.'**
  String get shareAfarNoAppFix;

  /// Announced when no app takes the calendar file of Routines; the tap opens the dialog with the cause and the fix.
  ///
  /// In en, this message translates to:
  /// **'The calendar file was not shared.'**
  String get calendarFileNotShared;

  /// Title of the dialog behind 'calendarFileNotShared'.
  ///
  /// In en, this message translates to:
  /// **'Calendar file not shared'**
  String get calendarFileNotSharedTitle;

  /// The fix in the dialog behind 'calendarFileNotShared'.
  ///
  /// In en, this message translates to:
  /// **'Install a calendar app that opens .ics files, then try again.'**
  String get calendarFileFix;

  /// Announced when the calendar's appointments cannot be turned on for the Agenda; the tap opens the dialog with the cause and the fix.
  ///
  /// In en, this message translates to:
  /// **'The calendar cannot be shown on the Agenda.'**
  String get agendaCalendarFailed;

  /// Title of the dialog behind 'agendaCalendarFailed'.
  ///
  /// In en, this message translates to:
  /// **'Calendar not shown'**
  String get agendaCalendarFailedTitle;

  /// The cause in the dialog behind 'agendaCalendarFailed' when reading the calendar is not allowed.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix may not read your calendar.'**
  String get agendaCalendarNotAllowedCause;

  /// The fix in the dialog behind 'agendaCalendarFailed' when reading the calendar is not allowed.
  ///
  /// In en, this message translates to:
  /// **'You can allow it in the system settings, then turn this on again.'**
  String get agendaCalendarAllowFix;

  /// The fix in the dialog behind 'agendaCalendarFailed' when the phone has no calendar.
  ///
  /// In en, this message translates to:
  /// **'Add a calendar account in the phone\'s settings, then turn this on again.'**
  String get agendaCalendarAddFix;

  /// A fix in a failure dialog when nothing was lost and trying again may work.
  ///
  /// In en, this message translates to:
  /// **'Nothing was lost; try again.'**
  String get nothingLostFix;

  /// Announced when no code was found in a photo taken to read one; the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The photo could not be read.'**
  String get codeNotRead;

  /// Title of the dialog behind 'codeNotRead'.
  ///
  /// In en, this message translates to:
  /// **'No code found'**
  String get codeNotReadTitle;

  /// The fix in the dialog behind 'codeNotRead' for a pair code.
  ///
  /// In en, this message translates to:
  /// **'Try again a little closer, or type the code.'**
  String get syncNoCodeFix;

  /// The fix in the dialog behind 'codeNotRead' for a recovery key.
  ///
  /// In en, this message translates to:
  /// **'Try again a little closer, or type the key.'**
  String get restoreNoCodeFix;

  /// Announced when a sync in person failed; the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The sync did not go through.'**
  String get syncNotDone;

  /// Title of the dialog behind 'syncNotDone'.
  ///
  /// In en, this message translates to:
  /// **'Sync failed'**
  String get syncNotDoneTitle;

  /// Why a sync failed: the code names an address outside the local network.
  ///
  /// In en, this message translates to:
  /// **'This code points outside your home network.'**
  String get syncNotPrivateCause;

  /// The fix for 'syncNotPrivateCause'.
  ///
  /// In en, this message translates to:
  /// **'Only Devices on the same network can sync: connect both to the same Wi-Fi, then try again.'**
  String get syncNotPrivateFix;

  /// Why a sync failed: the other Device did not answer.
  ///
  /// In en, this message translates to:
  /// **'The other Device did not answer.'**
  String get syncUnreachableCause;

  /// The fix for 'syncUnreachableCause'.
  ///
  /// In en, this message translates to:
  /// **'Check that it still shows the code and that both are on the same Wi-Fi, then try again.'**
  String get syncUnreachableFix;

  /// The fix when the code belongs to another Device.
  ///
  /// In en, this message translates to:
  /// **'Scan or type the code the other Device shows now.'**
  String get syncWrongHostFix;

  /// Why a sync failed: the PIN in the code is wrong.
  ///
  /// In en, this message translates to:
  /// **'The PIN does not match.'**
  String get syncWrongPinCause;

  /// The fix for 'syncWrongPinCause'.
  ///
  /// In en, this message translates to:
  /// **'Type the code again.'**
  String get syncWrongPinFix;

  /// Why a sync failed: too many wrong PINs.
  ///
  /// In en, this message translates to:
  /// **'There were too many wrong tries.'**
  String get syncLockedCause;

  /// The fix for 'syncLockedCause'.
  ///
  /// In en, this message translates to:
  /// **'Show a new code on the other Device, then try again.'**
  String get syncLockedFix;

  /// The fix when the other Device said no.
  ///
  /// In en, this message translates to:
  /// **'Try again, and say yes on the other Device when it asks.'**
  String get syncDeclinedFix;

  /// Why a sync failed: anything else on the way.
  ///
  /// In en, this message translates to:
  /// **'The connection broke off before the sync finished.'**
  String get syncBrokeOffCause;

  /// At the top, and under the code field on the desktop, once a joined sync broke off three times in a row (obf-1170); followed by syncStoppedFix.
  ///
  /// In en, this message translates to:
  /// **'The sync stopped before it finished.'**
  String get syncStopped;

  /// What to do after syncStopped, in plain words.
  ///
  /// In en, this message translates to:
  /// **'Both Devices on the same Wi-Fi? Try again.'**
  String get syncStoppedFix;

  /// The fix when Old Brain Fix on one Device needs an update to sync.
  ///
  /// In en, this message translates to:
  /// **'Install the latest Old Brain Fix on the Device named, then sync again.'**
  String get updateFix;

  /// Announced when an automatic sync needs an update of the app here or on another Device; the tap shows which.
  ///
  /// In en, this message translates to:
  /// **'An update is needed to sync.'**
  String get updateNeeded;

  /// Title of the dialog behind 'updateNeeded'.
  ///
  /// In en, this message translates to:
  /// **'Update needed'**
  String get updateNeededTitle;

  /// Announced when a bundle would hold nothing new for whom it is meant.
  ///
  /// In en, this message translates to:
  /// **'There is nothing new to send.'**
  String get bundleNothingToSend;

  /// Announced when a bundle could not be written or no app took it; the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The bundle was not sent.'**
  String get bundleNotSent;

  /// Title of the dialog behind 'bundleNotSent'.
  ///
  /// In en, this message translates to:
  /// **'Bundle not sent'**
  String get bundleNotSentTitle;

  /// Why a bundle was not sent: its file could not be written.
  ///
  /// In en, this message translates to:
  /// **'The bundle file could not be written.'**
  String get bundleNotWrittenCause;

  /// The fix when no app takes the bundle.
  ///
  /// In en, this message translates to:
  /// **'Install a messenger or a mail app, or choose a shared folder, then send it again.'**
  String get bundleNoAppFix;

  /// Announced when a bundle brought nothing in; the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The bundle was not imported.'**
  String get bundleNotImported;

  /// Title of the dialog behind 'bundleNotImported'.
  ///
  /// In en, this message translates to:
  /// **'Bundle not imported'**
  String get bundleNotImportedTitle;

  /// The fix when the file is no sync bundle.
  ///
  /// In en, this message translates to:
  /// **'Ask for the bundle again, or import another file.'**
  String get bundleAskAgainFix;

  /// Why a bundle was not imported: it comes from a newer app.
  ///
  /// In en, this message translates to:
  /// **'This bundle comes from a newer Old Brain Fix.'**
  String get bundleNeedsUpdateCause;

  /// The fix for 'bundleNeedsUpdateCause'.
  ///
  /// In en, this message translates to:
  /// **'Update Old Brain Fix on this Device, then import it again.'**
  String get bundleUpdateFix;

  /// Why a bundle was not imported: anything else broke on the way.
  ///
  /// In en, this message translates to:
  /// **'The bundle could not be read to the end.'**
  String get bundleNotReadCause;

  /// The fix for 'bundleNotReadCause'.
  ///
  /// In en, this message translates to:
  /// **'Nothing of it was kept; import it again.'**
  String get bundleImportAgainFix;

  /// Why a bundle was not imported: it is from an unpaired Device.
  ///
  /// In en, this message translates to:
  /// **'This bundle is from a Device this one is not paired with, so nothing in it can be read.'**
  String get bundlePairFirstCause;

  /// The fix for 'bundlePairFirstCause'.
  ///
  /// In en, this message translates to:
  /// **'Pair the two Devices first, then import it again.'**
  String get bundlePairFirstFix;

  /// Announced when a bundle was imported; the tap shows how much came in.
  ///
  /// In en, this message translates to:
  /// **'Bundle imported.'**
  String get bundleImported;

  /// Announced when a Sent Item could not be written or no app took it; the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The Note was not sent.'**
  String get sentItemNotSent;

  /// Title of the dialog behind 'sentItemNotSent'.
  ///
  /// In en, this message translates to:
  /// **'Note not sent'**
  String get sentItemNotSentTitle;

  /// Why a Sent Item was not sent: its file could not be written.
  ///
  /// In en, this message translates to:
  /// **'The file for the Note could not be written.'**
  String get sentItemNotWrittenCause;

  /// The fix when no app takes a Sent Item.
  ///
  /// In en, this message translates to:
  /// **'Install a messenger or a mail app, then send it again.'**
  String get sendNoAppFix;

  /// The entry in a Note's ⋮ menu and the editor's Share group that hands the Note's text, photos and recordings to another app on the share sheet, and in the ⋮ of the phone's full-screen photo that hands the photo to one.
  ///
  /// In en, this message translates to:
  /// **'Share to an app'**
  String get shareToApp;

  /// Announced when a Note could not be handed to another app; the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The Note was not shared.'**
  String get noteNotShared;

  /// Title of the dialog behind 'noteNotShared'.
  ///
  /// In en, this message translates to:
  /// **'Note not shared'**
  String get noteNotSharedTitle;

  /// Why a Note was not shared: no app takes text and files.
  ///
  /// In en, this message translates to:
  /// **'No app here can take the Note.'**
  String get shareNoApp;

  /// The fix for 'shareNoApp'.
  ///
  /// In en, this message translates to:
  /// **'Install a messenger or a mail app, then share it again.'**
  String get shareNoAppFix;

  /// Why a Note was not shared: its files could not be written.
  ///
  /// In en, this message translates to:
  /// **'The photos, recordings and Attachments of the Note could not be written for sharing.'**
  String get shareNotWrittenCause;

  /// Why a Note without words was not shared: none of its photos and recordings has arrived from another Device yet.
  ///
  /// In en, this message translates to:
  /// **'The Note\'s photos, recordings and Attachments are not on this Device yet.'**
  String get shareNothingCause;

  /// The fix for 'shareNothingCause'.
  ///
  /// In en, this message translates to:
  /// **'Sync with your other Devices, then share it again.'**
  String get shareNothingFix;

  /// Announced when the calendar mirror could not be turned on or moved; the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The Routines and Reminders were not written into the calendar.'**
  String get calendarMirrorNotOn;

  /// Title of the dialog behind 'calendarMirrorNotOn'.
  ///
  /// In en, this message translates to:
  /// **'Not written into the calendar'**
  String get calendarMirrorNotOnTitle;

  /// The fix when the events could not be removed from the calendar mirrored into before.
  ///
  /// In en, this message translates to:
  /// **'Allow Old Brain Fix to use your calendar in the system settings, then choose the calendar again.'**
  String get calendarMirrorChooseAgainFix;

  /// Announced when the calendar mirror could not be turned off; the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The events were not removed from the calendar.'**
  String get calendarMirrorNotOff;

  /// Title of the dialog behind 'calendarMirrorNotOff'.
  ///
  /// In en, this message translates to:
  /// **'Events not removed'**
  String get calendarMirrorNotOffTitle;

  /// The fix for 'calendarMirrorNotOff'.
  ///
  /// In en, this message translates to:
  /// **'Allow Old Brain Fix to use your calendar in the system settings, then turn this off again.'**
  String get calendarMirrorOffAgainFix;

  /// Announced when a part of the Capture Context could not be switched on; the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'This part of the Capture Context was not switched on.'**
  String get contextNotOn;

  /// Title of the dialog behind 'contextNotOn'.
  ///
  /// In en, this message translates to:
  /// **'Not switched on'**
  String get contextNotOnTitle;

  /// Announced when no calendar app took an event; the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The event was not added to the calendar.'**
  String get calendarEventNotAdded;

  /// Title of the dialog behind 'calendarEventNotAdded'.
  ///
  /// In en, this message translates to:
  /// **'Event not added'**
  String get calendarEventNotAddedTitle;

  /// The fix when there is no calendar app.
  ///
  /// In en, this message translates to:
  /// **'Install a calendar app, then try again.'**
  String get noCalendarAppFix;

  /// Announced when the Recovery Sheet could not be made or no app took it; the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The Recovery Sheet was not printed or shared.'**
  String get backupSheetNotOut;

  /// Title of the dialog behind 'backupSheetNotOut'.
  ///
  /// In en, this message translates to:
  /// **'Recovery Sheet not handed over'**
  String get backupSheetNotOutTitle;

  /// Why the Recovery Sheet did not go out: its file could not be written.
  ///
  /// In en, this message translates to:
  /// **'The file for the Recovery Sheet could not be written.'**
  String get backupSheetFailedCause;

  /// The fix when no app takes the Recovery Sheet.
  ///
  /// In en, this message translates to:
  /// **'Install an app that prints or opens PDF files, then try again.'**
  String get backupSheetNoAppFix;

  /// Announced when writing a Backup failed; the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The Backup was not written.'**
  String get backupNotWritten;

  /// Title of the dialog behind 'backupNotWritten'.
  ///
  /// In en, this message translates to:
  /// **'Backup not written'**
  String get backupNotWrittenTitle;

  /// Why a Backup was not written.
  ///
  /// In en, this message translates to:
  /// **'The Backup could not be written into its folder.'**
  String get backupFailedCause;

  /// The fix for 'backupFailedCause'.
  ///
  /// In en, this message translates to:
  /// **'Check that the folder is still there, or choose it again, then back up again.'**
  String get backupFailedFix;

  /// Announced when restoring a Backup failed; the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The Backup was not restored.'**
  String get restoreNotDone;

  /// Title of the dialog behind 'restoreNotDone'.
  ///
  /// In en, this message translates to:
  /// **'Backup not restored'**
  String get restoreNotDoneTitle;

  /// The fix when the file picked is no Backup.
  ///
  /// In en, this message translates to:
  /// **'Pick the Backup file again.'**
  String get restorePickFix;

  /// The fix when the passphrase or recovery key does not open the Backup.
  ///
  /// In en, this message translates to:
  /// **'Type the passphrase again, or use the recovery key on the Recovery Sheet.'**
  String get restoreWrongFix;

  /// Why a Backup was not restored: it is damaged.
  ///
  /// In en, this message translates to:
  /// **'The Backup is damaged or incomplete.'**
  String get restoreDamagedCause;

  /// The fix for 'restoreDamagedCause'.
  ///
  /// In en, this message translates to:
  /// **'Nothing was restored; try an older Backup.'**
  String get restoreDamagedFix;

  /// The fix when the Device holds Notes already.
  ///
  /// In en, this message translates to:
  /// **'A Backup goes only onto a Device that holds no Notes yet.'**
  String get restoreNotEmptyFix;

  /// Why a Backup was not restored: anything else broke on the way.
  ///
  /// In en, this message translates to:
  /// **'The Backup could not be read to the end.'**
  String get restoreFailedCause;

  /// The fix for 'restoreFailedCause'.
  ///
  /// In en, this message translates to:
  /// **'Nothing was changed; try again.'**
  String get restoreFailedFix;

  /// Announced when a Backup was restored; the tap shows how much came back and what to set again.
  ///
  /// In en, this message translates to:
  /// **'Backup restored.'**
  String get restoreDoneShort;

  /// Announced when naming the current place failed; the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The place was not named.'**
  String get namedPlaceNotAdded;

  /// Title of the dialog behind 'namedPlaceNotAdded'.
  ///
  /// In en, this message translates to:
  /// **'Place not named'**
  String get namedPlaceNotAddedTitle;

  /// The fix when the location may not be used.
  ///
  /// In en, this message translates to:
  /// **'You can allow it in the system settings, then try again.'**
  String get locationAllowFix;

  /// The fix when the position could not be found.
  ///
  /// In en, this message translates to:
  /// **'Turn location on, then try again.'**
  String get locationUnknownFix;

  /// Announced when a picture for the Profile cannot be read; the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The picture was not set.'**
  String get profilePictureNotSet;

  /// Title of the dialog behind 'profilePictureNotSet'.
  ///
  /// In en, this message translates to:
  /// **'Picture not set'**
  String get profilePictureNotSetTitle;

  /// The fix when a Profile picture cannot be read.
  ///
  /// In en, this message translates to:
  /// **'Pick another picture, or take a new photo.'**
  String get profilePictureFix;

  /// Announced when downloading or picking the speech model failed; the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The speech model was not kept.'**
  String get speechModelNotKept;

  /// Title of the dialog behind 'speechModelNotKept'.
  ///
  /// In en, this message translates to:
  /// **'Speech model not kept'**
  String get speechModelNotKeptTitle;

  /// Why the speech model was not kept: the download broke off.
  ///
  /// In en, this message translates to:
  /// **'The download did not finish.'**
  String get speechModelFailedCause;

  /// The fix for 'speechModelFailedCause'.
  ///
  /// In en, this message translates to:
  /// **'Nothing was kept; try again later.'**
  String get speechModelFailedFix;

  /// Why the speech model was not kept: it is not a pinned one.
  ///
  /// In en, this message translates to:
  /// **'That is not the expected speech model.'**
  String get speechModelMismatchCause;

  /// The fix for 'speechModelMismatchCause'.
  ///
  /// In en, this message translates to:
  /// **'Download one of the models listed, or pick the file of one of them.'**
  String get speechModelMismatchFix;

  /// An Agenda row of a Shopping List: its title and how many of its Lines are not struck through, such as 'Groceries: 5 open'.
  ///
  /// In en, this message translates to:
  /// **'{list}: {count} open'**
  String shoppingRowOpen(String list, int count);

  /// A Shopping List from a locked Area set to Masked, on the Agenda.
  ///
  /// In en, this message translates to:
  /// **'Private Shopping List'**
  String get maskedShoppingList;

  /// An Agenda row of a Checklist without a Routine: its title and how many of its Lines are not checked of all its Lines, such as 'Before the trip: 3 of 7 open'.
  ///
  /// In en, this message translates to:
  /// **'{list}: {open} of {count} open'**
  String checklistRowOpen(String list, int open, int count);

  /// A Checklist from a locked Area set to Masked, on the Agenda.
  ///
  /// In en, this message translates to:
  /// **'Private Checklist'**
  String get maskedChecklist;

  /// The heading of the three choices in the menu of a Checklist's or a Shopping List's card, and the name of its badge in the Note editor: how the list shows on today's Agenda while it has open Lines. The person's own choice, kept on their own Devices.
  ///
  /// In en, this message translates to:
  /// **'Show on the Agenda'**
  String get checklistShowOnAgenda;

  /// Radio choice under 'Show on the Agenda' of a Shopping List or a Checklist, a Shopping List's default: one Agenda row with the list's title and how many of its Lines are open, such as 'Groceries: 4 open' or 'Before the trip: 3 of 7 open'.
  ///
  /// In en, this message translates to:
  /// **'One row with the number of open Lines'**
  String get shoppingOnAgendaCount;

  /// Radio choice under 'Show on the Agenda' of a Shopping List or a Checklist, a Checklist's default: every open Line gets its own checkable row on the Agenda, under the list's name.
  ///
  /// In en, this message translates to:
  /// **'Each open Line on its own row'**
  String get shoppingOnAgendaLines;

  /// Menu entry at a status mark at the start of a line of a Note's text: changes it to ✅.
  ///
  /// In en, this message translates to:
  /// **'Check'**
  String get textMarkCheck;

  /// Menu entry at a status mark: changes it to ❌, failed or not to be done.
  ///
  /// In en, this message translates to:
  /// **'Fail'**
  String get textMarkFail;

  /// Menu entry at a status mark: changes it back to ☐, not done yet.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get textMarkReopen;

  /// Screen reader label of a ☐ at the start of a line of a text: not done yet.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get textMarkOpen;

  /// Screen reader label of a ✅ at the start of a line of a text.
  ///
  /// In en, this message translates to:
  /// **'Checked'**
  String get textMarkChecked;

  /// Screen reader label of a ❌ at the start of a line of a text.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get textMarkFailed;

  /// Label of the button in the bar above the keyboard that puts an open box ☐ in at the cursor, also in the middle of a word.
  ///
  /// In en, this message translates to:
  /// **'Put in ☐'**
  String get boxInsert;

  /// Screen reader hint of a box ☐ ✅ ❌ in a text that can be tapped: it opens Check, Fail, Open and History.
  ///
  /// In en, this message translates to:
  /// **'change the box'**
  String get boxChange;

  /// Switch in a Note's menu: shows after each box in its text who changed its state last and when. Kept for this Note on this Device only.
  ///
  /// In en, this message translates to:
  /// **'Show ticks'**
  String get boxShowTicks;

  /// Small grey text after a box with Show ticks on, and a line of its History: who changed its state and when, such as 'Ann, Tue 14:02'.
  ///
  /// In en, this message translates to:
  /// **'{name}, {when}'**
  String boxTickBy(String name, String when);

  /// Who changed the state of a box when it was the user, on one of their own Devices: 'You, Tue 14:02'.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get boxTickYou;

  /// Line under the title of a box's History dialog, which lists each change of its state with who made it and when.
  ///
  /// In en, this message translates to:
  /// **'Every change of this box, the oldest first.'**
  String get boxHistoryHint;

  /// Screen reader label of a word with # in front, such as #Garten, in a Note's text: a tap opens the search for it.
  ///
  /// In en, this message translates to:
  /// **'Search for {tag}'**
  String searchForTag(String tag);

  /// Button of the format bar above the keyboard: makes the selection or the word at the cursor bold.
  ///
  /// In en, this message translates to:
  /// **'Bold'**
  String get formatBold;

  /// Format bar button: italic.
  ///
  /// In en, this message translates to:
  /// **'Italic'**
  String get formatItalic;

  /// Format bar button: strike-through.
  ///
  /// In en, this message translates to:
  /// **'Strike through'**
  String get formatStrike;

  /// Format bar button (obf-1181): underlines the selection or the word at the cursor, written ++word++; a second tap takes it off.
  ///
  /// In en, this message translates to:
  /// **'Underline'**
  String get formatUnderline;

  /// Format bar button (obf-1181): opens a menu at the finger with the six text colours and No colour, for the selection or the word at the cursor.
  ///
  /// In en, this message translates to:
  /// **'Text colour'**
  String get formatColour;

  /// A text colour in the format bar's Text colour menu (obf-1181).
  ///
  /// In en, this message translates to:
  /// **'Red'**
  String get formatColourRed;

  /// A text colour in the format bar's Text colour menu (obf-1181).
  ///
  /// In en, this message translates to:
  /// **'Orange'**
  String get formatColourOrange;

  /// A text colour in the format bar's Text colour menu (obf-1181).
  ///
  /// In en, this message translates to:
  /// **'Green'**
  String get formatColourGreen;

  /// A text colour in the format bar's Text colour menu (obf-1181).
  ///
  /// In en, this message translates to:
  /// **'Blue'**
  String get formatColourBlue;

  /// A text colour in the format bar's Text colour menu (obf-1181).
  ///
  /// In en, this message translates to:
  /// **'Purple'**
  String get formatColourPurple;

  /// A text colour in the format bar's Text colour menu (obf-1181).
  ///
  /// In en, this message translates to:
  /// **'Grey'**
  String get formatColourGrey;

  /// Format bar button (obf-1182): opens a menu at the finger with the six highlight colours and No highlight, a coloured ground behind the selection or the word at the cursor, as a highlighter leaves on paper.
  ///
  /// In en, this message translates to:
  /// **'Highlight'**
  String get formatHighlight;

  /// Last choice of the format bar's Highlight menu (obf-1182): takes the highlight off.
  ///
  /// In en, this message translates to:
  /// **'No highlight'**
  String get noHighlight;

  /// A highlight colour in the format bar's Highlight menu (obf-1182): the ground behind the words, as a highlighter leaves on paper.
  ///
  /// In en, this message translates to:
  /// **'Yellow'**
  String get formatHighlightYellow;

  /// A highlight colour in the format bar's Highlight menu (obf-1182): the ground behind the words, as a highlighter leaves on paper.
  ///
  /// In en, this message translates to:
  /// **'Green'**
  String get formatHighlightGreen;

  /// A highlight colour in the format bar's Highlight menu (obf-1182): the ground behind the words, as a highlighter leaves on paper.
  ///
  /// In en, this message translates to:
  /// **'Blue'**
  String get formatHighlightBlue;

  /// A highlight colour in the format bar's Highlight menu (obf-1182): the ground behind the words, as a highlighter leaves on paper.
  ///
  /// In en, this message translates to:
  /// **'Pink'**
  String get formatHighlightPink;

  /// A highlight colour in the format bar's Highlight menu (obf-1182): the ground behind the words, as a highlighter leaves on paper.
  ///
  /// In en, this message translates to:
  /// **'Orange'**
  String get formatHighlightOrange;

  /// A highlight colour in the format bar's Highlight menu (obf-1182): the ground behind the words, as a highlighter leaves on paper.
  ///
  /// In en, this message translates to:
  /// **'Purple'**
  String get formatHighlightPurple;

  /// Format bar button (obf-1181): opens a menu at the finger with the font sizes Small, Normal, Large and Very large, for the selection or the word at the cursor. Not the Device's Text size setting.
  ///
  /// In en, this message translates to:
  /// **'Font size'**
  String get formatSize;

  /// A font size in the format bar's Font size menu (obf-1181): 0.85 times the words around it.
  ///
  /// In en, this message translates to:
  /// **'Small'**
  String get formatSizeSmall;

  /// A font size in the format bar's Font size menu (obf-1181): the size of the words around it; takes a size off.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get formatSizeNormal;

  /// A font size in the format bar's Font size menu (obf-1181): 1.25 times the words around it.
  ///
  /// In en, this message translates to:
  /// **'Large'**
  String get formatSizeLarge;

  /// A font size in the format bar's Font size menu (obf-1181): 1.5 times the words around it.
  ///
  /// In en, this message translates to:
  /// **'Very large'**
  String get formatSizeVeryLarge;

  /// Format bar button (obf-1189): opens a menu at the finger with the kinds of a line (Normal text, the two headings, bulleted and numbered list, quote) for every line the selection touches; shows the kind of the cursor's line.
  ///
  /// In en, this message translates to:
  /// **'Line kind'**
  String get formatLineKind;

  /// A line kind in the format bar's Line kind menu (obf-1189): a plain line; takes a heading, list or quote off.
  ///
  /// In en, this message translates to:
  /// **'Normal text'**
  String get formatLineNormal;

  /// What a screen reader hears for the format bar's Line kind button (obf-1189) while the selection touches lines of different kinds.
  ///
  /// In en, this message translates to:
  /// **'Mixed'**
  String get formatLineMixed;

  /// A line kind in the format bar's Line kind menu (obf-1189): makes the lines a large heading.
  ///
  /// In en, this message translates to:
  /// **'Large heading'**
  String get formatHeading1;

  /// A line kind in the format bar's Line kind menu (obf-1189): makes the lines a small heading.
  ///
  /// In en, this message translates to:
  /// **'Small heading'**
  String get formatHeading2;

  /// A line kind in the format bar's Line kind menu (obf-1189): makes the lines a bulleted list.
  ///
  /// In en, this message translates to:
  /// **'Bulleted list'**
  String get formatBullets;

  /// A line kind in the format bar's Line kind menu (obf-1189): makes the lines a numbered list.
  ///
  /// In en, this message translates to:
  /// **'Numbered list'**
  String get formatNumbers;

  /// A line kind in the format bar's Line kind menu (obf-1189): makes the lines a quote.
  ///
  /// In en, this message translates to:
  /// **'Quote'**
  String get formatQuote;

  /// Format bar button and title of the dialog asking for a link's address.
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get formatLink;

  /// Format bar button: shows the selection or word as code, in a fixed-width font; a selection over several lines or an empty line becomes a code block.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get formatCode;

  /// Format bar button: puts the lines the selection touches into a fenced code block, shown in a fixed-width font with nothing in it read as a format; in a code block, takes its fences off.
  ///
  /// In en, this message translates to:
  /// **'Code block'**
  String get formatCodeBlock;

  /// Format bar button: moves a list item one level in.
  ///
  /// In en, this message translates to:
  /// **'Indent list item'**
  String get formatIndent;

  /// Format bar button: moves a list item one level out.
  ///
  /// In en, this message translates to:
  /// **'Move list item out'**
  String get formatOutdent;

  /// Screen reader label of the ⋮ button at the end of the format bar that opens the formats with no room on it.
  ///
  /// In en, this message translates to:
  /// **'More formats'**
  String get moreFormats;

  /// Label of the field for a link's address.
  ///
  /// In en, this message translates to:
  /// **'Web or e-mail address'**
  String get linkAddress;

  /// Hint under the address field when the cursor is in a link already.
  ///
  /// In en, this message translates to:
  /// **'Leave it empty to remove the link.'**
  String get linkRemoveHint;

  /// Button that puts the link on the selection or word.
  ///
  /// In en, this message translates to:
  /// **'Set link'**
  String get linkSet;

  /// Format bar button (#261): opens the picker of the app's pages, Areas, Topics and Notes; the one picked becomes an app link on the selection or word, or is put in with its name.
  ///
  /// In en, this message translates to:
  /// **'Link to…'**
  String get formatLinkTo;

  /// Hint of the search field of the Link to… picker (#261).
  ///
  /// In en, this message translates to:
  /// **'Search Notes, Areas and pages'**
  String get linkToSearch;

  /// Heading of the app's pages in the Link to… picker (#261): the Agenda, Unsorted, Settings and its sections, All Routines and Reminders, Backups, Sync, the Profile, the Frogs, New Session and the user guide.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get linkToPages;

  /// Heading of the Areas and Topics in the Link to… picker (#261).
  ///
  /// In en, this message translates to:
  /// **'Areas and Topics'**
  String get linkToPlaces;

  /// Heading of the Notes in the Link to… picker (#261).
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get linkToNotes;

  /// Shown in the Link to… picker when the search finds nothing (#261).
  ///
  /// In en, this message translates to:
  /// **'Nothing found.'**
  String get linkToNothing;

  /// The user guide's start page on the website, as a page of the Link to… picker (#261).
  ///
  /// In en, this message translates to:
  /// **'User guide'**
  String get linkToGuide;

  /// Said when an app link's target cannot be seen on this Device (#261): a Note or Area deleted, in the trash, in a closed locked Area or never synced here, or a file not in the shared folder.
  ///
  /// In en, this message translates to:
  /// **'Not available here'**
  String get linkNotAvailable;

  /// Heading of the part at a Note's end listing the Notes whose text or Sections hold an app link to it, one row per Note by its first line (obf-1035).
  ///
  /// In en, this message translates to:
  /// **'Linked from'**
  String get linkedFrom;

  /// Title of the one question before a file link opens (#261).
  ///
  /// In en, this message translates to:
  /// **'Open this file?'**
  String get fileLinkTitle;

  /// The one question before a file link opens (#261), naming the file and the app that opens it.
  ///
  /// In en, this message translates to:
  /// **'Open \"{file}\" from the shared folder with {app}?'**
  String fileLinkQuestion(String file, String app);

  /// Stands for {app} in fileLinkQuestion where the system does not tell which app opens the file (#261).
  ///
  /// In en, this message translates to:
  /// **'the app the system picks for it'**
  String get fileLinkSomeApp;

  /// Button of the question before a file link opens (#261).
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get fileLinkOpen;

  /// Format bar button: puts a new table at the cursor, or opens the table the cursor is in full screen.
  ///
  /// In en, this message translates to:
  /// **'Table'**
  String get formatTable;

  /// Format bar button (obf-1183): opens a menu at the finger with the Note's photos beside its text, Take a photo and Pick a photo, and places the one picked in the text at the cursor as an image of its own.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get formatImage;

  /// Format bar button (obf-1184): draws a ring around the selection or the word at the cursor, as a pen would on paper; highlighted while the cursor is in ringed words, where it takes that ring off. The ring goes with its words when the text wraps otherwise.
  ///
  /// In en, this message translates to:
  /// **'Ring'**
  String get formatRing;

  /// Format bar button (obf-1184): starts an arrow drawn from the selection or the word at the cursor to the words tapped next. In words an arrow starts or ends at, it opens a menu at the finger: a new arrow from here, or taking an arrow off.
  ///
  /// In en, this message translates to:
  /// **'Arrow'**
  String get formatArrow;

  /// Shown in place of the format bar while an arrow is drawn (obf-1184), after Arrow was pressed: the next tap or selection in the text is the arrow's end. Cancel beside it stops without drawing.
  ///
  /// In en, this message translates to:
  /// **'Tap the words the arrow points to'**
  String get doodleArrowHint;

  /// Item of the menu of the format bar's Arrow when the cursor is in words an arrow starts or ends at (obf-1184): starts another arrow from these words.
  ///
  /// In en, this message translates to:
  /// **'New arrow from here'**
  String get doodleArrowNew;

  /// Item of the menu of the format bar's Arrow (obf-1184): takes off the arrow that starts at the words at the cursor and points to {words}, the words at its other end. The words stay in the text.
  ///
  /// In en, this message translates to:
  /// **'Remove the arrow to “{words}”'**
  String doodleRemoveArrowTo(String words);

  /// Item of the menu of the format bar's Arrow (obf-1184): takes off the arrow that points to the words at the cursor and starts at {words}, the words at its other end. The words stay in the text.
  ///
  /// In en, this message translates to:
  /// **'Remove the arrow from “{words}”'**
  String doodleRemoveArrowFrom(String words);

  /// Format bar button (obf-1190): covers the selection or the word at the cursor, written ||words||, so it shows as a block until tapped, as protection from looks at the screen; in covered text it takes the cover off.
  ///
  /// In en, this message translates to:
  /// **'Cover'**
  String get formatCover;

  /// What a screen reader reads for covered text (obf-1190) in place of its words, which stay hidden until it is tapped.
  ///
  /// In en, this message translates to:
  /// **'Covered text'**
  String get coveredText;

  /// Screen reader hint after coveredText (obf-1190): the action of a double tap, read as 'double tap to show'. Lower case, a verb.
  ///
  /// In en, this message translates to:
  /// **'show'**
  String get coveredTextShow;

  /// Placeholder of an image in a formatted text (obf-1183) whose photo the Note does not have, has not received yet by sync, or whose file is not on this Device, shown when the image has no alt text.
  ///
  /// In en, this message translates to:
  /// **'Photo not here yet'**
  String get textImageMissing;

  /// Menu of an image in the Note editor's text (obf-1183): opens its photo full screen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get textImageOpen;

  /// Menu of an image in the Note editor's text (obf-1183): moves the image above the line, table or code block over it.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get textImageMoveUp;

  /// Menu of an image in the Note editor's text (obf-1183): moves the image below the line, table or code block under it.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get textImageMoveDown;

  /// Menu of an image in the Note editor's text (obf-1183): takes the image out of the text; the photo stays the Note's and shows beside the text again.
  ///
  /// In en, this message translates to:
  /// **'Remove from the text'**
  String get textImageRemove;

  /// Menu of the format bar's Image (obf-1183): takes a photo with the camera into the Note and places it in the text.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get textImageTake;

  /// Menu of the format bar's Image (obf-1183): picks pictures from the Device into the Note and places them in the text.
  ///
  /// In en, this message translates to:
  /// **'Pick a photo'**
  String get textImagePick;

  /// Menu of the format bar's Image (obf-1183): one of the Note's photos beside its text, by its place among them, beside its thumbnail.
  ///
  /// In en, this message translates to:
  /// **'Photo {number}'**
  String textImagePhoto(int number);

  /// Title of the page that shows a table of a Note's text full screen.
  ///
  /// In en, this message translates to:
  /// **'Table'**
  String get tableTitle;

  /// Button in the bar of a table full screen and entry of a table's ⋮ (obf-1050): puts the table on the clipboard as an HTML table and, as plain text, as Markdown (#324).
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get tableCopy;

  /// Tooltip and screen reader label of the ⋮ at a table's top right corner (obf-1050): Copy, and in the Note editor Move up, Move down and Delete table.
  ///
  /// In en, this message translates to:
  /// **'More for the table'**
  String get tableMore;

  /// Entry of a table's ⋮ in the Note editor (obf-1050): moves the whole table past the block of the text above it.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get tableUp;

  /// Entry of a table's ⋮ in the Note editor (obf-1050): moves the whole table past the block of the text below it.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get tableDown;

  /// Entry of a table's ⋮ in the Note editor (obf-1050): deletes the whole table, asking first while its cells hold words.
  ///
  /// In en, this message translates to:
  /// **'Delete table'**
  String get tableDelete;

  /// Screen reader hint of a table in a text: a tap opens it full screen.
  ///
  /// In en, this message translates to:
  /// **'Open the table'**
  String get tableOpen;

  /// Screen reader label of the bar above a table, full screen or read in a text, that moves the table left and right.
  ///
  /// In en, this message translates to:
  /// **'Move the table sideways'**
  String get tableSideways;

  /// Button under a table on a card that shows only its first 10 rows (obf-1048): unfolds all of its rows in place. count is how many rows it has under its header.
  ///
  /// In en, this message translates to:
  /// **'Show all {count}'**
  String tableShowAll(int count);

  /// Screen reader label of a row's number beside a table: a tap or long press opens the row's menu.
  ///
  /// In en, this message translates to:
  /// **'Row {number}'**
  String tableRow(int number);

  /// Screen reader label of a column's letter above a table: a tap or long press opens the column's menu.
  ///
  /// In en, this message translates to:
  /// **'Column {letter}'**
  String tableColumn(String letter);

  /// Screen reader label of the + under a table's rows: a tap edits a cell of a new row.
  ///
  /// In en, this message translates to:
  /// **'Add a row'**
  String get tableAddRow;

  /// Screen reader label of the + beside a table's columns: a tap edits a cell of a new column.
  ///
  /// In en, this message translates to:
  /// **'Add a column'**
  String get tableAddColumn;

  /// Menu item of a table's row: puts an empty row above it.
  ///
  /// In en, this message translates to:
  /// **'Insert a row above'**
  String get tableRowAbove;

  /// Menu item of a table's row: puts an empty row below it.
  ///
  /// In en, this message translates to:
  /// **'Insert a row below'**
  String get tableRowBelow;

  /// Menu item of a table's row: moves it one row up.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get tableRowUp;

  /// Menu item of a table's row: moves it one row down.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get tableRowDown;

  /// Menu item of a table's row: deletes it.
  ///
  /// In en, this message translates to:
  /// **'Delete row'**
  String get tableRowDelete;

  /// Menu item of a table's column: puts an empty column to its left.
  ///
  /// In en, this message translates to:
  /// **'Insert a column to the left'**
  String get tableColumnBefore;

  /// Menu item of a table's column: puts an empty column to its right.
  ///
  /// In en, this message translates to:
  /// **'Insert a column to the right'**
  String get tableColumnAfter;

  /// Menu item of a table's column: moves it one column to the left.
  ///
  /// In en, this message translates to:
  /// **'Move left'**
  String get tableColumnLeft;

  /// Menu item of a table's column: moves it one column to the right.
  ///
  /// In en, this message translates to:
  /// **'Move right'**
  String get tableColumnRight;

  /// Menu item of a table's column: deletes it.
  ///
  /// In en, this message translates to:
  /// **'Delete column'**
  String get tableColumnDelete;

  /// Switch in the menu of a table's first column: its cells are headings and stay on screen when the table moves sideways.
  ///
  /// In en, this message translates to:
  /// **'First column as headings'**
  String get tableHeadingColumn;

  /// Question before a row of a table that holds words is deleted.
  ///
  /// In en, this message translates to:
  /// **'Delete this row?'**
  String get tableDeleteRowQuestion;

  /// Question before a column of a table that holds words is deleted.
  ///
  /// In en, this message translates to:
  /// **'Delete this column?'**
  String get tableDeleteColumnQuestion;

  /// Question before the last row or column of a table is deleted, which deletes the whole table.
  ///
  /// In en, this message translates to:
  /// **'Delete the table?'**
  String get tableDeleteTableQuestion;

  /// Body of the question before a row, column or table is deleted.
  ///
  /// In en, this message translates to:
  /// **'The words in its cells are deleted from the Note.'**
  String get tableDeleteBody;

  /// In the menu of a column of a table edited as a grid in the editor (#257): its cells line up on the left (Markdown `:--`).
  ///
  /// In en, this message translates to:
  /// **'Align left'**
  String get tableAlignLeft;

  /// In the menu of a column of a table edited as a grid in the editor (#257): its cells are centred (Markdown `:-:`).
  ///
  /// In en, this message translates to:
  /// **'Centre'**
  String get tableAlignCenter;

  /// In the menu of a column of a table edited as a grid in the editor (#257): its cells line up on the right (Markdown `--:`).
  ///
  /// In en, this message translates to:
  /// **'Align right'**
  String get tableAlignRight;

  /// Button on a table edited as a grid in the editor (#257): shows the table's Markdown lines instead, to edit as text, until the cursor leaves them or Show as table is pressed.
  ///
  /// In en, this message translates to:
  /// **'Show as lines'**
  String get tableShowLines;

  /// Button beside a table shown as its Markdown lines in the editor (#257): shows it as a table again.
  ///
  /// In en, this message translates to:
  /// **'Show as table'**
  String get tableShowGrid;

  /// What a screen reader says for a cell of a table edited as a grid in the editor (#257), before the cell's words.
  ///
  /// In en, this message translates to:
  /// **'Row {number}, column {letter}'**
  String tableCell(int number, String letter);

  /// What a screen reader says a tap on a column's heading in a table being read does (obf-1052): it sorts the rows shown by that column, ascending, then descending, then as written. The Note's text stays as it is.
  ///
  /// In en, this message translates to:
  /// **'Sort by this column'**
  String get tableSort;

  /// What a screen reader says of the column a table being read is sorted by, ascending (obf-1052); its heading shows an arrow up.
  ///
  /// In en, this message translates to:
  /// **'Sorted ascending'**
  String get tableSortedUp;

  /// What a screen reader says of the column a table being read is sorted by, descending (obf-1052); its heading shows an arrow down.
  ///
  /// In en, this message translates to:
  /// **'Sorted descending'**
  String get tableSortedDown;

  /// Menu item of a column's letter in a table's full screen where it is edited (obf-1052): shows the rows sorted by that column, ascending, without changing the Note's text.
  ///
  /// In en, this message translates to:
  /// **'Show sorted ascending'**
  String get tableShowSortedUp;

  /// Menu item of a column's letter in a table's full screen where it is edited (obf-1052): shows the rows sorted by that column, descending, without changing the Note's text.
  ///
  /// In en, this message translates to:
  /// **'Show sorted descending'**
  String get tableShowSortedDown;

  /// Menu item of a column's letter in a table's full screen, while the rows show sorted (obf-1052): shows them in the order of the Note's text again.
  ///
  /// In en, this message translates to:
  /// **'Show as written'**
  String get tableShowAsWritten;

  /// Menu item of a column's letter on a table edited as a grid in the Note editor (obf-1052): puts the rows under the header in ascending order of that column in the Note's text. Undo takes it back.
  ///
  /// In en, this message translates to:
  /// **'Sort rows by this column'**
  String get tableSortRows;

  /// Menu item of a column's letter on a table edited as a grid in the Note editor (obf-1052): puts the rows under the header in descending order of that column in the Note's text. Undo takes it back.
  ///
  /// In en, this message translates to:
  /// **'Sort rows by this column, descending'**
  String get tableSortRowsDown;

  /// Entry of a table column's menu on the phone (obf-1014) that opens a second menu with Insert a column to the left and to the right.
  ///
  /// In en, this message translates to:
  /// **'Insert'**
  String get tableInsertMenu;

  /// Entry of a table column's menu on the phone (obf-1014) that opens a second menu with Move left and Move right.
  ///
  /// In en, this message translates to:
  /// **'Move'**
  String get tableMoveMenu;

  /// Entry of a table column's menu in the Note editor on the phone (obf-1014) that opens a second menu with Align left, Centre and Align right.
  ///
  /// In en, this message translates to:
  /// **'Align'**
  String get tableAlignMenu;

  /// Entry of a table column's menu in the Note editor on the phone (obf-1014) that opens a second menu with the two ways of sorting the rows by that column in the Note's text.
  ///
  /// In en, this message translates to:
  /// **'Sort rows'**
  String get tableSortRowsMenu;

  /// Entry of a table column's menu in the full-screen table on the phone (obf-1014) that opens a second menu with Show sorted ascending, Show sorted descending and Show as written.
  ///
  /// In en, this message translates to:
  /// **'Show sorted'**
  String get tableShowSortedMenu;

  /// The last entry of a menu on the phone that would show more than seven (obf-1014): opens a second menu with the rest.
  ///
  /// In en, this message translates to:
  /// **'More…'**
  String get menuMore;

  /// Under the pair code field, on the phone and the desktop, when the code typed or scanned is of a layout a later version of the app writes (ADR 0034): this version cannot join with it.
  ///
  /// In en, this message translates to:
  /// **'This code comes from a newer Old Brain Fix. Update Old Brain Fix on this Device, then try again.'**
  String get pairCodeNeedsUpdate;

  /// Why a Sent Item was not opened: it is in a format a later version of the app writes (ADR 0034).
  ///
  /// In en, this message translates to:
  /// **'This file comes from a newer Old Brain Fix.'**
  String get sentItemNeedsUpdate;

  /// Why a Backup was not restored: it is in a format a later version of the app writes (ADR 0034).
  ///
  /// In en, this message translates to:
  /// **'This Backup was made by a newer Old Brain Fix.'**
  String get restoreNeedsUpdate;

  /// The fix for 'sentItemNeedsUpdate' and 'restoreNeedsUpdate': the file is kept as it is.
  ///
  /// In en, this message translates to:
  /// **'Update Old Brain Fix on this Device, then open it again.'**
  String get updateOpenAgainFix;

  /// Announced at the top in place of 'updateNeeded' for the notice 'settingsNeedUpdate'; the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'An update of Old Brain Fix is needed.'**
  String get settingsUpdateNeeded;

  /// The cause in the update notice when this Device would have changed a setting a later version of the app saved in a form this version does not know (ADR 0034): the setting is not changed.
  ///
  /// In en, this message translates to:
  /// **'A setting a newer Old Brain Fix saved on this Device is kept as it is.'**
  String get settingsNeedUpdate;

  /// The fix for 'settingsNeedUpdate'.
  ///
  /// In en, this message translates to:
  /// **'Install the latest Old Brain Fix on this Device.'**
  String get settingsUpdateFix;

  /// Button on the quick note (the text capture screen): saves the Note at once as Unsorted, nudged in 1 h, and opens it in the full Note editor.
  ///
  /// In en, this message translates to:
  /// **'To full editor'**
  String get toFullEditor;

  /// Section title in Settings for what the quick note (the text capture screen) shows.
  ///
  /// In en, this message translates to:
  /// **'Quick note'**
  String get settingsQuickNote;

  /// Explanation under the Settings section 'Quick note'.
  ///
  /// In en, this message translates to:
  /// **'The quick note shows the text, the three Nudge buttons and Open in the editor, which opens the full editor. Photo, Voice, Gallery, Paste, File and everything that sorts the Note are in the full editor.'**
  String get settingsQuickNoteDetail;

  /// Switch in Settings ▸ Quick note: the format bar above the keyboard.
  ///
  /// In en, this message translates to:
  /// **'Format bar'**
  String get quickNoteFormatBar;

  /// Switch in Settings ▸ Quick note for the three buttons 'remind me to sort it in 10 min, 30 min, 1 h'.
  ///
  /// In en, this message translates to:
  /// **'Nudge buttons'**
  String get quickNoteNudgeButtons;

  /// Explanation under the switch 'Nudge buttons'.
  ///
  /// In en, this message translates to:
  /// **'Off: a single Save in their place, with a Nudge in 1 h, as on leaving.'**
  String get quickNoteNudgeButtonsDetail;

  /// Switch in Settings ▸ Quick note, only in Advanced: adds Frog and Session to the alarm clock's menu, which offers a Routine or Reminder without it (#223), and 'Make it a Tally' (Q481).
  ///
  /// In en, this message translates to:
  /// **'Frog, Session or Tally'**
  String get quickNoteSchedule;

  /// In the ⋮ of the phone's full-screen photo: puts the picture on the clipboard (#149).
  ///
  /// In en, this message translates to:
  /// **'Copy photo'**
  String get copyPhoto;

  /// In the ⋮ of the phone's full-screen photo: saves it into the phone's Pictures, in the album 'Old Brain Fix' (#149).
  ///
  /// In en, this message translates to:
  /// **'Save photo'**
  String get savePhoto;

  /// Announced at the top of the phone when Save in the full-screen photo's ⋮ failed; the tap opens the cause and the fix.
  ///
  /// In en, this message translates to:
  /// **'The photo was not saved.'**
  String get photoSaveFailed;

  /// Title of the dialog behind 'photoSaveFailed'.
  ///
  /// In en, this message translates to:
  /// **'Photo not saved'**
  String get photoSaveFailedTitle;

  /// The cause in the dialog behind 'photoSaveFailed'.
  ///
  /// In en, this message translates to:
  /// **'The photo could not be written into the phone\'s Pictures.'**
  String get photoSaveFailedCause;

  /// The fix in the dialog behind 'photoSaveFailed'.
  ///
  /// In en, this message translates to:
  /// **'Nothing was lost; free some space on the phone and save it again.'**
  String get photoSaveFailedFix;

  /// The cause in the dialog behind 'photoSaveFailed' on Android 7 to 9.
  ///
  /// In en, this message translates to:
  /// **'Saving into the phone\'s Pictures needs Android 10 or later.'**
  String get photoSaveTooOldCause;

  /// The fix that goes with 'photoSaveTooOldCause'.
  ///
  /// In en, this message translates to:
  /// **'Use Share and pick an app that keeps files.'**
  String get photoSaveTooOldFix;

  /// Announced at the top of the phone when Copy in the full-screen photo's ⋮ failed; the tap opens the cause and the fix.
  ///
  /// In en, this message translates to:
  /// **'The photo was not copied.'**
  String get photoCopyFailed;

  /// Title of the dialog behind 'photoCopyFailed'.
  ///
  /// In en, this message translates to:
  /// **'Photo not copied'**
  String get photoCopyFailedTitle;

  /// The cause in the dialog behind 'photoCopyFailed'.
  ///
  /// In en, this message translates to:
  /// **'The phone\'s clipboard did not take the picture.'**
  String get photoCopyFailedCause;

  /// The fix in the dialog behind 'photoCopyFailed'.
  ///
  /// In en, this message translates to:
  /// **'Use Share to hand it to the other app instead.'**
  String get photoCopyFailedFix;

  /// Announced at the top of the phone when Share in the full-screen photo's ⋮ failed; the tap opens the cause and the fix.
  ///
  /// In en, this message translates to:
  /// **'The photo was not shared.'**
  String get photoShareFailed;

  /// Title of the dialog behind 'photoShareFailed'.
  ///
  /// In en, this message translates to:
  /// **'Photo not shared'**
  String get photoShareFailedTitle;

  /// The cause in the dialog behind 'photoShareFailed' when no app takes a picture.
  ///
  /// In en, this message translates to:
  /// **'No app here can take the photo.'**
  String get photoShareNoAppCause;

  /// The fix that goes with 'photoShareNoAppCause'.
  ///
  /// In en, this message translates to:
  /// **'Install a messenger or a gallery app, then share it again.'**
  String get photoShareNoAppFix;

  /// The cause in the dialogs behind 'photoSaveFailed', 'photoCopyFailed' and 'photoShareFailed' when the file handed on could not be written.
  ///
  /// In en, this message translates to:
  /// **'The photo\'s file could not be written on this phone.'**
  String get photoNotWrittenCause;

  /// Title of the phone's page of the Imports, opened by 'dashboardImports' (obf-1096, obf-1314; CONTEXT.md: Import).
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get settingsImport;

  /// A line Settings shows only while its search finds the Imports (obf-1096, obf-1314); its tap opens the page of the Imports, which the Dashboard's button 'dashboardImports' opens.
  ///
  /// In en, this message translates to:
  /// **'The button Imports is on the Dashboard'**
  String get settingsImportMoved;

  /// Row of the Imports page (obf-1096) that opens the system's folder picker for an Import.
  ///
  /// In en, this message translates to:
  /// **'Import a folder'**
  String get importFolder;

  /// Subtitle of 'importFolder'.
  ///
  /// In en, this message translates to:
  /// **'Each Markdown, text, AsciiDoc, Org, reStructuredText or HTML file in it becomes a Note in a new Area, dated when the file was last changed.'**
  String get importFolderDetail;

  /// Subtitle of 'importFolder' while the picked folder's files are read and imported.
  ///
  /// In en, this message translates to:
  /// **'Reading the folder…'**
  String get importReading;

  /// Name of the new Area an Import makes, after the picked folder's name. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'From {folder}'**
  String importAreaName(String folder);

  /// Announced after an Import that made Notes; the tap opens the dialog with what went where. Carries no values (UI laws). Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Import finished.'**
  String get importFinished;

  /// First line in the dialog behind 'importFinished'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Note went into the new Area {area}.} other{{count} Notes went into the new Area {area}.}}'**
  String importFinishedNotes(int count, String area);

  /// In the dialog behind 'importFinished' when files were skipped, above 'importSkippedDetails'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file was skipped:} other{{count} files were skipped:}}'**
  String importFinishedSkipped(int count);

  /// Button in the dialog behind 'importFinished' that opens the new Area. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Open the Area'**
  String get importOpenArea;

  /// Announced when an Import found nothing to make Notes of; the tap opens the dialog with the cause and the fix. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'No file found to import.'**
  String get importNothing;

  /// Title of the dialog behind 'importNothing'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Nothing imported'**
  String get importNothingTitle;

  /// The cause in the dialog behind 'importNothing'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'The folder and its folders hold no Markdown file (.md, .markdown), text file (.txt), AsciiDoc file (.adoc, .asciidoc, .asc), Org file (.org), reStructuredText file (.rst) or HTML file (.html, .htm) that could be taken; other files and files that are too large are skipped.'**
  String get importNothingCause;

  /// The fix in the dialog behind 'importNothing'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Pick the folder the notes lie in. Nothing was changed.'**
  String get importNothingFix;

  /// The details in the dialog behind 'importNothing': the folder and the files skipped. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Folder: {folder}\nOther files: {notText}\nToo large: {tooLarge}'**
  String importSkippedDetails(String folder, int notText, int tooLarge);

  /// Announced when the picked folder or one of its files could not be read; the tap opens the dialog with the cause and the fix. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'The folder could not be imported.'**
  String get importFailed;

  /// Title of the dialog behind 'importFailed'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Import failed'**
  String get importFailedTitle;

  /// The cause in the dialog behind 'importFailed'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'The folder or one of its files could not be read.'**
  String get importFailedCause;

  /// The fix in the dialog behind 'importFailed' on the phone.
  ///
  /// In en, this message translates to:
  /// **'Nothing was imported. Copy the folder onto the phone and import it from there.'**
  String get importFailedFix;

  /// Row of the Imports page under 'importFolder' that imports a Google Takeout export of Google Keep (ADR 0036); also the title of the dialog behind it. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Import from Google Keep'**
  String get importKeep;

  /// Subtitle of 'importKeep'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'The notes, lists and photos of a Google Takeout export become Notes in a new Area, dated when they were made in Keep.'**
  String get importKeepDetail;

  /// Subtitle of 'importKeep' while the picked export is read and imported. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Reading the export…'**
  String get importKeepReading;

  /// The question in the dialog behind 'importKeep', above 'importKeepZip' and 'importKeepFolder'.
  ///
  /// In en, this message translates to:
  /// **'Is the Takeout export a zip file, or a folder unpacked from it?'**
  String get importKeepAsk;

  /// Button in the dialog behind 'importKeep' that opens the system's file picker for the Takeout zip.
  ///
  /// In en, this message translates to:
  /// **'Zip file'**
  String get importKeepZip;

  /// Button in the dialog behind 'importKeep' that opens the system's folder picker for the unpacked Takeout export.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get importKeepFolder;

  /// Name of the new Area the import from Google Keep makes. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'From Google Keep'**
  String get importKeepAreaName;

  /// In the dialog behind 'importFinished' after an import from Google Keep that made Checklists, under 'importFinishedNotes'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 of them is a Checklist. Checklists stay off the Agenda until you switch them on.} other{{count} of them are Checklists. Checklists stay off the Agenda until you switch them on.}}'**
  String importKeepChecklists(int count);

  /// In the dialog behind 'importFinished' after an import from Google Keep that brought photos. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 photo went into the Area with them.} other{{count} photos went into the Area with them.}}'**
  String importKeepPhotos(int count);

  /// In the dialog behind 'importFinished' after an import from Google Keep that skipped some, above 'importKeepSkippedDetails'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 note or file was skipped:} other{{count} notes or files were skipped:}}'**
  String importKeepSkipped(int count);

  /// What an import from Google Keep skipped, by reason, in the dialogs behind 'importFinished' and 'importKeepNothing'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'In Keep\'s trash: {trashed}\nMissing attachment: {missing}\nNot a photo: {notPhoto}\nToo large: {tooLarge}\nNot text: {notText}'**
  String importKeepSkippedDetails(
    int trashed,
    int missing,
    int notPhoto,
    int tooLarge,
    int notText,
  );

  /// Announced when an import from Google Keep found no note to make a Note of; the tap opens the dialog with the cause and the fix, titled 'importNothingTitle'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'No Keep note found.'**
  String get importKeepNothing;

  /// The cause in the dialog behind 'importKeepNothing'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'The export holds no note of Google Keep that could be taken; notes in Keep\'s trash and files that are too large are skipped.'**
  String get importKeepNothingCause;

  /// The fix in the dialog behind 'importKeepNothing'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Pick the Takeout zip file, or the folder unpacked from it, with the folder Keep inside. Nothing was changed.'**
  String get importKeepNothingFix;

  /// Announced when the picked Google Keep export or one of its files could not be read; the tap opens the dialog with the cause and the fix, titled 'importFailedTitle'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'The export could not be imported.'**
  String get importKeepFailed;

  /// The cause in the dialog behind 'importKeepFailed'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'The zip file or the folder, or one of the files in it, could not be read.'**
  String get importKeepFailedCause;

  /// The fix in the dialog behind 'importKeepFailed' on the phone.
  ///
  /// In en, this message translates to:
  /// **'Nothing was imported. Download the export again, copy it onto the phone and import it from there.'**
  String get importKeepFailedFix;

  /// On the phone's page of a running Import (obf-1061): how many of the Notes it makes are in so far.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{written} of 1 Note} other{{written} of {count} Notes}}'**
  String importWritten(int written, int count);

  /// Under the count on the phone's page of a running Import (obf-1061).
  ///
  /// In en, this message translates to:
  /// **'You can leave this page. The Import goes on beside the app, and the top of the screen says when it is done.'**
  String get importGoesOn;

  /// The question asked on the phone after a folder or Keep export was picked that an earlier Import came from (obf-1078); above 'importFillIn' and 'importAsNew'.
  ///
  /// In en, this message translates to:
  /// **'Fill in the Import of {date} into {area}? Only what that Import did not bring in is added there.'**
  String importFillInAsk(String date, String area);

  /// Answer to 'importFillInAsk': the missing items go into the Area of the earlier Import.
  ///
  /// In en, this message translates to:
  /// **'Fill in'**
  String get importFillIn;

  /// Answer to 'importFillInAsk': a new Area with every item, as a first Import makes.
  ///
  /// In en, this message translates to:
  /// **'Import as new'**
  String get importAsNew;

  /// First line of what an Import that filled in an earlier one made (obf-1078), instead of 'importFinishedNotes'.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Note went into the Area {area}.} other{{count} Notes went into the Area {area}.}}'**
  String importFilledIn(int count, String area);

  /// Under 'importFilledIn': the items the earlier Import made already (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 was imported before and is left out.} other{{count} were imported before and are left out.}}'**
  String importAlready(int count);

  /// What an Import that filled in an earlier one says when nothing was missing (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'Nothing new: {count} already imported'**
  String importNothingNew(int count);

  /// What a screen reader reads for a badge of a Note's setting in the Note editor (#160): the setting's name and its current value.
  ///
  /// In en, this message translates to:
  /// **'{setting}: {value}'**
  String settingBadgeLabel(String setting, String value);

  /// The name of the Note editor's badge that shows where the Note is filed (#160).
  ///
  /// In en, this message translates to:
  /// **'Area and Topic'**
  String get badgePlace;

  /// The name of the Note editor's badge that shows the Note's kind: a plain Note, a Checklist, a Shopping List or a Tally (#160, #188).
  ///
  /// In en, this message translates to:
  /// **'Kind'**
  String get badgeKind;

  /// The kind of a Note of text alone (#188): the value of the kind badge and a choice in its dialog.
  ///
  /// In en, this message translates to:
  /// **'Plain Note'**
  String get kindPlain;

  /// The kind of a Note that keeps a password with its username and addresses (obf-1195): the value of the kind badge, and the name of a Login that has none.
  ///
  /// In en, this message translates to:
  /// **'Login'**
  String get kindLogin;

  /// The kind of a Note that keeps what the person knows of someone (obf-1241): names, birthday, phone numbers, email and postal addresses; the value of the kind badge, and the name of a Person that has none.
  ///
  /// In en, this message translates to:
  /// **'Person'**
  String get kindPerson;

  /// The kind of a Note that is the household book of one account (obf-1245): a currency and its Transactions; the value of the kind badge, and the name of an Account that has none.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get kindAccount;

  /// Title of the dialog that asks for an Account's currency when a Plain Note is made one (obf-1245), and the label of its field.
  ///
  /// In en, this message translates to:
  /// **'Currency'**
  String get accountCurrency;

  /// Under the currency field of a new Account (obf-1245): an example of an ISO 4217 code.
  ///
  /// In en, this message translates to:
  /// **'e.g. EUR'**
  String get accountCurrencyHint;

  /// Under the currency field when what is typed is no currency code (obf-1245): the cause and the fix.
  ///
  /// In en, this message translates to:
  /// **'A currency is three letters; type one such as EUR.'**
  String get accountCurrencyInvalid;

  /// An Account's balance on its card and page (obf-1245), the amount with its currency code, as '1234.50 EUR'.
  ///
  /// In en, this message translates to:
  /// **'Balance {amount}'**
  String accountBalance(String amount);

  /// On an Account's page while more than one Account shows (obf-1245): the label of the balances of all of them added per currency.
  ///
  /// In en, this message translates to:
  /// **'All accounts'**
  String get accountAllAccounts;

  /// Button on an Account's card and page (obf-1245): opens the form of a new Transaction.
  ///
  /// In en, this message translates to:
  /// **'Add transaction'**
  String get accountAddTransaction;

  /// Heading of an Account's Transactions on its card and page (obf-1245).
  ///
  /// In en, this message translates to:
  /// **'Transactions'**
  String get accountTransactions;

  /// Said under the heading Transactions of an Account that has none (obf-1245).
  ///
  /// In en, this message translates to:
  /// **'No transactions yet.'**
  String get accountNoTransactions;

  /// Hint of the search field over an Account's Transactions on its page (obf-1362): it finds them by payee, text, reference, bank details, category and amount.
  ///
  /// In en, this message translates to:
  /// **'Search transactions'**
  String get transactionsSearchHint;

  /// Said in place of an Account's Transactions while its search finds none of them (obf-1362).
  ///
  /// In en, this message translates to:
  /// **'No transaction found'**
  String get transactionsSearchNone;

  /// An Account's older Transactions folded under the latest five, how many (obf-1245); a tap shows or hides them.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 older transaction} other{{count} older transactions}}'**
  String accountOlderTransactions(int count);

  /// An Account's months before the latest, folded under it (obf-1245); a tap shows or hides them.
  ///
  /// In en, this message translates to:
  /// **'Older months'**
  String get accountOlderMonths;

  /// A month of an Account (obf-1245): the sum of the money received, transfers left out.
  ///
  /// In en, this message translates to:
  /// **'Income'**
  String get accountIncome;

  /// A month of an Account (obf-1245): the sum of the money spent, transfers left out.
  ///
  /// In en, this message translates to:
  /// **'Spending'**
  String get accountSpending;

  /// A month of an Account (obf-1245): the sum of its Transactions without a category.
  ///
  /// In en, this message translates to:
  /// **'No category'**
  String get accountNoCategory;

  /// The built-in category of a Transaction that moves money between two of the person's own Accounts (obf-1245); the chip on the Transaction form and its name in the sums.
  ///
  /// In en, this message translates to:
  /// **'Transfer'**
  String get accountTransfer;

  /// Title of the form of a new Transaction (obf-1245).
  ///
  /// In en, this message translates to:
  /// **'New transaction'**
  String get accountNewTransaction;

  /// Title of the form of a Transaction that exists (obf-1245).
  ///
  /// In en, this message translates to:
  /// **'Transaction'**
  String get accountTransaction;

  /// The day a Transaction counts for, on its form (obf-1245).
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get accountDate;

  /// A choice on the Transaction form (obf-1245): money went out of the Account.
  ///
  /// In en, this message translates to:
  /// **'Spent'**
  String get accountSpent;

  /// A choice on the Transaction form (obf-1245): money came into the Account.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get accountReceived;

  /// The amount of a Transaction on its form (obf-1245), without a sign.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get accountAmount;

  /// Under the amount of a Transaction when it is empty or no amount in the Account's currency (obf-1245): the cause and the fix, with an example in the currency.
  ///
  /// In en, this message translates to:
  /// **'Not an amount; type one such as {example}.'**
  String accountAmountInvalid(String example);

  /// Who got or gave the money of a Transaction, on its form (obf-1245).
  ///
  /// In en, this message translates to:
  /// **'Payee'**
  String get accountPayee;

  /// The category of a Transaction, on its form (obf-1245).
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get accountCategory;

  /// One line of text of a Transaction, on its form (obf-1245).
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get accountText;

  /// Announced after a Transaction was deleted without asking (obf-1245); its tap restores it.
  ///
  /// In en, this message translates to:
  /// **'Transaction deleted'**
  String get undoTransactionDeleted;

  /// Heading of the row of a Person's picture in the Note editor, one of the Note's photos (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Picture'**
  String get personNotePicture;

  /// Screen-reader label and tooltip of one of the Note's photos in a Person's Picture row: a tap makes it the Person's picture (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Use as picture'**
  String get personNoteUsePicture;

  /// Label of the field of a Person's titles before the name, such as Dr. (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Prefix'**
  String get personNotePrefix;

  /// Label of the field of a Person's given name (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Given name'**
  String get personNoteGivenName;

  /// Label of the field of a Person's further given names (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Middle name'**
  String get personNoteMiddleName;

  /// Label of the field of a Person's family name (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Family name'**
  String get personNoteFamilyName;

  /// Label of the field of what follows a Person's name, such as Jr. (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Suffix'**
  String get personNoteSuffix;

  /// Heading of a Person's birthday, typed as a day, a month and a year that may stay empty (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Birthday'**
  String get personNoteBirthday;

  /// Label of the field of the day of a Person's birthday (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get personNoteDay;

  /// Label of the field of the month of a Person's birthday, 1 to 12 (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get personNoteMonth;

  /// Label of the field of the year of a Person's birthday, which may stay empty (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Year'**
  String get personNoteYear;

  /// A Person's birthday without its year in words (obf-1241), the year following after a space where known: "3 May"; German "3. Mai".
  ///
  /// In en, this message translates to:
  /// **'{day} {month}'**
  String personNoteDayMonth(int day, String month);

  /// Shown under a Person's birthday when the day, month and year typed are no day of the calendar; nothing is written (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'There is no such day: the birthday stays as it was.'**
  String get personNoteNoSuchDay;

  /// Heading of a Person's phone numbers (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Phone numbers'**
  String get personNotePhones;

  /// Heading of a Person's email addresses (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Email addresses'**
  String get personNoteEmails;

  /// Heading of a Person's postal addresses (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Postal addresses'**
  String get personNoteAddresses;

  /// Label of the field of what a Person's phone number, email or postal address is for (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Label'**
  String get personNoteLabel;

  /// Hint in the field of what a Person's phone number, email or postal address is for (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'e.g. mobile / home / work'**
  String get personNoteLabelHint;

  /// Label of the field of one of a Person's phone numbers (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Phone number'**
  String get personNotePhone;

  /// Label of the field of one of a Person's email addresses (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Email address'**
  String get personNoteEmail;

  /// Label of the field of the street of a Person's postal address, one or more lines (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Street'**
  String get personNoteStreet;

  /// Label of the field of the postal code of a Person's postal address (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Postal code'**
  String get personNotePostalCode;

  /// Label of the field of the city or town of a Person's postal address (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'City'**
  String get personNoteCity;

  /// Label of the field of the region or state of a Person's postal address (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Region'**
  String get personNoteRegion;

  /// Label of the field of the country of a Person's postal address (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Country'**
  String get personNoteCountry;

  /// Button under a Person's phone numbers that adds an empty row for one more (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Add phone number'**
  String get personNoteAddPhone;

  /// Button under a Person's email addresses that adds an empty row for one more (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Add email address'**
  String get personNoteAddEmail;

  /// Button under a Person's postal addresses that adds an empty one more (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Add address'**
  String get personNoteAddAddress;

  /// Tooltip and screen-reader label of the icon button beside one of a Person's phone numbers (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Remove phone number'**
  String get personNoteRemovePhone;

  /// Tooltip and screen-reader label of the icon button beside one of a Person's email addresses (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Remove email address'**
  String get personNoteRemoveEmail;

  /// Tooltip and screen-reader label of the icon button beside one of a Person's postal addresses (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Remove address'**
  String get personNoteRemoveAddress;

  /// Label of the field of the company a Person works for (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Company'**
  String get personNoteCompany;

  /// Label of the field of a Person's job title at the company (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Job title'**
  String get personNoteRole;

  /// Label of the field of a Person's web address (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Website'**
  String get personNoteWebsite;

  /// Screen-reader hint of a Person's phone number where it is read: a tap opens the phone app with it (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Call'**
  String get personNoteCall;

  /// Screen-reader hint of a Person's email address where it is read: a tap opens the mail app with it (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Write an email'**
  String get personNoteWriteEmail;

  /// Screen-reader hint of a Person's website where it is read: a tap opens it in the browser (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Open in the browser'**
  String get personNoteOpenWebsite;

  /// Title of the offer after the first Person is made (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'An Area for your people?'**
  String get peopleAreaOfferTitle;

  /// Text of the offer after the first Person is made (obf-1241); the Area is neither locked nor hidden from AI.
  ///
  /// In en, this message translates to:
  /// **'An Area named People keeps your Persons together. This Person moves into it.'**
  String get peopleAreaOfferText;

  /// The button of the offer after the first Person is made that makes the Area People with the Person in it (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'Make People Area'**
  String get peopleAreaMake;

  /// The name of the Area for Persons the app offers when the first Person is made (obf-1241).
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get peopleAreaName;

  /// The label of the one-line field for the name of a Note of a kind, a Checklist, Shopping List or Tally (#188): the first line of its text, shown as its title.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get noteName;

  /// Small text button under the name of a Checklist, Shopping List or Tally without a description in the phone's Note editor (obf-1071): opens the description's field.
  ///
  /// In en, this message translates to:
  /// **'Add a description'**
  String get addADescription;

  /// The label of the field for the description of a Note of a kind (#188): the rest of its text after the name, shown small under it.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get noteDescription;

  /// What a screen reader reads, and the tooltip, for the description of a Note of a kind folded to one line under its name (#188): a tap unfolds it.
  ///
  /// In en, this message translates to:
  /// **'Show the whole description'**
  String get noteDescriptionUnfold;

  /// What a screen reader reads, and the tooltip, for an unfolded description of a Note of a kind (#188): a tap folds it back to one line.
  ///
  /// In en, this message translates to:
  /// **'Fold the description'**
  String get noteDescriptionFold;

  /// The value of a Note editor's badge for a setting that is switched on, such as Show ticks (#160).
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get settingOn;

  /// The value of a Note editor's badge for a setting that is switched off (#160).
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get settingOff;

  /// The heading of the Agenda's section in Settings (#217).
  ///
  /// In en, this message translates to:
  /// **'Agenda'**
  String get settingsAgenda;

  /// The switch in Settings > Agenda that hides what is checked on the Agenda instead of striking it through (#217).
  ///
  /// In en, this message translates to:
  /// **'Hide what\'s checked on the Agenda'**
  String get hideCheckedOnAgenda;

  /// Under the switch hideCheckedOnAgenda on the phone.
  ///
  /// In en, this message translates to:
  /// **'A Done Occurrence, a checked Line and a Session\'s pick with its entry leave the Agenda and the widget at once instead of staying struck through; a group with nothing left goes with them.'**
  String get hideCheckedOnAgendaDetail;

  /// The switch in Settings > Agenda that moves a plain Note to the trash once its only Reminder is checked off (#211); a setting of the person, the same on all of their own Devices.
  ///
  /// In en, this message translates to:
  /// **'Move a Note to the Trash when its one-time Reminder is done'**
  String get trashDoneReminder;

  /// Under the switch trashDoneReminder, on the phone and the desktop.
  ///
  /// In en, this message translates to:
  /// **'Done on a one-time Reminder that is a plain Note\'s only Routine or Reminder moves the Note to the trash with it, wherever you check it off. Lists, Tallies and Sessions stay. The same on all your own Devices; unchecking doesn\'t bring the Note back, the trash does for 30 days.'**
  String get trashDoneReminderDetail;

  /// At the top of the Note editor (#215): an Occurrence of the Note's Routine or Reminder that is due now, with its time ("Due 15:00"), before the Done button.
  ///
  /// In en, this message translates to:
  /// **'Due {when}'**
  String occurrenceDue(String when);

  /// At the top of the Note editor (#215): the latest Missed Occurrence of the Note's Routine or Reminder, with its day and time, before the Done button.
  ///
  /// In en, this message translates to:
  /// **'Missed {when}'**
  String occurrenceMissedAt(String when);

  /// At the top of the Note editor (#215), beside Done for a one-time Reminder: checks it off and moves the Note with it to the trash.
  ///
  /// In en, this message translates to:
  /// **'Done and move to trash'**
  String get doneAndTrash;

  /// The name of the Note editor's badge that shows the format of a Plain Note's text (#213): plain, formatted or code.
  ///
  /// In en, this message translates to:
  /// **'Text format'**
  String get badgeTextFormat;

  /// A value of the text format badge (#213): the text as typed, without formatting.
  ///
  /// In en, this message translates to:
  /// **'Plain text'**
  String get textFormatPlain;

  /// A value of the text format badge (#213): Markdown formatting, as the format bar applies it.
  ///
  /// In en, this message translates to:
  /// **'Formatted text'**
  String get textFormatFormatted;

  /// A value of the text format badge (#213): the whole text as code, in a fixed-width font exactly as written, unwrapped, nothing in it read as a format, a box or a #tag.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get textFormatCode;

  /// Under the Note's text in the Note editor after a paste that looks like a script or code (#213), before the button keepAsCode.
  ///
  /// In en, this message translates to:
  /// **'This looks like code.'**
  String get codePasted;

  /// The button under the Note's text in the Note editor after a paste that looks like code (#213): makes the whole text a Code text.
  ///
  /// In en, this message translates to:
  /// **'Keep as code'**
  String get keepAsCode;

  /// The title of the question after a paste of rich text (HTML from Word, Teams or a web page) into a plain Note's or Section's text in the Note editor (obf-1174): Yes makes the text a formatted one and pastes with the formats, No pastes the words alone.
  ///
  /// In en, this message translates to:
  /// **'Make this a formatted text?'**
  String get richPasteQuestion;

  /// The sentences under richPasteQuestion (obf-1174); 'No' as the app's button no names it.
  ///
  /// In en, this message translates to:
  /// **'What you pasted has formats such as headings, bold, lists or tables. A formatted text keeps them; No pastes the words alone.'**
  String get richPasteBody;

  /// The button under the Note's text in the Note editor while the plain text holds a block of Extracted text that uses a format, read out of a document as Markdown (obf-1235): makes the whole text Formatted text, its words as written.
  ///
  /// In en, this message translates to:
  /// **'Show as formatted text'**
  String get showAsFormattedText;

  /// The heading of the language choice in the text format badge's dialog while Code is picked (obf-1036): the language a Code text is coloured by.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get codeLanguage;

  /// The choice of no language for a Code text (obf-1036): it shows in one colour.
  ///
  /// In en, this message translates to:
  /// **'No language'**
  String get codeLanguageNone;

  /// Line under the title of a Note's History page (#193).
  ///
  /// In en, this message translates to:
  /// **'Every change of this Note, its Amends and its Lines, the newest first.'**
  String get noteHistoryHint;

  /// A Note's History: the Note was captured with the text shown under it.
  ///
  /// In en, this message translates to:
  /// **'Captured'**
  String get noteHistoryCaptured;

  /// A Note's History: the Note's text was changed; the old and the new text show under it.
  ///
  /// In en, this message translates to:
  /// **'Text changed'**
  String get noteHistoryText;

  /// A Note's History: an Amend added a Section, its text under it.
  ///
  /// In en, this message translates to:
  /// **'Amended'**
  String get noteHistoryAmended;

  /// A Note's History: the text of an Amend (a Section) was changed; old and new text under it.
  ///
  /// In en, this message translates to:
  /// **'Amend changed'**
  String get noteHistoryAmendEdited;

  /// A Note's History: another Note was merged into this one, its text under it.
  ///
  /// In en, this message translates to:
  /// **'Note merged in'**
  String get noteHistoryMergedIn;

  /// A Note's History: a Line of a Checklist or Shopping List was added, its text under it.
  ///
  /// In en, this message translates to:
  /// **'Line added'**
  String get noteHistoryLineAdded;

  /// A Note's History: a Line was renamed; old and new text under it.
  ///
  /// In en, this message translates to:
  /// **'Line renamed'**
  String get noteHistoryLineRenamed;

  /// A Note's History: a Line was checked, its text under it.
  ///
  /// In en, this message translates to:
  /// **'Line checked'**
  String get noteHistoryLineChecked;

  /// A Note's History: a Line was unchecked, its text under it.
  ///
  /// In en, this message translates to:
  /// **'Line unchecked'**
  String get noteHistoryLineUnchecked;

  /// A Note's History: a Line was deleted, its text under it.
  ///
  /// In en, this message translates to:
  /// **'Line deleted'**
  String get noteHistoryLineRemoved;

  /// A Note's History: a deleted Line came back, its text under it.
  ///
  /// In en, this message translates to:
  /// **'Line restored'**
  String get noteHistoryLineRestored;

  /// A Note's History: the Note went to the trash.
  ///
  /// In en, this message translates to:
  /// **'Moved to the trash'**
  String get noteHistoryTrashed;

  /// A Note's History: the Note came back from the trash.
  ///
  /// In en, this message translates to:
  /// **'Restored from the trash'**
  String get noteHistoryRestored;

  /// A Note's History: a photo was added.
  ///
  /// In en, this message translates to:
  /// **'Photo added'**
  String get noteHistoryPhotoAdded;

  /// A Note's History: a photo was removed.
  ///
  /// In en, this message translates to:
  /// **'Photo removed'**
  String get noteHistoryPhotoRemoved;

  /// A Note's History: a voice recording was added.
  ///
  /// In en, this message translates to:
  /// **'Recording added'**
  String get noteHistoryRecordingAdded;

  /// A Note's History: a voice recording was removed.
  ///
  /// In en, this message translates to:
  /// **'Recording removed'**
  String get noteHistoryRecordingRemoved;

  /// A Note's History: the Area or Topic the Note was filed into, deleted since.
  ///
  /// In en, this message translates to:
  /// **'An Area or Topic that is gone'**
  String get noteHistoryPlaceGone;

  /// A Note's History: the Area or Topic the Note was filed into lies in a locked Area that is not open now, so its name is not shown.
  ///
  /// In en, this message translates to:
  /// **'A locked Area'**
  String get noteHistoryLocked;

  /// A Note's History: the label of the text before a change.
  ///
  /// In en, this message translates to:
  /// **'Before'**
  String get noteHistoryBefore;

  /// A Note's History: the label of the text after a change.
  ///
  /// In en, this message translates to:
  /// **'After'**
  String get noteHistoryAfter;

  /// A Note's History: writes this old text as the Note's or the Amend's text again, as a new change; nothing is deleted (#193).
  ///
  /// In en, this message translates to:
  /// **'Use this version'**
  String get useThisVersion;

  /// Short message after Use this version (#193).
  ///
  /// In en, this message translates to:
  /// **'The old text is back. The History keeps every version.'**
  String get useThisVersionDone;

  /// The heading of the Simple / Advanced choice on the first start's Starter Set page and in Settings (#197); a setting of the person, the same on all of their own Devices.
  ///
  /// In en, this message translates to:
  /// **'Complexity'**
  String get features;

  /// Under the heading features (#197).
  ///
  /// In en, this message translates to:
  /// **'What you already made stays, either way. The same on all your own Devices; Settings changes it any time.'**
  String get featuresDetail;

  /// The Simple choice of features (#197).
  ///
  /// In en, this message translates to:
  /// **'Simple'**
  String get featuresSimple;

  /// Under featuresSimple (#197): what Simple offers to make.
  ///
  /// In en, this message translates to:
  /// **'Notes, Checklists, Shopping Lists, Reminders and Routines.'**
  String get featuresSimpleDetail;

  /// The Advanced choice of features (#197).
  ///
  /// In en, this message translates to:
  /// **'Advanced'**
  String get featuresAdvanced;

  /// Under featuresAdvanced (#197): what Advanced adds.
  ///
  /// In en, this message translates to:
  /// **'Adds Tallies, Sessions, Frogs, Topics, the format bar and roles in Shared Areas.'**
  String get featuresAdvancedDetail;

  /// The name of the Area the app's own help Notes are filed into (#180); the app's name, the same in every language.
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix'**
  String get helpAreaName;

  /// The name of the help Checklist of steps to try (#180).
  ///
  /// In en, this message translates to:
  /// **'Quick start'**
  String get helpQuickStartTitle;

  /// A Line of the Quick start Checklist (#180, #260): where and how on the phone, the exact place and gesture, up to about 20 words, nothing of Advanced (no Tallies, Sessions, Frogs or Topics).
  ///
  /// In en, this message translates to:
  /// **'Tap Text on the Dashboard, type a thought and tap 1 h.'**
  String get helpQuickStart1;

  /// No description provided for @helpQuickStart2.
  ///
  /// In en, this message translates to:
  /// **'On the Agenda, tap \"1 Unsorted\", then the folder with an arrow under the Note, and pick an Area.'**
  String get helpQuickStart2;

  /// No description provided for @helpQuickStart3.
  ///
  /// In en, this message translates to:
  /// **'Tap Reminder on the Dashboard, type a task, set its time and tap Save.'**
  String get helpQuickStart3;

  /// No description provided for @helpQuickStart4.
  ///
  /// In en, this message translates to:
  /// **'Tap Reminder on the Dashboard, type a habit, pick Every …, set when, and Save.'**
  String get helpQuickStart4;

  /// No description provided for @helpQuickStart5.
  ///
  /// In en, this message translates to:
  /// **'Tap the box in front of this Line to tick it: that is how a Checklist works.'**
  String get helpQuickStart5;

  /// No description provided for @helpQuickStart6.
  ///
  /// In en, this message translates to:
  /// **'Tap Areas on the Dashboard, or swipe left on the Agenda, to search all Notes and open your Areas.'**
  String get helpQuickStart6;

  /// No description provided for @helpQuickStart7.
  ///
  /// In en, this message translates to:
  /// **'Tap Profile on the Dashboard, then \"Back up this Device\" and \"Set up Backups\".'**
  String get helpQuickStart7;

  /// No description provided for @helpQuickStart8.
  ///
  /// In en, this message translates to:
  /// **'Tap Profile on the Dashboard, then \"Sync with another Device\", and scan the code your other Device shows.'**
  String get helpQuickStart8;

  /// The first line of the Quick start's Description (#260), folded under its name: the desktop's way for each step follows, one line each.
  ///
  /// In en, this message translates to:
  /// **'On the desktop (Cmd for Ctrl on macOS):'**
  String get helpQuickStartDesktopTitle;

  /// The desktop's way for the Quick start's Line of the same number (#260), a line of its Description: the step's short name, a colon, then the menus, keys and clicks; nothing of Advanced.
  ///
  /// In en, this message translates to:
  /// **'Capture: File ▸ New Note or Ctrl+N, type, then Ctrl+Enter.'**
  String get helpQuickStartDesktop1;

  /// No description provided for @helpQuickStartDesktop2.
  ///
  /// In en, this message translates to:
  /// **'File: in Unsorted in the sidebar, drag the card onto an Area, or right-click it, File into…, and pick the Area.'**
  String get helpQuickStartDesktop2;

  /// No description provided for @helpQuickStartDesktop3.
  ///
  /// In en, this message translates to:
  /// **'Reminder: click Reminder on the Dashboard, type, set its time and click Save.'**
  String get helpQuickStartDesktop3;

  /// No description provided for @helpQuickStartDesktop4.
  ///
  /// In en, this message translates to:
  /// **'Routine: the same, then Every … and when it repeats.'**
  String get helpQuickStartDesktop4;

  /// No description provided for @helpQuickStartDesktop5.
  ///
  /// In en, this message translates to:
  /// **'Tick: click the box in front of a Line.'**
  String get helpQuickStartDesktop5;

  /// No description provided for @helpQuickStartDesktop6.
  ///
  /// In en, this message translates to:
  /// **'Search and browse: click an Area in the sidebar, or Edit ▸ Find (Ctrl+F).'**
  String get helpQuickStartDesktop6;

  /// No description provided for @helpQuickStartDesktop7.
  ///
  /// In en, this message translates to:
  /// **'Backup: Sync ▸ Backups…, then \"Set up Backups\".'**
  String get helpQuickStartDesktop7;

  /// No description provided for @helpQuickStartDesktop8.
  ///
  /// In en, this message translates to:
  /// **'Sync: Sync ▸ Pair a Device.'**
  String get helpQuickStartDesktop8;

  /// The first line of the Quick start's Description (#261): a numbered link to the place of each step follows, one line each, before the desktop's way.
  ///
  /// In en, this message translates to:
  /// **'Go where each step is done:'**
  String get helpQuickStartPlacesTitle;

  /// The place of the Quick start's step 5, ticking a Line, in its list of places (#261): the Checklist itself, so no link.
  ///
  /// In en, this message translates to:
  /// **'Here, in this Checklist.'**
  String get helpQuickStartPlaceHere;

  /// The last line of the help Note on icons (#261), a link to the user guide's start page.
  ///
  /// In en, this message translates to:
  /// **'Everything else is in the user guide.'**
  String get helpIconsGuide;

  /// The name of the help Note listing the icons with their names and meanings (#180).
  ///
  /// In en, this message translates to:
  /// **'What the icons mean'**
  String get helpIconsTitle;

  /// A group heading of the help Note on icons, and of its picture (#180).
  ///
  /// In en, this message translates to:
  /// **'In a Note\'s badges'**
  String get helpIconsBadges;

  /// No description provided for @helpIconsAgenda.
  ///
  /// In en, this message translates to:
  /// **'On the Agenda'**
  String get helpIconsAgenda;

  /// No description provided for @helpIconsCard.
  ///
  /// In en, this message translates to:
  /// **'On a Note card'**
  String get helpIconsCard;

  /// An icon's name in the help Note on icons (#180); its meaning follows in helpIconKindMeans.
  ///
  /// In en, this message translates to:
  /// **'Kind'**
  String get helpIconKind;

  /// An icon's meaning in the help Note on icons (#180), after its name and a colon.
  ///
  /// In en, this message translates to:
  /// **'a plain Note, Checklist or Shopping List; in Advanced also a Tally or Session.'**
  String get helpIconKindMeans;

  /// No description provided for @helpIconImportance.
  ///
  /// In en, this message translates to:
  /// **'Importance'**
  String get helpIconImportance;

  /// No description provided for @helpIconImportanceMeans.
  ///
  /// In en, this message translates to:
  /// **'how important the Note is.'**
  String get helpIconImportanceMeans;

  /// No description provided for @helpIconPlace.
  ///
  /// In en, this message translates to:
  /// **'Area and Topic'**
  String get helpIconPlace;

  /// No description provided for @helpIconPlaceMeans.
  ///
  /// In en, this message translates to:
  /// **'where the Note is filed; new Topics are made in Advanced.'**
  String get helpIconPlaceMeans;

  /// No description provided for @helpIconCaptured.
  ///
  /// In en, this message translates to:
  /// **'Captured'**
  String get helpIconCaptured;

  /// No description provided for @helpIconCapturedMeans.
  ///
  /// In en, this message translates to:
  /// **'when you captured the Note.'**
  String get helpIconCapturedMeans;

  /// No description provided for @helpIconReminder.
  ///
  /// In en, this message translates to:
  /// **'Reminder'**
  String get helpIconReminder;

  /// No description provided for @helpIconReminderMeans.
  ///
  /// In en, this message translates to:
  /// **'rings once at its time.'**
  String get helpIconReminderMeans;

  /// No description provided for @helpIconRoutine.
  ///
  /// In en, this message translates to:
  /// **'Routine'**
  String get helpIconRoutine;

  /// No description provided for @helpIconRoutineMeans.
  ///
  /// In en, this message translates to:
  /// **'rings again on its days.'**
  String get helpIconRoutineMeans;

  /// No description provided for @helpIconFrog.
  ///
  /// In en, this message translates to:
  /// **'Frog'**
  String get helpIconFrog;

  /// No description provided for @helpIconFrogMeans.
  ///
  /// In en, this message translates to:
  /// **'the Note\'s Frog, open or just eaten; made in Advanced.'**
  String get helpIconFrogMeans;

  /// No description provided for @helpIconAdd.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get helpIconAdd;

  /// No description provided for @helpIconAddMeans.
  ///
  /// In en, this message translates to:
  /// **'gives the Note a Routine or Reminder, in Advanced also a Frog or Session.'**
  String get helpIconAddMeans;

  /// No description provided for @helpIconAllRoutines.
  ///
  /// In en, this message translates to:
  /// **'All Routines and Reminders'**
  String get helpIconAllRoutines;

  /// No description provided for @helpIconAllRoutinesMeans.
  ///
  /// In en, this message translates to:
  /// **'lists every Routine and Reminder.'**
  String get helpIconAllRoutinesMeans;

  /// The Agenda's New Reminder button (obf-1279) in the help Note on icons (#180); its meaning follows in helpIconNewReminderMeans.
  ///
  /// In en, this message translates to:
  /// **'New Reminder'**
  String get helpIconNewReminder;

  /// No description provided for @helpIconNewReminderMeans.
  ///
  /// In en, this message translates to:
  /// **'makes a Reminder with a new Note.'**
  String get helpIconNewReminderMeans;

  /// No description provided for @helpIconNewRoutine.
  ///
  /// In en, this message translates to:
  /// **'New Routine'**
  String get helpIconNewRoutine;

  /// No description provided for @helpIconNewRoutineMeans.
  ///
  /// In en, this message translates to:
  /// **'makes a Routine with a new Note.'**
  String get helpIconNewRoutineMeans;

  /// The Agenda's New Session button (#246, obf-1279) in the help Note on icons (#180); its meaning follows in helpIconNewSessionMeans.
  ///
  /// In en, this message translates to:
  /// **'New Session'**
  String get helpIconNewSession;

  /// No description provided for @helpIconNewSessionMeans.
  ///
  /// In en, this message translates to:
  /// **'makes a Session with a new Note, in Advanced.'**
  String get helpIconNewSessionMeans;

  /// No description provided for @helpIconUnsorted.
  ///
  /// In en, this message translates to:
  /// **'Unsorted'**
  String get helpIconUnsorted;

  /// No description provided for @helpIconUnsortedMeans.
  ///
  /// In en, this message translates to:
  /// **'Notes still to file into an Area.'**
  String get helpIconUnsortedMeans;

  /// No description provided for @helpIconFileInto.
  ///
  /// In en, this message translates to:
  /// **'File into…'**
  String get helpIconFileInto;

  /// No description provided for @helpIconFileIntoMeans.
  ///
  /// In en, this message translates to:
  /// **'moves the Note into an Area or Topic.'**
  String get helpIconFileIntoMeans;

  /// No description provided for @helpIconAlarm.
  ///
  /// In en, this message translates to:
  /// **'Routine or Reminder'**
  String get helpIconAlarm;

  /// No description provided for @helpIconAlarmMeans.
  ///
  /// In en, this message translates to:
  /// **'gives the card\'s Note one, in Advanced also a Frog or Session.'**
  String get helpIconAlarmMeans;

  /// No description provided for @helpIconMerge.
  ///
  /// In en, this message translates to:
  /// **'Merge into…'**
  String get helpIconMerge;

  /// No description provided for @helpIconMergeMeans.
  ///
  /// In en, this message translates to:
  /// **'joins the Note with another one.'**
  String get helpIconMergeMeans;

  /// No description provided for @helpIconMore.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get helpIconMore;

  /// No description provided for @helpIconMoreMeans.
  ///
  /// In en, this message translates to:
  /// **'the card\'s other actions, in Advanced also Make it a Tally.'**
  String get helpIconMoreMeans;

  /// The name of the help Note holding a release's Play notes (#180).
  ///
  /// In en, this message translates to:
  /// **'What\'s new in {version}'**
  String helpWhatsNewTitle(String version);

  /// The heading in a What's new help Note over its links to the guide's sections of the release's new features (obf-1248).
  ///
  /// In en, this message translates to:
  /// **'In the guide'**
  String get helpWhatsNewGuide;

  /// The entry in the menu of an Area, a Topic and a Note that opens the Pack's tree (#164).
  ///
  /// In en, this message translates to:
  /// **'Export as Pack…'**
  String get exportAsPack;

  /// The entry beside 'Export as Pack…' on a Note, a selection, a Topic and an Area that writes their Notes as an AXT file, the open format other small apps read, and opens the share sheet (obf-1145).
  ///
  /// In en, this message translates to:
  /// **'Export as AXT file…'**
  String get exportAsAxt;

  /// Announced when an AXT file could not be written or handed to another app; the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The AXT file was not shared.'**
  String get axtNotSent;

  /// Title of the dialog behind 'axtNotSent'.
  ///
  /// In en, this message translates to:
  /// **'AXT file not shared'**
  String get axtNotSentTitle;

  /// Why an AXT file was not shared: it could not be written.
  ///
  /// In en, this message translates to:
  /// **'The AXT file could not be written.'**
  String get axtNotWrittenCause;

  /// Announced when 'Export as AXT file…' is picked on an Area, Topic or selection without a Note.
  ///
  /// In en, this message translates to:
  /// **'There are no Notes here to put in an AXT file.'**
  String get axtNoNotes;

  /// Title of the page of an AXT file opened with the app, shared to it or picked (obf-1146).
  ///
  /// In en, this message translates to:
  /// **'AXT file'**
  String get axtTitle;

  /// Who an AXT file is from when one of the user's own Devices wrote it.
  ///
  /// In en, this message translates to:
  /// **'From your own Device'**
  String get axtFromOwnDevice;

  /// Who an AXT file is from: the app name its file gives, as the sender says.
  ///
  /// In en, this message translates to:
  /// **'From {app}'**
  String axtFromApp(String app);

  /// Who an AXT file is from when its file gives no app name.
  ///
  /// In en, this message translates to:
  /// **'From an app without a name'**
  String get axtFromNoName;

  /// Under who an AXT file is from: the short fingerprint of the key that signed it, to compare with the sender.
  ///
  /// In en, this message translates to:
  /// **'Key {fingerprint}'**
  String axtKey(String fingerprint);

  /// An AXT record of the type Note, under its title on the page of an AXT file.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get axtTypeNote;

  /// An AXT record of the type Task, under its title on the page of an AXT file.
  ///
  /// In en, this message translates to:
  /// **'Task'**
  String get axtTypeTask;

  /// An AXT record of the type Appointment, under its title on the page of an AXT file.
  ///
  /// In en, this message translates to:
  /// **'Appointment'**
  String get axtTypeAppointment;

  /// A record of an AXT file that has no type, listed as not taken.
  ///
  /// In en, this message translates to:
  /// **'A record without a type, such as a deletion'**
  String get axtNoType;

  /// Heading over the records of an AXT file this app does not take, greyed.
  ///
  /// In en, this message translates to:
  /// **'Not taken'**
  String get axtNotTakenHeading;

  /// Over the button that picks where the records of an AXT file go.
  ///
  /// In en, this message translates to:
  /// **'Take them into'**
  String get axtInto;

  /// The button on the page of an AXT file that makes the ticked records Notes in the place picked.
  ///
  /// In en, this message translates to:
  /// **'Take it'**
  String get axtTake;

  /// On the page of an AXT file that holds no record of a type this app takes.
  ///
  /// In en, this message translates to:
  /// **'Nothing in this file can be taken.'**
  String get axtNothingToTake;

  /// Announced after 'Take it' made Notes of the records of an AXT file.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Note taken} other{{count} Notes taken}}'**
  String axtTaken(int count);

  /// Announced when an AXT file could not be read; the tap shows why.
  ///
  /// In en, this message translates to:
  /// **'The AXT file was not opened.'**
  String get axtNotOpened;

  /// Title of the dialog behind 'axtNotOpened'.
  ///
  /// In en, this message translates to:
  /// **'AXT file not opened'**
  String get axtNotOpenedTitle;

  /// Why an AXT file did not open.
  ///
  /// In en, this message translates to:
  /// **'This file is no AXT file this app can read, or it was changed after it was signed.'**
  String get axtUnreadable;

  /// What to do when an AXT file did not open.
  ///
  /// In en, this message translates to:
  /// **'Ask for the file again, or write it again in the other app.'**
  String get axtSendAgainFix;

  /// Announced when 'Take it' was refused; the tap shows why.
  ///
  /// In en, this message translates to:
  /// **'The records were not taken.'**
  String get axtNotTaken;

  /// Title of the dialog behind 'axtNotTaken'.
  ///
  /// In en, this message translates to:
  /// **'Records not taken'**
  String get axtNotTakenTitle;

  /// Why the records of an AXT file were not taken: the place picked refuses them.
  ///
  /// In en, this message translates to:
  /// **'This Device may not put them there.'**
  String get axtPlaceRefused;

  /// What to do when the records of an AXT file were not taken.
  ///
  /// In en, this message translates to:
  /// **'Pick another place, such as Unsorted, and take them again. Nothing was changed.'**
  String get axtPickAnotherFix;

  /// Under a record of an AXT file that rewrites a Note taken from it before (obf-1147).
  ///
  /// In en, this message translates to:
  /// **'Updates “{note}”'**
  String axtUpdates(String note);

  /// Under a deletion in an AXT file of a record a Note was taken from before (obf-1147).
  ///
  /// In en, this message translates to:
  /// **'Moves “{note}” to the trash'**
  String axtDeletes(String note);

  /// Under an update or deletion that changes nothing, as the user changed the Note since it was taken (obf-1147).
  ///
  /// In en, this message translates to:
  /// **'Kept your change'**
  String get axtKeptChange;

  /// Under 'Not taken': a record of another sender or type under the id a Note was taken under (obf-1147).
  ///
  /// In en, this message translates to:
  /// **'May not change “{note}”'**
  String axtRefusedRecord(String note);

  /// Under 'Not taken': a record no newer than the one the Note was taken from (obf-1147).
  ///
  /// In en, this message translates to:
  /// **'“{note}” has this already'**
  String axtStaleRecord(String note);

  /// Announced after 'Take it' when updates or deletions were among the records taken (obf-1147).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 record taken} other{{count} records taken}}'**
  String axtRecordsTaken(int count);

  /// Announced after 'Take it' when the records were all taken already, as when the same file is taken twice (obf-1147).
  ///
  /// In en, this message translates to:
  /// **'Nothing changed: these records were taken before.'**
  String get axtNothingChanged;

  /// Why the records of an AXT file were not taken, when updates or deletions were ticked (obf-1147).
  ///
  /// In en, this message translates to:
  /// **'This Device may not put them there, or may not change a Note they update.'**
  String get axtChangeRefused;

  /// Title of the page where the user ticks what goes into a Pack (#164).
  ///
  /// In en, this message translates to:
  /// **'Export as Pack'**
  String get packExportTitle;

  /// Ticks every item of a Pack's tree.
  ///
  /// In en, this message translates to:
  /// **'Tick all'**
  String get packTickAll;

  /// Unticks every item of a Pack's tree.
  ///
  /// In en, this message translates to:
  /// **'Untick all'**
  String get packUntickAll;

  /// The Pack's size with what is ticked now, shown live.
  ///
  /// In en, this message translates to:
  /// **'Size: {size}'**
  String packSize(String size);

  /// Tick on the export page: the Pack carries the sender's Profile card and is signed with it (Q462).
  ///
  /// In en, this message translates to:
  /// **'Add my Profile'**
  String get packAddProfile;

  /// Under 'Add my Profile'.
  ///
  /// In en, this message translates to:
  /// **'The receiver sees your name and picture, and can tell nobody changed the Pack.'**
  String get packAddProfileHint;

  /// The button on the export page that writes the Pack and opens the share sheet.
  ///
  /// In en, this message translates to:
  /// **'Share…'**
  String get packShare;

  /// Under the export and import pages' button while no Note is ticked.
  ///
  /// In en, this message translates to:
  /// **'Tick at least one Note.'**
  String get packNothingTicked;

  /// A photo in a Pack's tree, with its size.
  ///
  /// In en, this message translates to:
  /// **'Photo · {size}'**
  String packPhoto(String size);

  /// A voice recording in a Pack's tree, with its size.
  ///
  /// In en, this message translates to:
  /// **'Recording · {size}'**
  String packRecording(String size);

  /// A Photo Text in a Pack's tree, with the start of its text.
  ///
  /// In en, this message translates to:
  /// **'Photo Text: {text}'**
  String packPhotoText(String text);

  /// A Transcript in a Pack's tree, with the start of its text.
  ///
  /// In en, this message translates to:
  /// **'Transcript: {text}'**
  String packTranscript(String text);

  /// A Routine in a Pack's tree, with its schedule.
  ///
  /// In en, this message translates to:
  /// **'Routine: {when}'**
  String packRoutine(String when);

  /// A Reminder in a Pack's tree, with its day and time.
  ///
  /// In en, this message translates to:
  /// **'Reminder: {when}'**
  String packReminder(String when);

  /// A Note's open Frog in a Pack's tree.
  ///
  /// In en, this message translates to:
  /// **'Frog'**
  String get packFrog;

  /// Title of the page showing a Pack that was opened (#164).
  ///
  /// In en, this message translates to:
  /// **'Pack'**
  String get packTitle;

  /// Who a Pack is from, and the badge of a Note added from it without 'Claim as mine' (Q463).
  ///
  /// In en, this message translates to:
  /// **'From {name}'**
  String packFrom(String name);

  /// On an opened Pack with a Profile: keeps the person as a Profile card would.
  ///
  /// In en, this message translates to:
  /// **'Add {name} to People'**
  String packAddPerson(String name);

  /// Tick beside 'Add' on a Pack with a Profile (Q463), on by default.
  ///
  /// In en, this message translates to:
  /// **'Claim as mine'**
  String get packClaim;

  /// Under 'Claim as mine'.
  ///
  /// In en, this message translates to:
  /// **'Unticked, each Note shows who it came from until you remove it.'**
  String get packClaimHint;

  /// The button that adds the ticked Notes of a Pack.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get packAdd;

  /// Announced after 'Add' on a Pack.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Note added} other{{count} Notes added}}'**
  String packAdded(int count);

  /// Put after the name of a new Area from a Pack when an Area has that name: 'Health (Pack)'.
  ///
  /// In en, this message translates to:
  /// **'Pack'**
  String get packSuffix;

  /// The name of the new Area for the Notes of a Pack that were in no Area.
  ///
  /// In en, this message translates to:
  /// **'From a Pack'**
  String get packNoArea;

  /// Announced when a Pack could not be written or no app took it.
  ///
  /// In en, this message translates to:
  /// **'The Pack was not shared.'**
  String get packNotSent;

  /// Title of the dialog behind 'packNotSent'.
  ///
  /// In en, this message translates to:
  /// **'Pack not shared'**
  String get packNotSentTitle;

  /// Why a Pack was not shared: its file could not be written.
  ///
  /// In en, this message translates to:
  /// **'The file for the Pack could not be written.'**
  String get packNotWrittenCause;

  /// Announced when a Pack is refused; the tap shows why.
  ///
  /// In en, this message translates to:
  /// **'The Pack was not opened.'**
  String get packNotOpened;

  /// Title of the dialog behind 'packNotOpened'.
  ///
  /// In en, this message translates to:
  /// **'Pack not opened'**
  String get packNotOpenedTitle;

  /// Why a Pack was not opened: it is damaged, or its signature does not hold.
  ///
  /// In en, this message translates to:
  /// **'This file is no Pack, or it was changed after it was made.'**
  String get packUnreadable;

  /// Why a Pack was not opened (Q471).
  ///
  /// In en, this message translates to:
  /// **'This Pack is from a person you blocked.'**
  String get packFromBlocked;

  /// The fix when a Pack could not be read.
  ///
  /// In en, this message translates to:
  /// **'Ask the person to send it again.'**
  String get packAskAgainFix;

  /// In a Note's menu: removes the badge saying who the Note came from in a Pack.
  ///
  /// In en, this message translates to:
  /// **'Remove “From {name}”'**
  String removePackFrom(String name);

  /// The page in Settings that sends feedback or a bug report to the developer (#214), and its entry there.
  ///
  /// In en, this message translates to:
  /// **'Send feedback'**
  String get feedbackTitle;

  /// Under 'Send feedback' in Settings.
  ///
  /// In en, this message translates to:
  /// **'Tell the developer what happened or what could be better. You see everything before it is sent.'**
  String get feedbackSettingsDetail;

  /// The text field on the Send feedback page.
  ///
  /// In en, this message translates to:
  /// **'What happened / what could be better'**
  String get feedbackTextLabel;

  /// Heading over the ticks of what the feedback carries besides the text.
  ///
  /// In en, this message translates to:
  /// **'What goes along'**
  String get feedbackGoesAlong;

  /// Tick: the app's version goes along, its value under it.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get feedbackVersion;

  /// Tick: the operating system and the device go along, their value under it.
  ///
  /// In en, this message translates to:
  /// **'OS and device'**
  String get feedbackSystem;

  /// Tick: where the app was installed from goes along (Play, F-Droid, APK, Flatpak, Homebrew, Scoop…), its value under it.
  ///
  /// In en, this message translates to:
  /// **'Install method'**
  String get feedbackInstall;

  /// Tick, off at first: the report of the app's last unexpected stop goes along.
  ///
  /// In en, this message translates to:
  /// **'The last crash report'**
  String get feedbackCrash;

  /// Under 'The last crash report' when there is none; the tick is greyed.
  ///
  /// In en, this message translates to:
  /// **'This phone keeps none.'**
  String get feedbackCrashNone;

  /// Under 'The last crash report': when it was written.
  ///
  /// In en, this message translates to:
  /// **'From {date}'**
  String feedbackCrashFrom(String date);

  /// Tick, on at first while there are any: the trace of the last notification taps goes along, what each tap opened, without any Note's text (obf-1039).
  ///
  /// In en, this message translates to:
  /// **'The last notification taps'**
  String get feedbackTaps;

  /// Under 'The last notification taps' when no notification was tapped yet; the tick is greyed.
  ///
  /// In en, this message translates to:
  /// **'None so far.'**
  String get feedbackTapsNone;

  /// Under 'The last notification taps': how many taps are kept; only kinds and ids go along, no Note's text.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 tap, without the Notes\' text} other{{count} taps, without the Notes\' text}}'**
  String feedbackTapsKept(int count);

  /// Tick, off at first: copies of Notes picked in the Pack's tree go along as a Pack file.
  ///
  /// In en, this message translates to:
  /// **'Notes as a Pack'**
  String get feedbackNotes;

  /// Under 'Notes as a Pack' while no Note is picked.
  ///
  /// In en, this message translates to:
  /// **'Pick them in the Pack\'s tree.'**
  String get feedbackNotesHint;

  /// Under 'Notes as a Pack': how many Notes are picked and the Pack's size.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Note} other{{count} Notes}}, {size}'**
  String feedbackNotesPicked(int count, String size);

  /// Button under 'Notes as a Pack' that opens the Pack's tree again.
  ///
  /// In en, this message translates to:
  /// **'Pick the Notes…'**
  String get feedbackPickNotes;

  /// Title of the Pack's tree opened from Send feedback.
  ///
  /// In en, this message translates to:
  /// **'Notes for the feedback'**
  String get feedbackNotesTitle;

  /// Heading over the text the feedback sends, as it is sent.
  ///
  /// In en, this message translates to:
  /// **'Preview: exactly this is sent'**
  String get feedbackPreview;

  /// Under the preview while Notes go along.
  ///
  /// In en, this message translates to:
  /// **'With it, as a file: a Pack of {notes}'**
  String feedbackPackAlong(String notes);

  /// Button on the Send feedback page: opens the mail app with the text to the developer.
  ///
  /// In en, this message translates to:
  /// **'Mail'**
  String get feedbackMail;

  /// Button on the Send feedback page: hands the text and the Pack to the app picked in the share sheet.
  ///
  /// In en, this message translates to:
  /// **'Share…'**
  String get feedbackShare;

  /// Under the buttons of Send feedback while the text field is empty.
  ///
  /// In en, this message translates to:
  /// **'Write what happened first.'**
  String get feedbackTextFirst;

  /// Under the buttons of Send feedback on the phone when the text is longer than a mail link carries.
  ///
  /// In en, this message translates to:
  /// **'Too long for a mail link. Share sends all of it.'**
  String get feedbackTooLongForMail;

  /// Under the buttons of Send feedback on the phone while Notes go along.
  ///
  /// In en, this message translates to:
  /// **'A mail link cannot carry the Pack. Share sends it along: pick your mail app there.'**
  String get feedbackPackNotInMail;

  /// Announced when the feedback's Pack could not be written or no app took it.
  ///
  /// In en, this message translates to:
  /// **'The feedback was not shared.'**
  String get feedbackNotSent;

  /// Title of the dialog behind 'feedbackNotSent'.
  ///
  /// In en, this message translates to:
  /// **'Feedback not shared'**
  String get feedbackNotSentTitle;

  /// At the end of an announcement whose tap undoes what was just done (#268), and the screen reader's hint for that tap.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// Announced after a Note was moved to the trash without asking; its tap brings it back with its Routines and Reminders.
  ///
  /// In en, this message translates to:
  /// **'Moved to the trash'**
  String get undoNoteTrashed;

  /// Announced after a Line of a Checklist or Shopping List was deleted without asking; its tap restores it.
  ///
  /// In en, this message translates to:
  /// **'Line deleted'**
  String get undoLineDeleted;

  /// Announced after a Tally entry was deleted without asking; its tap restores it.
  ///
  /// In en, this message translates to:
  /// **'Entry deleted'**
  String get undoEntryDeleted;

  /// Announced after a Frog was moved to the Trash without asking; its tap restores it.
  ///
  /// In en, this message translates to:
  /// **'Frog moved to the trash'**
  String get undoFrogTrashed;

  /// Announced after a Routine was moved to the Trash without asking; its tap restores it.
  ///
  /// In en, this message translates to:
  /// **'Routine moved to the trash'**
  String get undoRoutineTrashed;

  /// Announced after a Reminder was moved to the Trash without asking; its tap restores it.
  ///
  /// In en, this message translates to:
  /// **'Reminder moved to the trash'**
  String get undoReminderTrashed;

  /// Announced after a Note's “From …” label was removed without asking; its tap brings it back. No name: values never go into an announcement.
  ///
  /// In en, this message translates to:
  /// **'“From” label removed'**
  String get undoPackFromRemoved;

  /// Announced after Not today ▸ Skip in the app (#269); its tap takes the skip back.
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get undoSkipped;

  /// Announced after Not today ▸ Tomorrow in the app (#269); its tap takes it back, and the Occurrence added tomorrow goes.
  ///
  /// In en, this message translates to:
  /// **'The day after instead'**
  String get undoTomorrow;

  /// Folded heading under a Checklist's or Shopping List's Lines in the Note editor: the deleted Lines, each with Restore.
  ///
  /// In en, this message translates to:
  /// **'Removed Lines'**
  String get linesRemoved;

  /// Bar action of a Note list on the phone (#273): shows a box on every card this Device may change, to act on several Notes at once.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get selectNotes;

  /// Screen reader label of the box on a Note card while its list selects (#273).
  ///
  /// In en, this message translates to:
  /// **'Select this Note'**
  String get selectNote;

  /// First bar button while a Note list selects (#273): drops the selection and hides the boxes.
  ///
  /// In en, this message translates to:
  /// **'Stop selecting'**
  String get stopSelecting;

  /// Bar button while a Note list selects on the phone (obf-1206): ticks every card the list shows after its filter and search.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get selectAll;

  /// The same bar button once every card shown is ticked (obf-1206): unticks them all and keeps the boxes.
  ///
  /// In en, this message translates to:
  /// **'Select none'**
  String get selectNone;

  /// Title of a Note list while it selects (#273): how many Notes are selected.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String notesSelected(int count);

  /// Title of the dialog asked when an edit page that cannot be saved as it is is left by Back.
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get leaveDiscardTitle;

  /// No description provided for @leaveDiscardBody.
  ///
  /// In en, this message translates to:
  /// **'It can\'t be saved as it is, so leaving drops it.'**
  String get leaveDiscardBody;

  /// Button of the leave dialog that closes the page without saving.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get leaveDiscard;

  /// Button of the leave dialog that stays on the page.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get leaveKeepEditing;

  /// Title of the card on the Backups page that opens a Backup to take Notes back from it (#285).
  ///
  /// In en, this message translates to:
  /// **'Take Notes back'**
  String get backupOpenTitle;

  /// Text of the card 'backupOpenTitle' on the Backups page.
  ///
  /// In en, this message translates to:
  /// **'Open a Backup to bring Notes back from it, such as a Note deleted for good or an earlier version of a list. They come back as copies in new Areas; nothing else changes.'**
  String get backupOpenIntro;

  /// Button on the Backups page that picks a Backup file to take Notes back from it.
  ///
  /// In en, this message translates to:
  /// **'Open a Backup…'**
  String get backupOpen;

  /// Title of the page that asks for the passphrase or recovery key of a Backup opened to take Notes back.
  ///
  /// In en, this message translates to:
  /// **'Open a Backup'**
  String get backupOpenPageTitle;

  /// Text over the passphrase and recovery key fields when a Backup is opened to take Notes back.
  ///
  /// In en, this message translates to:
  /// **'Open it with your passphrase or with the recovery key from the Recovery Sheet. Nothing is restored: you pick the Notes to take back.'**
  String get backupOpenUnlockIntro;

  /// Button that opens the Backup with the passphrase or recovery key typed.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get backupOpenStart;

  /// Shown beside a spinner while a Backup is opened.
  ///
  /// In en, this message translates to:
  /// **'Opening… this takes a moment.'**
  String get backupOpenWorking;

  /// Announced when a Backup could not be opened to take Notes back; the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The Backup was not opened.'**
  String get backupNotOpened;

  /// Title of the dialog behind 'backupNotOpened'.
  ///
  /// In en, this message translates to:
  /// **'Backup not opened'**
  String get backupNotOpenedTitle;

  /// The fix when a Backup opened to take Notes back is damaged.
  ///
  /// In en, this message translates to:
  /// **'Nothing was changed; try an older Backup.'**
  String get backupOpenDamagedFix;

  /// Text over the tree of a Backup's Notes.
  ///
  /// In en, this message translates to:
  /// **'Tick the Notes to take back. Each comes back as a copy in a new Area, with its files; the Notes on this Device stay as they are.'**
  String get backupNotesHint;

  /// Over the tree of a Backup's Notes when the Notes of locked Areas that are closed now are not shown.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{The Notes of a locked Area are left out until you unlock it.} other{The Notes of {count} locked Areas are left out until you unlock them.}}'**
  String backupNotesLocked(int count);

  /// Button under 'backupNotesLocked': asks for the PIN, opens those locked Areas and shows their Notes in the tree.
  ///
  /// In en, this message translates to:
  /// **'Unlock and show them'**
  String get backupNotesUnlock;

  /// Title of the PIN or biometrics request behind 'backupNotesUnlock'.
  ///
  /// In en, this message translates to:
  /// **'Show the Notes of locked Areas'**
  String get backupNotesUnlockTitle;

  /// Under a Note of a Backup's tree that lay in the Trash when the Backup was made.
  ///
  /// In en, this message translates to:
  /// **'In the Trash'**
  String get backupNoteTrashed;

  /// Put after the name of a new Area from a Backup when an Area has that name: 'Health (Backup)'.
  ///
  /// In en, this message translates to:
  /// **'Backup'**
  String get backupSuffix;

  /// The name of the new Area for the Notes of a Backup that were in no Area.
  ///
  /// In en, this message translates to:
  /// **'From a Backup'**
  String get backupNoArea;

  /// Announced when Add on a Backup's Notes failed; the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The Notes were not added.'**
  String get backupNotesNotAdded;

  /// Title of the dialog behind 'backupNotesNotAdded'.
  ///
  /// In en, this message translates to:
  /// **'Notes not added'**
  String get backupNotesNotAddedTitle;

  /// Why the Notes of a Backup were not added.
  ///
  /// In en, this message translates to:
  /// **'The Backup file changed or could not be read again since it was opened.'**
  String get backupAddDamagedCause;

  /// The fix when the Notes of a Backup were not added.
  ///
  /// In en, this message translates to:
  /// **'Nothing was added; open the Backup again.'**
  String get backupAddDamagedFix;

  /// The title of the tag tree page: every tag (#word) of the Notes by its levels (#267).
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get tagsTitle;

  /// The tag tree page while no Note has a tag.
  ///
  /// In en, this message translates to:
  /// **'No tags yet. A word with # in front in a Note, such as #garden or #life/health, shows here.'**
  String get tagsNone;

  /// How many Notes carry a tag of the tag tree, or a tag below it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Note} other{{count} Notes}}'**
  String tagNotes(int count);

  /// Button beside a tag in the tag tree: shows the tags nested below it, such as #life/health below #life.
  ///
  /// In en, this message translates to:
  /// **'Show the tags below'**
  String get tagUnfold;

  /// Button beside a tag in the tag tree whose tags below show: hides them.
  ///
  /// In en, this message translates to:
  /// **'Hide the tags below'**
  String get tagFold;

  /// The last chip of the row of the most used tags under the Areas list's search field (obf-1074): opens the tag tree, every tag of the Notes by its levels.
  ///
  /// In en, this message translates to:
  /// **'All tags…'**
  String get allTags;

  /// The mark of a Note or an Area that hides it and everything on it from the AI on the user's computer (#267, ADR 0049): a switch in the card's and the Area's menu and a badge in the Note editor; also read by a screen reader for the shield beside a hidden Note or Area.
  ///
  /// In en, this message translates to:
  /// **'Hidden from AI'**
  String get hiddenFromAi;

  /// Value of the Note editor's badge Hidden from AI while the Note has no mark of its own but its Area, or the Note it is merged into, is hidden from AI.
  ///
  /// In en, this message translates to:
  /// **'Off, hidden by its Area'**
  String get hiddenFromAiByArea;

  /// Title of the question shown when something hidden from AI is about to be given to other people: filed into a Shared Area, shared, sent or put into a Pack.
  ///
  /// In en, this message translates to:
  /// **'Hidden from AI'**
  String get hiddenFromAiRefusedTitle;

  /// Text of that question; names are the Notes (their first line) and Areas whose mark is in the way.
  ///
  /// In en, this message translates to:
  /// **'{names}: hidden from AI. What is hidden from AI is not given to other people. Show it to the AI first.'**
  String hiddenFromAiRefusedBody(String names);

  /// Button of that question: takes the marks Hidden from AI off and goes on with filing, sharing, sending or the Pack.
  ///
  /// In en, this message translates to:
  /// **'Show to the AI'**
  String get hiddenFromAiShow;

  /// Capture button and entry of the Agenda's "+" fan: picks files of any kind with the system's file picker and attaches them to the Note (#267).
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get file;

  /// Action in the Add group of the Note editor: picks files with the system's file picker and attaches them to the Note.
  ///
  /// In en, this message translates to:
  /// **'Attach a file…'**
  String get attachFile;

  /// Under an attached file whose text the phone leaves to the user's computer (a PDF of more than 10 pages, or a large file): the computer reads it once it has the file, and the text syncs back.
  ///
  /// In en, this message translates to:
  /// **'The text follows from the computer.'**
  String get attachmentTextFromComputer;

  /// How many pages an attached PDF has, beside its size.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 page} other{{count} pages}}'**
  String attachmentPages(int count);

  /// Screen reader label of an attached file's row: a tap opens it with the system's app.
  ///
  /// In en, this message translates to:
  /// **'Open {name}'**
  String openFile(String name);

  /// Title of the one question before an Attachment of a kind that could run a program opens (#267).
  ///
  /// In en, this message translates to:
  /// **'Open this file?'**
  String get fileRiskTitle;

  /// The question before an Attachment of a kind that could run a program, such as an .exe or a script, opens on the computer (#267).
  ///
  /// In en, this message translates to:
  /// **'\"{file}\" could run a program. Open it anyway?'**
  String fileRiskQuestion(String file);

  /// The question before an Attachment that is an Android app (.apk) opens on the phone (#267).
  ///
  /// In en, this message translates to:
  /// **'\"{file}\" could install an app. Open it anyway?'**
  String fileRiskAppQuestion(String file);

  /// Under that question: the person who added the file, when another person did (#267).
  ///
  /// In en, this message translates to:
  /// **'{person} added it.'**
  String fileRiskAddedBy(String person);

  /// Button of that question that opens the file (#267).
  ///
  /// In en, this message translates to:
  /// **'Open anyway'**
  String get fileRiskOpen;

  /// Announcement at the top when an attached file could not be opened; its tap gives the reason.
  ///
  /// In en, this message translates to:
  /// **'An Attachment was not opened.'**
  String get fileNotOpened;

  /// Title of the details of that announcement.
  ///
  /// In en, this message translates to:
  /// **'Attachment not opened'**
  String get fileNotOpenedTitle;

  /// Why an attached file was not opened: its bytes have not synced to this Device yet.
  ///
  /// In en, this message translates to:
  /// **'The Attachment is not on this Device yet.'**
  String get fileNotHereCause;

  /// The fix for that.
  ///
  /// In en, this message translates to:
  /// **'It comes with the next sync; nothing is lost.'**
  String get fileNotHereFix;

  /// Why an attached file was not opened: no app took it.
  ///
  /// In en, this message translates to:
  /// **'No app on this Device opens files of this kind.'**
  String get fileNoAppCause;

  /// The fix for that.
  ///
  /// In en, this message translates to:
  /// **'Install an app for it, or open the Attachment on the computer.'**
  String get fileNoAppFix;

  /// Announcement at the top when a picked or shared file could not be attached; its tap gives the reason.
  ///
  /// In en, this message translates to:
  /// **'A file was not attached.'**
  String get fileNotAttached;

  /// Title of the details of that announcement.
  ///
  /// In en, this message translates to:
  /// **'File not attached'**
  String get fileNotAttachedTitle;

  /// Why a file was not attached: too large.
  ///
  /// In en, this message translates to:
  /// **'It is larger than 256 MB, the most a file can be.'**
  String get fileTooLargeCause;

  /// Why a file was not attached: its copy could not be read.
  ///
  /// In en, this message translates to:
  /// **'It could not be read on this Device.'**
  String get fileUnreadableCause;

  /// The fix for a file not attached.
  ///
  /// In en, this message translates to:
  /// **'Nothing was written; the file is still where it was.'**
  String get fileNotAttachedFix;

  /// Button under an attached file, and entry of the card's menu: removes the file only; text read out of it stays in the Note's text (ADR 0020, obf-1234).
  ///
  /// In en, this message translates to:
  /// **'Remove Attachment'**
  String get removeFileKeepText;

  /// The question before removing an attached file.
  ///
  /// In en, this message translates to:
  /// **'Remove this Attachment?'**
  String get removeFileQuestion;

  /// Announcement when reading an attached file's text again failed.
  ///
  /// In en, this message translates to:
  /// **'The text of an Attachment could not be read.'**
  String get fileReadAgainFailed;

  /// Title of its details.
  ///
  /// In en, this message translates to:
  /// **'Attachment not read'**
  String get fileReadAgainFailedTitle;

  /// Why the text of a file was not read again.
  ///
  /// In en, this message translates to:
  /// **'This Attachment could not be read on this Device.'**
  String get fileReadAgainCause;

  /// What a Note made from a file alone is called where only its words fit, as in a row or an alarm, when the file has no name.
  ///
  /// In en, this message translates to:
  /// **'Attachment'**
  String get attachment;

  /// When a Note to be filed into a Shared Area, sent or put into a Pack lies in an Area hidden from AI: names the Area and says where its mark comes off; nothing is taken off from here.
  ///
  /// In en, this message translates to:
  /// **'{names}: hidden from AI. A Note in an Area hidden from AI is not given to other people. Take the mark off in the Area\'s menu in the Areas list first.'**
  String hiddenFromAiAreaFirst(String names);

  /// Announcement at the top when a Note captured in an Area hidden from AI was to be filed into a Shared Area: it stays where it was; its tap gives the reason.
  ///
  /// In en, this message translates to:
  /// **'A Note was not filed.'**
  String get captureNotFiledHidden;

  /// Title of the details of that announcement.
  ///
  /// In en, this message translates to:
  /// **'Note not filed'**
  String get captureNotFiledHiddenTitle;

  /// Why the Note was not filed.
  ///
  /// In en, this message translates to:
  /// **'It is hidden from AI, and what is hidden from AI does not go into a Shared Area.'**
  String get captureNotFiledHiddenCause;

  /// The fix for that.
  ///
  /// In en, this message translates to:
  /// **'It stays where it was; take the mark off, then file it.'**
  String get captureNotFiledHiddenFix;

  /// Title of the phone's Ask page and its button on the Dashboard (#267, obf-1192, obf-1276): asks the provider entered on this phone about the Notes.
  ///
  /// In en, this message translates to:
  /// **'Ask'**
  String get phoneAskTitle;

  /// Hint in the Ask page's question field.
  ///
  /// In en, this message translates to:
  /// **'Ask about your Notes'**
  String get phoneAskHint;

  /// Button that sends the question to the provider entered on this phone.
  ///
  /// In en, this message translates to:
  /// **'Ask'**
  String get phoneAskButton;

  /// Tooltip of the Ask page's history button beside the question field, and the title of its page listing the questions asked on this phone, newest first, to pick one into the field.
  ///
  /// In en, this message translates to:
  /// **'Earlier questions'**
  String get phoneAskEarlier;

  /// Bar action of the Ask page that drops the questions asked, for a new one.
  ///
  /// In en, this message translates to:
  /// **'Start over'**
  String get phoneAskStartOver;

  /// The status line under the question while the phone asks its provider (#317, obf-1192), before its model has read a Note.
  ///
  /// In en, this message translates to:
  /// **'Asking {provider}…'**
  String phoneAskAsking(String provider);

  /// The status line under the question while the phone asks its provider (#317, obf-1192): how many Notes its model has read in full so far.
  ///
  /// In en, this message translates to:
  /// **'Asking {provider}… {count, plural, =1{1 Note read} other{{count} Notes read}}'**
  String phoneAskAskingReading(String provider, int count);

  /// Button in the status line under the question (#317): stops waiting for the answer and puts the question back into the field.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get phoneAskStop;

  /// Button under a question not answered (#317): opens the cause, the fix and the full text, with Report.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get phoneAskFailureDetails;

  /// Under the question field while the phone's provider names no model (#317, obf-1192).
  ///
  /// In en, this message translates to:
  /// **'No model is named for Ask on this phone.'**
  String get phoneAskUnreadyModelCause;

  /// Under the question field while the phone's Anthropic provider has no API key (#317, obf-1192).
  ///
  /// In en, this message translates to:
  /// **'{provider} has no API key on this phone.'**
  String phoneAskUnreadyKeyCause(String provider);

  /// Under the question field while the phone's provider address is not https:// nor on this phone or the home network (#317, obf-1192).
  ///
  /// In en, this message translates to:
  /// **'This phone may not ask {provider} at its address.'**
  String phoneAskUnreadyUrlCause(String provider);

  /// Line at the top of the Ask page naming the phone's provider and model (obf-1192).
  ///
  /// In en, this message translates to:
  /// **'Questions go from this phone to {provider}, model {model}. Only what the model finds and reads in your Notes is sent there, never what is Hidden from AI.'**
  String phoneAskSends(String provider, String model);

  /// Heading over the Notes an answer links, each opening its Note.
  ///
  /// In en, this message translates to:
  /// **'From these Notes'**
  String get phoneAskFromNotes;

  /// Heading under the Notes an answer links, over the other Notes the model read in full for this question, each opening its Note (#314).
  ///
  /// In en, this message translates to:
  /// **'Also read'**
  String get phoneAskAlsoRead;

  /// Button that saves the question and its answer as a Note in Unsorted.
  ///
  /// In en, this message translates to:
  /// **'Keep as Note'**
  String get phoneAskKeep;

  /// Shown once the answer was kept; a tap opens the Note.
  ///
  /// In en, this message translates to:
  /// **'Kept as a Note'**
  String get phoneAskKept;

  /// Shown under an answer once Add to Note… added the question and answer to a Note (#316); a tap opens that Note.
  ///
  /// In en, this message translates to:
  /// **'Added to “{title}”'**
  String phoneAskAddedTo(String title);

  /// Announced when Share to an app under an answer could not hand it to another app (#316); the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The answer was not shared.'**
  String get phoneAskNotShared;

  /// Title of the dialog behind 'phoneAskNotShared'.
  ///
  /// In en, this message translates to:
  /// **'Answer not shared'**
  String get phoneAskNotSharedTitle;

  /// Why an answer was not shared: no app takes text (#316). Its fix is 'shareNoAppFix'.
  ///
  /// In en, this message translates to:
  /// **'No app here can take the answer.'**
  String get phoneAskShareNoApp;

  /// Button under each answer of Ask (obf-1193): opens the mail app with a mail to the developer holding the question, the answer, the provider and the model; nothing goes before the user sends it.
  ///
  /// In en, this message translates to:
  /// **'Report answer'**
  String get phoneAskReport;

  /// Announced when Report answer found no mail app to take the mail (obf-1193); the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The answer was not reported.'**
  String get phoneAskNotReported;

  /// Title of the dialog behind 'phoneAskNotReported'.
  ///
  /// In en, this message translates to:
  /// **'Answer not reported'**
  String get phoneAskNotReportedTitle;

  /// Why an answer was not reported: no app takes a mailto: link (obf-1193).
  ///
  /// In en, this message translates to:
  /// **'No mail app here can take the report.'**
  String get phoneAskReportNoApp;

  /// What to do when no mail app took Report answer's mail (obf-1193).
  ///
  /// In en, this message translates to:
  /// **'Install a mail app, then report the answer again.'**
  String get phoneAskReportNoAppFix;

  /// Line under an answer the provider cut off.
  ///
  /// In en, this message translates to:
  /// **'The answer was cut off at its length limit.'**
  String get phoneAskCut;

  /// Line under an answer that linked a Note the model did not read in this question: the link was removed and its words kept (#294).
  ///
  /// In en, this message translates to:
  /// **'A source could not be checked.'**
  String get phoneAskUnchecked;

  /// Why the phone cannot ask its provider yet (obf-1192).
  ///
  /// In en, this message translates to:
  /// **'{provider} is not set up on this phone yet.'**
  String phoneAskUnreadyCause(String provider);

  /// Fix when the phone's provider is not set up.
  ///
  /// In en, this message translates to:
  /// **'Set it up under Provider, the gear at the top of Ask.'**
  String get phoneAskUnreadyFix;

  /// Fix: the phone's provider has no model.
  ///
  /// In en, this message translates to:
  /// **'Name a model under Provider, the gear at the top of Ask.'**
  String get phoneAskUnreadyModel;

  /// Fix: the phone's Anthropic provider has no key.
  ///
  /// In en, this message translates to:
  /// **'Enter the API key under Provider, the gear at the top of Ask.'**
  String get phoneAskUnreadyKey;

  /// Fix: the phone's provider address may not be asked.
  ///
  /// In en, this message translates to:
  /// **'Use an https:// address under Provider, the gear at the top of Ask; http:// only on this phone or the home network.'**
  String get phoneAskUnreadyUrl;

  /// The phone's switch for Ask in Settings, Advanced only (#333); off by default. Ask is the phone's Ask page (phoneAskTitle).
  ///
  /// In en, this message translates to:
  /// **'Ask (experimental)'**
  String get phoneAskSwitch;

  /// Under the switch phoneAskSwitch in the phone's Settings.
  ///
  /// In en, this message translates to:
  /// **'Ask on the Dashboard, which asks the provider you enter here about your Notes, and Address by hand on the Sync page. An address typed before stays, and sync still tries it.'**
  String get phoneAskSwitchDetail;

  /// The ⚙ on the Ask page (obf-1285) and the title of the page it opens (obf-1192): the AI provider this phone's Ask asks, its address, model and API key.
  ///
  /// In en, this message translates to:
  /// **'Provider'**
  String get phoneAskProvider;

  /// Button beside Ask on the Ask page while the phone's provider cannot be asked (obf-1192): opens the page phoneAskProvider.
  ///
  /// In en, this message translates to:
  /// **'Set up provider'**
  String get phoneAskSetUp;

  /// Top of the page phoneAskProvider.
  ///
  /// In en, this message translates to:
  /// **'Ask asks a provider of your choice about your Notes, with your own API key. Old Brain Fix provides no model and no account.'**
  String get phoneAskBotIntro;

  /// Choice of protocol on the page phoneAskProvider: Anthropic's Messages API.
  ///
  /// In en, this message translates to:
  /// **'Anthropic (Claude)'**
  String get phoneAskBotAnthropic;

  /// Choice of protocol on the page phoneAskProvider: an OpenAI-compatible Chat Completions API at a base URL.
  ///
  /// In en, this message translates to:
  /// **'OpenAI-compatible: DeepSeek, OpenRouter, Ollama, LM Studio and others'**
  String get phoneAskBotOpenai;

  /// Field label: the base URL of an OpenAI-compatible provider.
  ///
  /// In en, this message translates to:
  /// **'Base URL'**
  String get phoneAskBotUrl;

  /// Helper line under the base URL field.
  ///
  /// In en, this message translates to:
  /// **'Empty asks Ollama on this phone. A model on your computer is reached by its address on the home network, such as http://192.168.1.20:11434/v1.'**
  String get phoneAskBotUrlDetail;

  /// Error under the base URL field while it may not be asked.
  ///
  /// In en, this message translates to:
  /// **'Use an https:// address; http:// only on this phone or the home network.'**
  String get phoneAskBotUrlBad;

  /// Field label: the model's name.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get phoneAskBotModel;

  /// Hint in the model field of an OpenAI-compatible provider.
  ///
  /// In en, this message translates to:
  /// **'Such as deepseek-chat or llama3.2'**
  String get phoneAskBotModelHint;

  /// Field label: the API key, hidden as it is typed.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get phoneAskBotKey;

  /// Hint in the API key field of an OpenAI-compatible provider.
  ///
  /// In en, this message translates to:
  /// **'None needed for a model on your home network'**
  String get phoneAskBotKeyNone;

  /// Tooltip of the eye button in the API key field: shows the key.
  ///
  /// In en, this message translates to:
  /// **'Show the key'**
  String get phoneAskBotKeyShow;

  /// Tooltip of the eye button in the API key field while the key shows.
  ///
  /// In en, this message translates to:
  /// **'Hide the key'**
  String get phoneAskBotKeyHide;

  /// Line under the API key field.
  ///
  /// In en, this message translates to:
  /// **'The key stays on this phone, in its secure storage: it is not synced and is in no Backup.'**
  String get phoneAskBotKeyStays;

  /// Switch of an OpenAI-compatible provider (#318), off by default.
  ///
  /// In en, this message translates to:
  /// **'Let the model think'**
  String get phoneAskBotThinks;

  /// Under the switch phoneAskBotThinks.
  ///
  /// In en, this message translates to:
  /// **'Off asks the model to answer without thinking first. A model that always thinks, such as qwen3:4b, thinks anyway.'**
  String get phoneAskBotThinksDetail;

  /// Under the setting badges over the Ask page's question field while the Changes badge is On and the provider speaks the OpenAI protocol (obf-1288, obf-1346). OLLAMA_CONTEXT_LENGTH=16384 stays as it is.
  ///
  /// In en, this message translates to:
  /// **'Changes need a context of 16384 tokens or more. For Ollama, start it with OLLAMA_CONTEXT_LENGTH=16384: its default of 4096 cuts the request, and the model then gets nothing done.'**
  String get phoneAskBotChangesContext;

  /// First of two choices side by side over Ask's question field, the active one filled (obf-1419): Ask only reads the Notes and changes none. Phone and desktop.
  ///
  /// In en, this message translates to:
  /// **'Read only'**
  String get phoneAskReadOnly;

  /// Second of two choices side by side over Ask's question field, the active one filled (obf-1419): Ask may change the Notes; each change waits under its answer until accepted. Phone and desktop.
  ///
  /// In en, this message translates to:
  /// **'May change Notes'**
  String get phoneAskMayChange;

  /// Label of the field that ends the list the Ask page's model badge opens (obf-1346): a model's name typed there and sent is asked from then on.
  ///
  /// In en, this message translates to:
  /// **'Other model…'**
  String get phoneAskModelOther;

  /// Value of the Ask page's model badge while no model is named yet (obf-1346).
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get phoneAskModelNoneYet;

  /// Line over the question field while changes of Ask wait elsewhere in the chat than under the newest answer (obf-1418).
  ///
  /// In en, this message translates to:
  /// **'Other changes by Ask wait in this chat'**
  String get phoneAskChangesWaiting;

  /// Button beside phoneAskChangesWaiting: scrolls the chat to those changes (obf-1418).
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get phoneAskChangesShow;

  /// Over Accept, Reject and Inspect under an answer of Ask: how many changes it made (obf-1418).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 change, kept once you accept it} other{{count} changes, kept once you accept them}}'**
  String phoneAskChanged(int count);

  /// Button under an answer of Ask: opens its changes line by line, in the chat (obf-1418).
  ///
  /// In en, this message translates to:
  /// **'Inspect'**
  String get phoneAskInspect;

  /// phoneAskInspect while the changes are open.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get phoneAskInspectClose;

  /// Under a change of Ask cut to its first lines (obf-1418).
  ///
  /// In en, this message translates to:
  /// **'Show all ({count} more lines)'**
  String phoneAskShowAll(int count);

  /// In a change of a text shown line by line: lines left out because they stay the same (obf-1418).
  ///
  /// In en, this message translates to:
  /// **'… {count, plural, =1{1 unchanged line} other{{count} unchanged lines}}'**
  String phoneAskFolded(int count);

  /// Under a change of Ask to something the user edited since (obf-1418).
  ///
  /// In en, this message translates to:
  /// **'You changed this yourself after Ask did. Your edit stays.'**
  String get phoneAskEditStays;

  /// Under Accept and Reject of a change of Ask that needs other ones (obf-1418).
  ///
  /// In en, this message translates to:
  /// **'Accept also keeps: {names}'**
  String phoneAskAlsoAccepts(String names);

  /// Under Accept and Reject of a change of Ask that other ones need (obf-1418).
  ///
  /// In en, this message translates to:
  /// **'Reject also drops: {names}'**
  String phoneAskAlsoRejects(String names);

  /// Heading at the end of the chat over changes no answer of this chat made: of another chat or of a question that failed (obf-1418).
  ///
  /// In en, this message translates to:
  /// **'Other changes by Ask that wait'**
  String get phoneAskOtherChanges;

  /// Button on changes of Ask in the chat: keeps them.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get phoneAskReviewAccept;

  /// Button on changes of Ask in the chat: keeps none of them.
  ///
  /// In en, this message translates to:
  /// **'Reject'**
  String get phoneAskReviewReject;

  /// Announced after Accept on changes of Ask.
  ///
  /// In en, this message translates to:
  /// **'The changes by Ask were kept.'**
  String get phoneAskAccepted;

  /// Announced after Reject on changes of Ask.
  ///
  /// In en, this message translates to:
  /// **'The changes by Ask were rejected; nothing was kept.'**
  String get phoneAskRejected;

  /// Among Ask's changes in the chat (obf-1288): the field where a Note is filed, or a Topic's Area.
  ///
  /// In en, this message translates to:
  /// **'Area or Topic'**
  String get phoneAskFieldPlace;

  /// Among Ask's changes in the chat: the Note a Note is merged into.
  ///
  /// In en, this message translates to:
  /// **'Merged into'**
  String get phoneAskFieldMerged;

  /// In the chat instead of a change of Ask in a locked Area while it is closed.
  ///
  /// In en, this message translates to:
  /// **'In a locked Area'**
  String get phoneAskReviewLocked;

  /// Over a change of Ask in the chat: what kind it is.
  ///
  /// In en, this message translates to:
  /// **'Notes added'**
  String get phoneAskKindNoteAdded;

  /// Over a change of Ask in the chat: what kind it is.
  ///
  /// In en, this message translates to:
  /// **'Notes filed'**
  String get phoneAskKindNoteFiled;

  /// Over a change of Ask in the chat: what kind it is.
  ///
  /// In en, this message translates to:
  /// **'Notes merged'**
  String get phoneAskKindNoteMerged;

  /// Over a change of Ask in the chat: what kind it is.
  ///
  /// In en, this message translates to:
  /// **'Notes moved to the trash'**
  String get phoneAskKindNoteTrashed;

  /// Over a change of Ask in the chat: what kind it is.
  ///
  /// In en, this message translates to:
  /// **'Notes restored'**
  String get phoneAskKindNoteRestored;

  /// Over a change of Ask in the chat: what kind it is.
  ///
  /// In en, this message translates to:
  /// **'Texts changed'**
  String get phoneAskKindNoteText;

  /// Over a change of Ask in the chat: what kind it is.
  ///
  /// In en, this message translates to:
  /// **'Importance changed'**
  String get phoneAskKindNoteImportance;

  /// Over a change of Ask in the chat: what kind it is.
  ///
  /// In en, this message translates to:
  /// **'Checklists and Shopping Lists changed'**
  String get phoneAskKindList;

  /// Over a change of Ask in the chat: what kind it is.
  ///
  /// In en, this message translates to:
  /// **'Logins changed'**
  String get phoneAskKindLogin;

  /// Over a change of Ask in the chat: what kind it is.
  ///
  /// In en, this message translates to:
  /// **'Frogs changed'**
  String get phoneAskKindFrog;

  /// Over a change of Ask in the chat: what kind it is.
  ///
  /// In en, this message translates to:
  /// **'Routines and Reminders changed'**
  String get phoneAskKindRoutine;

  /// Over a change of Ask in the chat: what kind it is.
  ///
  /// In en, this message translates to:
  /// **'Areas and Topics changed'**
  String get phoneAskKindPlace;

  /// Over a change of Ask in the chat: what kind it is.
  ///
  /// In en, this message translates to:
  /// **'Other changes'**
  String get phoneAskKindOther;

  /// Announced at the top when the phone's secure storage did not keep the provider entered; it is used until the app closes.
  ///
  /// In en, this message translates to:
  /// **'The provider could not be kept on this phone.'**
  String get phoneAskBotNotSaved;

  /// Heading of the permission asked on the Ask page before the first question to a provider (App Store guideline 5.1.2(i)).
  ///
  /// In en, this message translates to:
  /// **'Before your first question'**
  String get phoneAskConsentTitle;

  /// Names the third-party AI provider the phone sends the questions to, its model and its address (obf-1192).
  ///
  /// In en, this message translates to:
  /// **'Your questions go from this phone to {provider}, model {model}, at {url}.'**
  String phoneAskConsentIntro(String provider, String model, String url);

  /// Heading over the list of what is sent to the provider.
  ///
  /// In en, this message translates to:
  /// **'What {provider} receives:'**
  String phoneAskConsentWhat(String provider);

  /// What is sent: the question.
  ///
  /// In en, this message translates to:
  /// **'Your question, and the questions and answers before it when you ask on.'**
  String get phoneAskConsentQuestion;

  /// What is sent: names.
  ///
  /// In en, this message translates to:
  /// **'The names of your Areas, Topics and tags.'**
  String get phoneAskConsentNames;

  /// What is sent: Routines and Reminders.
  ///
  /// In en, this message translates to:
  /// **'Your Routines and Reminders with their check-offs, when the model lists them.'**
  String get phoneAskConsentRoutines;

  /// What is sent: search hits.
  ///
  /// In en, this message translates to:
  /// **'The titles and short excerpts of the Notes its searches find.'**
  String get phoneAskConsentFound;

  /// What is sent: Notes read in full.
  ///
  /// In en, this message translates to:
  /// **'The Notes it reads in full, with their Sections, Transcripts, Photo Texts, Attachment Texts and Capture Context (when and where a Note was captured, the calendar event and the Bluetooth device).'**
  String get phoneAskConsentRead;

  /// What is never sent, and who receives nothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing Hidden from AI is sent, not even as a count. {provider} handles what it receives under its own terms; Old Brain Fix and its developer receive nothing.'**
  String phoneAskConsentNever(String provider);

  /// Says that nothing goes without the permission, and when it is asked again.
  ///
  /// In en, this message translates to:
  /// **'Nothing is sent until you allow it. When you enter another provider, address or model, this phone asks you again.'**
  String get phoneAskConsentAgain;

  /// Button that allows questions to the provider named.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get phoneAskAllow;

  /// Title of its details.
  ///
  /// In en, this message translates to:
  /// **'Not answered'**
  String get phoneAskFailedTitle;

  /// Why a question was not answered.
  ///
  /// In en, this message translates to:
  /// **'{provider} refused the API key.'**
  String phoneAskKeyRefused(String provider);

  /// Fix for a refused key.
  ///
  /// In en, this message translates to:
  /// **'Check the API key under Provider, the gear at the top of Ask.'**
  String get phoneAskKeyFix;

  /// Why a question was not answered.
  ///
  /// In en, this message translates to:
  /// **'{provider} answered with an error.'**
  String phoneAskProviderFailed(String provider);

  /// Fix for an error of the provider.
  ///
  /// In en, this message translates to:
  /// **'Check the model\'s name under Provider, the gear at the top of Ask, or ask again later.'**
  String get phoneAskProviderFix;

  /// Why a question was not answered.
  ///
  /// In en, this message translates to:
  /// **'No answer came from {provider}.'**
  String phoneAskNoReply(String provider);

  /// Fix for no reply from the provider.
  ///
  /// In en, this message translates to:
  /// **'Check this phone\'s network and the provider\'s address under Provider, the gear at the top of Ask, then ask again.'**
  String get phoneAskNoReplyFix;

  /// Why a question was not answered.
  ///
  /// In en, this message translates to:
  /// **'The answer from {provider} could not be read.'**
  String phoneAskUnreadable(String provider);

  /// Fix for an unreadable reply.
  ///
  /// In en, this message translates to:
  /// **'Check that the base URL under Provider, the gear at the top of Ask, leads to an OpenAI-compatible API.'**
  String get phoneAskUnreadableFix;

  /// Why a question was not answered.
  ///
  /// In en, this message translates to:
  /// **'The model searched too long without answering.'**
  String get phoneAskTooManyRounds;

  /// Fix for a search too long.
  ///
  /// In en, this message translates to:
  /// **'Ask a narrower question.'**
  String get phoneAskNarrowerFix;

  /// Why a question was not answered.
  ///
  /// In en, this message translates to:
  /// **'The model declined to answer this question.'**
  String get phoneAskRefused;

  /// Fix for a declined question.
  ///
  /// In en, this message translates to:
  /// **'Ask it in other words.'**
  String get phoneAskOtherWordsFix;

  /// Why a question was not answered.
  ///
  /// In en, this message translates to:
  /// **'The question was stopped.'**
  String get phoneAskStopped;

  /// Fix: ask again.
  ///
  /// In en, this message translates to:
  /// **'Ask again.'**
  String get phoneAskAgainFix;

  /// Why a question was not answered: anything else on the way. Its fix is 'phoneAskAgainFix'.
  ///
  /// In en, this message translates to:
  /// **'The question broke off without an answer.'**
  String get phoneAskUnknown;

  /// Field under an own paired Device on the Sync page (#267): an address such as a Tailscale name, tried when the local network does not find it.
  ///
  /// In en, this message translates to:
  /// **'Address by hand'**
  String get handAddressLabel;

  /// Helper line under that field.
  ///
  /// In en, this message translates to:
  /// **'For a VPN such as Tailscale: its name or address there, such as desk.tail1234.ts.net, with :port if needed. Tried when this network does not find it.'**
  String get handAddressHelp;

  /// Error under the field for text that is no address.
  ///
  /// In en, this message translates to:
  /// **'Not an address. Type a name or an IP address, with :port if needed.'**
  String get handAddressInvalid;

  /// Error under the field for a port that is none.
  ///
  /// In en, this message translates to:
  /// **'The port must be a number from 1 to 65535.'**
  String get handAddressBadPort;

  /// At the top of an attached PDF shown full screen (#286): the page shown and how many there are.
  ///
  /// In en, this message translates to:
  /// **'Page {page} of {pages}'**
  String pdfPageOf(int page, int pages);

  /// The entry in the ⋮ of an attached PDF shown full screen (#286) that opens it with the system's app for PDFs.
  ///
  /// In en, this message translates to:
  /// **'Open in another app'**
  String get openInOtherApp;

  /// The title of the Code languages page of the person's own grammars (obf-1037, out of the Settings since obf-1285): files that colour code in more languages.
  ///
  /// In en, this message translates to:
  /// **'Code languages'**
  String get grammarsTitle;

  /// The button under Language in the text format badge's dialog of a Code text (obf-1285) that opens the Code languages page, where grammars of one's own are added.
  ///
  /// In en, this message translates to:
  /// **'Code languages…'**
  String get grammarsOpen;

  /// The line under the heading of the Settings section of the person's own grammars (obf-1037).
  ///
  /// In en, this message translates to:
  /// **'Add a Sublime syntax file (.sublime-syntax) to colour code in another language. It colours code on all your Devices, only for you.'**
  String get grammarsHint;

  /// The button on the Code languages page (obf-1037, obf-1285) that picks a grammar file with the system's picker and adds it.
  ///
  /// In en, this message translates to:
  /// **'Add grammar…'**
  String get grammarAdd;

  /// The line under an added grammar in Settings ▸ Code languages (obf-1037) whose scope is that of a built-in one, which it replaces until it is removed.
  ///
  /// In en, this message translates to:
  /// **'Replaces the built-in grammar for {name}'**
  String grammarInPlaceOf(String name);

  /// The button beside an added grammar in Settings ▸ Code languages (obf-1037): the grammar is gone from all of the person's Devices, a built-in one of its language colours again.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get grammarRemove;

  /// The red line under Add grammar… in Settings ▸ Code languages (obf-1037) when the picked file is refused; nothing was added. The reason is the core's own, in English.
  ///
  /// In en, this message translates to:
  /// **'{file} was not added: {reason}'**
  String grammarRefused(String file, String reason);

  /// The button on a Spotlight's card (obf-1043) that shows the screen's next tip. CONTEXT.md, Spotlight.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get spotNext;

  /// The button on a Spotlight's card (obf-1043) that ends the screen's tour; its other tips count as seen.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get spotSkip;

  /// The button on the last Spotlight of a screen's tour (obf-1043), in place of Next.
  ///
  /// In en, this message translates to:
  /// **'Got it'**
  String get spotDone;

  /// The button on every Spotlight's card (obf-1060) that switches Show tips off at once: no screen of this Device shows a tip until it is switched on again in the Settings.
  ///
  /// In en, this message translates to:
  /// **'No more tips'**
  String get spotNoMoreTips;

  /// The Settings row (obf-1043) that brings back every Spotlight on this Device: each screen explains itself again on its next visit.
  ///
  /// In en, this message translates to:
  /// **'Show tips again'**
  String get settingsShowTips;

  /// Said once Show tips again (obf-1043) was used, on this Device only.
  ///
  /// In en, this message translates to:
  /// **'Each screen shows its tips again.'**
  String get settingsShowTipsDone;

  /// Title of the Settings card (obf-1060) with Show tips and Show tips again. CONTEXT.md, Spotlight.
  ///
  /// In en, this message translates to:
  /// **'Tips'**
  String get settingsTips;

  /// The Settings switch (obf-1060), on by default and kept on this Device: off, no screen shows a Spotlight, a new one neither.
  ///
  /// In en, this message translates to:
  /// **'Show tips'**
  String get settingsTipsSwitch;

  /// The line under Show tips in the Settings (obf-1060).
  ///
  /// In en, this message translates to:
  /// **'Each screen explains its buttons once.'**
  String get settingsTipsSwitchDetail;

  /// A Spotlight (obf-1043) on the Agenda's Today heading: one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Today lists what is due; tick each one off once it is done.'**
  String get spotAgendaToday;

  /// A Spotlight (obf-1043) on the Agenda's Unsorted count: one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Notes not filed yet wait here as Unsorted, to be sorted later.'**
  String get spotAgendaUnsorted;

  /// A Spotlight (obf-1043) on the Agenda's + (obf-1304): one sentence of what it does. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'+ makes a new Reminder or Routine, in Advanced a Session too.'**
  String get spotAgendaAdd;

  /// A Spotlight (obf-1043) on Quiet today in the Agenda's top bar (new in 0.7.0, there since obf-1304): one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Quiet today: nothing rings until midnight, and everything still shows.'**
  String get spotAgendaQuiet;

  /// A Spotlight (obf-1043) on the first folded day's heading on the Agenda (obf-1305): one sentence of what it does. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Tap a day\'s heading to fold or unfold it; later days start folded.'**
  String get spotAgendaFold;

  /// A Spotlight (obf-1043) on the Agenda's Profile picture: one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Your picture opens your Profile, with Settings, Sync and Backups.'**
  String get spotAgendaProfile;

  /// A Spotlight (obf-1043) on the quick note's three Nudge buttons: one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Each button saves the Note, and a Nudge reminds you to sort it then.'**
  String get spotCaptureNudge;

  /// A Spotlight (obf-1043) on the quick note's Open in the editor (obf-1080): one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Open in the editor saves the Note and opens it in the full editor.'**
  String get spotCaptureMore;

  /// The quick note's full-width button under the Nudge buttons (obf-1080): saves the Note and opens it in the Note editor.
  ///
  /// In en, this message translates to:
  /// **'Open in the editor'**
  String get captureOpenInEditor;

  /// A Spotlight (obf-1043) on the Note editor's kind badge: one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'The kind makes this Note a Checklist, a Shopping List and more.'**
  String get spotEditorKind;

  /// A Spotlight (obf-1043) on the Note editor's Area and Topic badge: one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Here you file the Note into an Area or a Topic.'**
  String get spotEditorPlace;

  /// A Spotlight (obf-1043) on the Note editor's + badge, first in its Add group (obf-1073), which holds Remind me… (new in 0.7.0): one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'In +, Remind me… sets up a Reminder or a Routine for this Note.'**
  String get spotEditorRemind;

  /// A Spotlight (obf-1043) on the text format badge of a Code text, where its language is picked (new in 0.7.0): one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Here you also pick the language that colours this Code text.'**
  String get spotEditorCodeLanguage;

  /// A Spotlight (obf-1043) on Linked from at a Note's end (new in 0.7.0): one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Linked from lists the Notes whose links lead to this one.'**
  String get spotEditorLinkedFrom;

  /// A Spotlight (obf-1043) on Add a part in the Note editor's Add group (new in 0.8.0, obf-1072, obf-1073): one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Add a part puts something new under the Note, with its own time.'**
  String get spotEditorAddPart;

  /// A Spotlight (obf-1043) on the search field of an Area or a Topic: one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Search finds the Notes filed here.'**
  String get spotAreaSearch;

  /// A Spotlight (obf-1043) on the + of an Area or a Topic: one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'+ makes a new Note or list, filed right here.'**
  String get spotAreaAdd;

  /// A Spotlight (obf-1043) on the compact view button of a list of Notes: one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'This switches the cards between the compact and the detailed view.'**
  String get spotCardsView;

  /// A Spotlight (obf-1043) on the first card on the Unsorted list: one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Sort each Note: file it into an Area, merge it or set a Reminder.'**
  String get spotUnsortedCard;

  /// A Spotlight (obf-1043) on the Routine editor's schedule sentence: one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Type when it is due, such as “every Monday at 08:00”.'**
  String get spotRoutineSentence;

  /// A Spotlight (obf-1043) on the Routine editor's Add time: one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Add a time of day; without one it is due all day.'**
  String get spotRoutineTimes;

  /// A Spotlight (obf-1043) on the Routine editor's Add heads-up (new in 0.7.0): one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'A heads-up tells you ahead of time, such as 20 min before.'**
  String get spotRoutineHeadsUps;

  /// A Spotlight (obf-1043) on the Routine editor's Ring (obf-1256): what it sets.
  ///
  /// In en, this message translates to:
  /// **'The sound it rings with on Android and the desktop; iPhones keep theirs for now.'**
  String get spotRoutineRing;

  /// A Spotlight (obf-1043) on the Routine editor's Pick a file… and Record (obf-1258): what they make.
  ///
  /// In en, this message translates to:
  /// **'A sound file or recording under 30 seconds for this Routine to ring with.'**
  String get spotRoutineOwnSound;

  /// A Spotlight (obf-1043) on the Routine editor's Save: one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Save keeps the schedule; going back saves it too.'**
  String get spotRoutineSave;

  /// A Spotlight (obf-1043) on the search field of the Settings: one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Search finds any setting by a word in it.'**
  String get spotSettingsSearch;

  /// A Spotlight (obf-1043) on Show tips again in the Settings (new in 0.7.0): one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Show tips again brings back every tip on this Device.'**
  String get spotSettingsShowTips;

  /// A Spotlight (obf-1043) on Simple and Advanced in the Settings: one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Simple or Advanced: Advanced also makes Tallies, Sessions, Frogs and Topics.'**
  String get spotSettingsFeatures;

  /// A Spotlight (obf-1043) on Add grammar… on the Code languages page (new in 0.7.0, out of the Settings since obf-1285): one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Add grammar… colours code in one more language, on all your Devices.'**
  String get spotSettingsGrammar;

  /// A Spotlight (obf-1060) on the Show tips switch in the Settings (new in 0.8.0): one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Switched off, no screen shows a tip; No more tips does the same.'**
  String get spotSettingsTipsSwitch;

  /// A Spotlight (obf-1043) on the Note editor's Favourite badge (new in 1.0.0, obf-1208, obf-1214): one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'With Favourite on, this Note shows in Favourites on the Dashboard.'**
  String get spotEditorFavourite;

  /// A Spotlight (obf-1043) on the Note editor's text in Advanced, whose Format bar shows only while typing (new in 1.0.0: colours, highlights, sizes, images, rings and arrows, covered text and the line kind picker, obf-1181 to obf-1184, obf-1189, obf-1190, obf-1214): one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'While you type, the Format bar above the keyboard colours, covers, draws and adds images.'**
  String get spotEditorFormatBar;

  /// A Spotlight (obf-1043) on a Login's One-time code in the Note editor (new in 1.0.0, obf-1195, obf-1196, obf-1214): one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Scan the site\'s QR code here; the current one-time code then shows, ready to copy.'**
  String get spotEditorLoginCode;

  /// A Spotlight (obf-1043) on Select all in the bar of a list of cards while it selects (new in 1.0.0, obf-1206, obf-1214): one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Select all selects every card this list shows, to act on them at once.'**
  String get spotSelectionAll;

  /// A Spotlight (obf-1043) on Passwords and passkeys in the Settings (obf-1197, obf-1198, obf-1215, obf-1214): one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Here your Logins fill passwords in other apps, and sites save passkeys in them.'**
  String get spotSettingsPasswords;

  /// A Spotlight (obf-1043) on the state line of Passwords and passkeys in the Settings (obf-1263): that Android's Save after a sign-in in another app or the browser puts the password into a Login.
  ///
  /// In en, this message translates to:
  /// **'After a sign-in in another app, Save puts its password into a Login.'**
  String get spotSettingsPasswordsSave;

  /// A Spotlight (obf-1043) on Date format in the Settings under Look (obf-1328): one sentence of what it does. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Writes every date in numbers your way, on all your Devices.'**
  String get spotSettingsDateStyle;

  /// No description provided for @spotSettingsSnoozeLevel.
  ///
  /// In en, this message translates to:
  /// **'Put something off until the evening? Longer Snooze choices spare you snoozing it every hour.'**
  String get spotSettingsSnoozeLevel;

  /// A Spotlight (obf-1043) on the Calendar page's switch Show my calendar's appointments on the Agenda (obf-1248): one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Shows your calendar\'s appointments among your Routines on the Agenda.'**
  String get spotCalendarAgenda;

  /// A Spotlight (obf-1043) on Show as formatted text under the Note's text in the Note editor (obf-1235): one sentence of what it does.
  ///
  /// In en, this message translates to:
  /// **'Shows the text read out of a document with its headings, bold and lists.'**
  String get spotEditorShowFormatted;

  /// A Spotlight (obf-1043) on the Note's text in the Note editor (obf-1174): a paste of rich text keeps its formats.
  ///
  /// In en, this message translates to:
  /// **'Pasted from Word, Teams or a web page, text keeps headings, bold, lists and tables.'**
  String get spotEditorRichPaste;

  /// In the Note editor's top bar (obf-1051): takes back the last change made since it opened.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get editorUndo;

  /// In the Note editor's top bar (obf-1051): makes the last change taken back again.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get editorRedo;

  /// In the Note editor's ⋮ (obf-1051): asks once, then takes back every change made since it opened.
  ///
  /// In en, this message translates to:
  /// **'Revert all changes'**
  String get revertAllChanges;

  /// Title of the question behind 'revertAllChanges'.
  ///
  /// In en, this message translates to:
  /// **'Revert all changes?'**
  String get revertAllQuestion;

  /// Body of the question behind 'revertAllChanges'; two sentences at most.
  ///
  /// In en, this message translates to:
  /// **'The Note goes back to how it was when it was opened. Redo brings the changes back one by one.'**
  String get revertAllBody;

  /// Confirm button of the question behind 'revertAllChanges'.
  ///
  /// In en, this message translates to:
  /// **'Revert'**
  String get revertAllConfirm;

  /// Settings ▸ Capture (obf-1053), this Device only: the title of the choice after how long a pause a voice recording ends on its own; Off by default.
  ///
  /// In en, this message translates to:
  /// **'End a recording after a pause'**
  String get recordingPause;

  /// The detail line under 'recordingPause' in Settings ▸ Capture (obf-1053).
  ///
  /// In en, this message translates to:
  /// **'Ends a voice recording on its own once you have said nothing this long, and keeps it as Stop does. Off: pauses are ignored.'**
  String get recordingPauseDetail;

  /// The option of 'recordingPause' that ignores pauses, the default (obf-1053).
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get recordingPauseOff;

  /// An option of 'recordingPause' (obf-1053): a pause of this many seconds ends a recording.
  ///
  /// In en, this message translates to:
  /// **'{seconds} s'**
  String recordingPauseSeconds(int seconds);

  /// Title of the phone's page listing every job running in the background (obf-1078), and its button on the Dashboard (obf-1306).
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get jobsTitle;

  /// On the page Running while no job runs (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'Nothing runs in the background.'**
  String get jobsNone;

  /// On the page Running: when a job started, as the clock shows it (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'Since {time}'**
  String jobsSince(String time);

  /// Button of a job on the page Running: stops it at its next safe point (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'Abort'**
  String get jobsAbort;

  /// On the page Running in place of Abort once it was pressed, until the job stops (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'Stopping…'**
  String get jobsStopping;

  /// Button on a job of the page Running: holds it where it is, until Resume or the end of the app (obf-1325).
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get jobsPause;

  /// Button on a paused job of the page Running: it goes on where it stopped (obf-1325).
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get jobsResume;

  /// On a job of the page Running that Pause holds (obf-1325).
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get jobsPaused;

  /// On a job of the page Running after Pause, until its step under way ended (obf-1325).
  ///
  /// In en, this message translates to:
  /// **'Pausing…'**
  String get jobsPausing;

  /// Heading over the jobs Abort stopped or paused, on the page Running (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get jobsStopped;

  /// A job on the page Running: this Device syncs with the shared folder or a paired Device (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'Sync with a Device'**
  String get jobsSync;

  /// A sync on the page Running, one row per counterpart: a paired Device by its name, or the shared folder by its Shared Areas and their people, "Family: Anna, Ben" (obf-1324).
  ///
  /// In en, this message translates to:
  /// **'Sync · {who}'**
  String jobsSyncWith(String who);

  /// Under the sync's Abort on the page Running: what Abort does (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'The sync under way ends first. Then there is no sync with it until Sync now or the next start.'**
  String get jobsSyncAbort;

  /// Under a sync Abort stopped, on the page Running (obf-1325).
  ///
  /// In en, this message translates to:
  /// **'Stopped: no sync with it until Sync now or the next start.'**
  String get jobsSyncStopped;

  /// A job on the page Running: the Import of a folder (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'Import of {name}'**
  String jobsImport(String name);

  /// Under an Import's Abort on the page Running (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'The Notes imported so far stay.'**
  String get jobsImportAbort;

  /// On the page Running and the Import's page for an Import Abort stopped: how many of its Notes it made (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'Stopped: {done} of {count} imported'**
  String jobsImportStopped(int done, int count);

  /// Announced at the top once an Import Abort stopped on the page Running has ended (obf-1078); its tap shows what it made.
  ///
  /// In en, this message translates to:
  /// **'Import stopped.'**
  String get jobsImportEnded;

  /// A job on the page Running: Transcripts being made (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'Transcribing recordings'**
  String get jobsTranscripts;

  /// A job on the page Running: Photo Texts being read (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'Reading the text in photos'**
  String get jobsPhotoTexts;

  /// A job on the page Running: Attachment Texts being read (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'Reading attached files'**
  String get jobsAttachmentTexts;

  /// On the page Running: how many of the recordings, photos or files waiting were read (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'{done} of {count}'**
  String jobsRead(int done, int count);

  /// Under the Abort of reading recordings, photos or files on the page Running (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'The one being read ends first. The others wait until the next start.'**
  String get jobsReadAbort;

  /// On the page Running for reading Abort stopped (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'Stopped: the others wait until the next start.'**
  String get jobsReadStopped;

  /// A job on the page Running (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'Downloading the speech model'**
  String get jobsModelDownload;

  /// A job on the page Running: a speech model file of the user's own being copied in (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'Copying the speech model'**
  String get jobsModelCopy;

  /// On the page Running for the speech model's download Abort stopped (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'Stopped. The Settings offer the speech model again.'**
  String get jobsModelStopped;

  /// A job on the page Running (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'Deleting the Area {name}'**
  String jobsAreaDeletion(String name);

  /// Under the Abort of deleting an Area on the page Running (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'The Notes moved so far stay where they went. The Area stays with the others.'**
  String get jobsAreaAbort;

  /// On the page Running for deleting an Area Abort stopped (obf-1078).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Stopped: {moved} of 1 Note moved} other{Stopped: {moved} of {count} Notes moved}}'**
  String jobsAreaStopped(int moved, int count);

  /// A job on the page Running: Empty the trash now (obf-1095).
  ///
  /// In en, this message translates to:
  /// **'Emptying the trash'**
  String get jobsTrashEmptying;

  /// A job on the page Running: a fetch of the Mailbox (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'Fetching Mail'**
  String get jobsMail;

  /// On the page Running: how far a fetch of the Mailbox is (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{done} of 1 Mail} other{{done} of {count} Mails}}'**
  String jobsMailFetched(int done, int count);

  /// Under the Abort of a fetch of the Mailbox on the page Running (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'The Mails taken so far stay Notes; the others stay in the Mailbox for the next fetch.'**
  String get jobsMailAbort;

  /// On the page Running for a fetch of the Mailbox Abort stopped (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Stopped: {done} of 1 Mail fetched} other{Stopped: {done} of {count} Mails fetched}}'**
  String jobsMailStopped(int done, int count);

  /// Screen reader hint on a Login's password shown after a tap (obf-1195): the action of a double tap, read as 'double tap to cover'. Lower case, a verb.
  ///
  /// In en, this message translates to:
  /// **'cover'**
  String get loginCover;

  /// Heading of a Login's addresses in the Note editor (obf-1195): web addresses, domains and Android apps, one a line; also the title of a change of them in a Note's History.
  ///
  /// In en, this message translates to:
  /// **'Addresses'**
  String get loginAddresses;

  /// Help under the field that changes a Login's addresses (obf-1195). 'androidapp://' stays as it is.
  ///
  /// In en, this message translates to:
  /// **'One a line: a web address, a domain or an app as androidapp:// and its package.'**
  String get loginAddressesHint;

  /// Heading of a Login's username in the Note editor (obf-1195); also the title of a change of it in a Note's History.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get loginUsername;

  /// Heading of a Login's password in the Note editor (obf-1195), where it shows covered; also the title of a change of it in a Note's History.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get loginPassword;

  /// Heading of a Login's one-time code (TOTP) in the Note editor (obf-1195, obf-1196), where the current code shows; also the title of the field that takes its link and of a change of it in a Note's History.
  ///
  /// In en, this message translates to:
  /// **'One-time code'**
  String get loginOneTimeCode;

  /// Under 'loginOneTimeCode': the Login holds no one-time code (obf-1195).
  ///
  /// In en, this message translates to:
  /// **'Not set up'**
  String get loginOneTimeCodeNotSet;

  /// Beside a Login's current one-time code (obf-1196), next to a ring that empties: how many seconds the code still holds before the next one shows.
  ///
  /// In en, this message translates to:
  /// **'{seconds} s left'**
  String loginCodeLeft(int seconds);

  /// Under 'loginOneTimeCode' while the Login holds a one-time code link no code is computed of, such as one typed into its text (obf-1196); why shows under it.
  ///
  /// In en, this message translates to:
  /// **'Set up, but no code can be computed from it.'**
  String get loginCodeUnusable;

  /// Button under a Login's one-time code (obf-1196): takes a photo of the QR code the site shows for two-step sign-in and takes its secret.
  ///
  /// In en, this message translates to:
  /// **'Scan QR code'**
  String get loginCodeScan;

  /// Button under a Login's one-time code (obf-1196): reads the QR code in a picture the user picks, such as a screenshot of the site.
  ///
  /// In en, this message translates to:
  /// **'QR code from a picture'**
  String get loginCodePicture;

  /// Button under a Login's one-time code (obf-1196): opens a field to paste the site's otpauth:// link or type its secret. 'Link' as in a web link.
  ///
  /// In en, this message translates to:
  /// **'Paste link'**
  String get loginCodePaste;

  /// Help under the field opened by 'loginCodePaste' (obf-1196). 'otpauth://' stays as it is; the secret is the key in letters and digits sites show beside the QR code.
  ///
  /// In en, this message translates to:
  /// **'The otpauth:// link the site gives, or the secret alone as it shows it.'**
  String get loginCodeHint;

  /// Title of the question before a Login's one-time code is removed (obf-1196).
  ///
  /// In en, this message translates to:
  /// **'Remove the one-time code?'**
  String get loginCodeRemoveTitle;

  /// Text of the question before a Login's one-time code is removed (obf-1196); the buttons are Cancel and Remove.
  ///
  /// In en, this message translates to:
  /// **'This Login no longer shows codes. The site still asks for one when you sign in until two-step sign-in is switched off there. The Note\'s History keeps the old secret.'**
  String get loginCodeRemoveText;

  /// Under a Login's one-time code or its field (obf-1196): what was pasted or scanned is some other address, or a broken link. 'otpauth://' stays as it is.
  ///
  /// In en, this message translates to:
  /// **'This is neither an otpauth:// link nor a secret.'**
  String get loginCodeNotALink;

  /// Under a Login's one-time code or its field (obf-1196): the link is otpauth://hotp/…, which the app does not compute.
  ///
  /// In en, this message translates to:
  /// **'This is a counter-based code (HOTP). Only codes that change with the time (TOTP) are supported.'**
  String get loginCodeCounterBased;

  /// Under a Login's one-time code or its field (obf-1196): the link is neither totp nor hotp. 'otpauth://' stays as it is.
  ///
  /// In en, this message translates to:
  /// **'This otpauth:// link is of a kind no code is computed of.'**
  String get loginCodeUnknownKind;

  /// Under a Login's one-time code or its field (obf-1196): no secret, or one with other characters. 'base32' stays as it is.
  ///
  /// In en, this message translates to:
  /// **'The secret is missing or is not base32: letters A to Z and digits 2 to 7.'**
  String get loginCodeSecret;

  /// Under a Login's one-time code or its field (obf-1196): the link's algorithm is not supported.
  ///
  /// In en, this message translates to:
  /// **'The link names a hash other than SHA1, SHA256 and SHA512.'**
  String get loginCodeAlgorithm;

  /// Under a Login's one-time code or its field (obf-1196): the link's digits are not supported.
  ///
  /// In en, this message translates to:
  /// **'The link asks for codes of other than 6 or 8 digits.'**
  String get loginCodeDigits;

  /// Under a Login's one-time code or its field (obf-1196): the link's period is not supported.
  ///
  /// In en, this message translates to:
  /// **'The link asks for a code to hold other than 1 to 300 seconds.'**
  String get loginCodePeriod;

  /// In a Login's fields in the Note editor while it holds a passkey (obf-1195); nothing more of it shows.
  ///
  /// In en, this message translates to:
  /// **'Has a passkey'**
  String get loginHasPasskey;

  /// In place of a Login's username, password or addresses while it has none (obf-1195).
  ///
  /// In en, this message translates to:
  /// **'Empty'**
  String get loginEmpty;

  /// Button under a Login's username or password (obf-1195): puts it on the clipboard; a password is taken off again after 30 seconds. Also what a tap on its one-time code does, said to a screen reader, the code taken off as the password is (obf-1196, obf-1296).
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get loginCopy;

  /// Button under a Login's addresses, username or password (obf-1195): opens a field to change it.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get loginChange;

  /// Under a Login's password after Copy, or under its one-time code on its page or detailed card after a tap on the code, until the clipboard is cleared (obf-1195, obf-1196, obf-1296).
  ///
  /// In en, this message translates to:
  /// **'Copied. The clipboard is cleared in {seconds} seconds.'**
  String loginCopiedClears(int seconds);

  /// Tooltip of the eye in the field that changes a Login's password, while it hides what is typed (obf-1195).
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get loginShowPassword;

  /// Tooltip of the eye in the field that changes a Login's password, while it shows what is typed (obf-1195).
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get loginHidePassword;

  /// Tooltip of the button beside a Login's password and title of the page that makes a new random password (obf-1195).
  ///
  /// In en, this message translates to:
  /// **'Make a password'**
  String get loginGenerate;

  /// On the page 'loginGenerate': how many characters the password has (obf-1195).
  ///
  /// In en, this message translates to:
  /// **'Length'**
  String get loginGenerateLength;

  /// On the page 'loginGenerate': a switch for letters a to z and A to Z (obf-1195).
  ///
  /// In en, this message translates to:
  /// **'Letters'**
  String get loginGenerateLetters;

  /// On the page 'loginGenerate': a switch for the digits 0 to 9 (obf-1195).
  ///
  /// In en, this message translates to:
  /// **'Digits'**
  String get loginGenerateDigits;

  /// On the page 'loginGenerate': a switch for symbols such as ! # $ % (obf-1195); the symbols show under it.
  ///
  /// In en, this message translates to:
  /// **'Symbols'**
  String get loginGenerateSigns;

  /// On the page 'loginGenerate', above its buttons (obf-1195).
  ///
  /// In en, this message translates to:
  /// **'Using it replaces the password. The old one stays in the Note\'s History.'**
  String get loginGenerateKept;

  /// Button on the page 'loginGenerate': draws a new password by the same rules (obf-1195).
  ///
  /// In en, this message translates to:
  /// **'Make another'**
  String get loginGenerateAgain;

  /// Button on the page 'loginGenerate': sets the password shown as the Login's and closes the page (obf-1195).
  ///
  /// In en, this message translates to:
  /// **'Use this password'**
  String get loginGenerateUse;

  /// Button under the editor's This Note tab of a plain Note, on the phone and the desktop (obf-1287): opens 'makeLoginTitle', which makes a Login of the Note's lines.
  ///
  /// In en, this message translates to:
  /// **'Make a Login…'**
  String get makeLogin;

  /// Title of the dialog that makes a plain Note a Login (obf-1287): its web address, username and password, each picked from the Note's lines or typed, with 'cancel' and 'create'.
  ///
  /// In en, this message translates to:
  /// **'Make a Login'**
  String get makeLoginTitle;

  /// Line under 'makeLoginTitle' (obf-1287).
  ///
  /// In en, this message translates to:
  /// **'Each field offers the lines of this Note. Pick one or type.'**
  String get makeLoginText;

  /// Label of the first field of 'makeLoginTitle' (obf-1287): the Login's web address, picked from the Note's lines or typed.
  ///
  /// In en, this message translates to:
  /// **'Web address'**
  String get makeLoginAddress;

  /// Name of the button beside each field of 'makeLoginTitle' on the desktop, and of its list (obf-1287): the Note's lines to pick from.
  ///
  /// In en, this message translates to:
  /// **'Lines of the Note'**
  String get makeLoginLines;

  /// The name of the Area for passwords the app offers when the first Login is made (obf-1195).
  ///
  /// In en, this message translates to:
  /// **'Passwords'**
  String get passwordsAreaName;

  /// Title of the offer after the first Login is made (obf-1195).
  ///
  /// In en, this message translates to:
  /// **'An Area for your passwords?'**
  String get passwordsAreaOfferTitle;

  /// Text of the offer after the first Login is made (obf-1195).
  ///
  /// In en, this message translates to:
  /// **'An Area named Passwords keeps your Logins together, locked with the Area Lock and hidden from AI. This Login moves into it.'**
  String get passwordsAreaOfferText;

  /// Button of the offer after the first Login is made (obf-1195): makes the Area and files the Login into it.
  ///
  /// In en, this message translates to:
  /// **'Make Passwords Area'**
  String get passwordsAreaMake;

  /// Announcement after 'passwordsAreaMake' where a PIN is set, so the Area Lock is on (obf-1195).
  ///
  /// In en, this message translates to:
  /// **'The Area Passwords is made and locked.'**
  String get passwordsAreaLocked;

  /// Title of the dialog after 'passwordsAreaMake' where no PIN is set (obf-1195).
  ///
  /// In en, this message translates to:
  /// **'Area Passwords made'**
  String get passwordsAreaMadeTitle;

  /// Text of the dialog after 'passwordsAreaMake' where no PIN is set (obf-1195): the Area is not locked, and how to lock it.
  ///
  /// In en, this message translates to:
  /// **'It is hidden from AI but not locked, as no PIN is set yet. To lock it, switch it on under Settings, Privacy, Area Locks: that asks for a new PIN first.'**
  String get passwordsAreaNotLocked;

  /// Row of the Imports page under 'importKeep' that imports the CSV export of a password manager (obf-1199); also the title of its page. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Import passwords'**
  String get importPasswords;

  /// Subtitle of 'importPasswords' (obf-1199). Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Each row of a CSV export of Chrome, Google Password Manager, Apple Passwords, Firefox, Bitwarden or KeePass becomes a Login in a new Area.'**
  String get importPasswordsDetail;

  /// A row of the Imports page (obf-1323): opens the Mailbox page. 'Mail' as in CONTEXT.md.
  ///
  /// In en, this message translates to:
  /// **'Mail'**
  String get importMail;

  /// Subtitle of 'importMail' (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'Mails you forward to a mailbox of your own come in as Notes in the Area Mail.'**
  String get importMailDetail;

  /// Entry of the Area Mail's ⋮ (obf-1323): opens the Mailbox page.
  ///
  /// In en, this message translates to:
  /// **'Mailbox…'**
  String get mailboxMenu;

  /// Title of the Mailbox page (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'Mailbox'**
  String get mailboxTitle;

  /// First text of the Mailbox page (obf-1323). 'Old Brain Fix' is the folder's name and stays as it is.
  ///
  /// In en, this message translates to:
  /// **'Forward the Mails you want to keep to a mailbox with IMAP or POP3. Each Mail fetched becomes a Note in the Area Mail. The setup goes to all your own Devices; each fetches for itself.'**
  String get mailboxIntro;

  /// Heading of the choice between IMAP and POP3 on the Mailbox page (obf-1372).
  ///
  /// In en, this message translates to:
  /// **'How the Mailbox is reached'**
  String get mailboxProtocol;

  /// The IMAP choice on the Mailbox page (obf-1372); the protocol's name, kept as it is.
  ///
  /// In en, this message translates to:
  /// **'IMAP'**
  String get mailboxImap;

  /// The POP3 choice on the Mailbox page (obf-1372); the protocol's name, kept as it is.
  ///
  /// In en, this message translates to:
  /// **'POP3'**
  String get mailboxPop3;

  /// Under the POP3 choice on the Mailbox page (obf-1372).
  ///
  /// In en, this message translates to:
  /// **'Each Mail fetched is deleted from the Mailbox once its Note is kept.'**
  String get mailboxPop3Deletes;

  /// Heading of what becomes of a Mail fetched over IMAP, on the Mailbox page (obf-1372).
  ///
  /// In en, this message translates to:
  /// **'After fetching'**
  String get mailboxAfterFetch;

  /// IMAP: a Mail fetched moves into the Mailbox's folder Old Brain Fix (obf-1372). 'Old Brain Fix' is the folder's name and stays as it is.
  ///
  /// In en, this message translates to:
  /// **'Move into Old Brain Fix'**
  String get mailboxAfterMove;

  /// IMAP: a Mail fetched is deleted from the Mailbox once its Note is kept (obf-1372).
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get mailboxAfterDelete;

  /// Label of the Mailbox page's field for the IMAP server's name (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get mailboxHost;

  /// Hint in the Mailbox page's server field (obf-1323); an example host name.
  ///
  /// In en, this message translates to:
  /// **'imap.example.org'**
  String get mailboxHostHint;

  /// Label of the Mailbox page's port field (obf-1323), 993 at first.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get mailboxPort;

  /// Label of the Mailbox page's username field (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get mailboxUsername;

  /// Label of the Mailbox page's password field (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get mailboxPassword;

  /// Help under the Mailbox page's password field while none is kept (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'An app password, where your provider offers one.'**
  String get mailboxPasswordHelp;

  /// Help under the Mailbox page's password field while one is kept (obf-1323); the password itself is never shown.
  ///
  /// In en, this message translates to:
  /// **'A password is kept. Leave this empty to keep it.'**
  String get mailboxPasswordKept;

  /// Under the Mailbox page's fields when Save refused them (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'Fill in the server and the username; the port is a number from 1 to 65535.'**
  String get mailboxRefused;

  /// Under the Mailbox page's buttons after Save kept the setup (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'Saved.'**
  String get mailboxSaved;

  /// Button of the Mailbox page (obf-1323): saves what was typed, then fetches the Mails at once.
  ///
  /// In en, this message translates to:
  /// **'Fetch now'**
  String get mailboxFetchNow;

  /// The Mailbox page's Fetch now while a fetch runs (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'Fetching…'**
  String get mailboxFetching;

  /// Button of the Mailbox page (obf-1323): asks, then the setup goes from all own Devices. As the desktop names it.
  ///
  /// In en, this message translates to:
  /// **'Remove the Mailbox…'**
  String get mailboxRemove;

  /// Title of the question of 'mailboxRemove' on the Mailbox page (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'Remove the Mailbox?'**
  String get mailboxRemoveTitle;

  /// Text of the question of 'mailboxRemove' (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'No Device of yours fetches from it any more, and its password is forgotten. The Area Mail, its Notes and the Mails in the Mailbox stay.'**
  String get mailboxRemoveAsk;

  /// On the Mailbox page above how the last fetch went (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'Last fetch at {time}'**
  String mailboxLast(String time);

  /// How a fetch of the Mailbox went (obf-1323): nothing came.
  ///
  /// In en, this message translates to:
  /// **'No new Mails.'**
  String get mailFetchedNone;

  /// How a fetch of the Mailbox went (obf-1323): the Mails taken.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Mail became a Note.} other{{count} Mails became Notes.}}'**
  String mailFetchedTaken(int count);

  /// How a fetch of the Mailbox went (obf-1323): Mails an own Device took before, moved all the same.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Mail was a Note already.} other{{count} Mails were Notes already.}}'**
  String mailFetchedHeld(int count);

  /// How a fetch of the Mailbox went (obf-1323): Mails over 25 MiB.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Mail is too large and stays in the Mailbox.} other{{count} Mails are too large and stay in the Mailbox.}}'**
  String mailFetchedTooLarge(int count);

  /// How a fetch of the Mailbox went (obf-1323): Mails that did not read.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Mail could not be read and stays in the Mailbox.} other{{count} Mails could not be read and stay in the Mailbox.}}'**
  String mailFetchedFailed(int count);

  /// How a fetch of the Mailbox went (obf-1323): Mails left for the next one.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Mail waits for the next fetch.} other{{count} Mails wait for the next fetch.}}'**
  String mailFetchedLeft(int count);

  /// How a fetch of the Mailbox went (obf-1323): it failed in the app.
  ///
  /// In en, this message translates to:
  /// **'The fetch failed. The Mails stay in the Mailbox for the next one.'**
  String get mailFetchFailed;

  /// Why a fetch of the Mailbox did not run (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'No Mailbox with a password is set up.'**
  String get mailProblemNotSetUp;

  /// Why a fetch of the Mailbox did not run (obf-1323): the Area Mail became a Shared Area without the right to write.
  ///
  /// In en, this message translates to:
  /// **'This Device may not write in the Area Mail.'**
  String get mailProblemArea;

  /// Why a fetch of the Mailbox ended (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'Cannot reach the server. Check the server, the port and the connection.'**
  String get mailProblemUnreachable;

  /// Why a fetch of the Mailbox ended (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'The server\'s certificate is not trusted.'**
  String get mailProblemCertificate;

  /// Why a fetch of the Mailbox ended (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'The server refused the username or password.'**
  String get mailProblemLogin;

  /// Why a fetch of the Mailbox ended (obf-1323).
  ///
  /// In en, this message translates to:
  /// **'The server refused a command.'**
  String get mailProblemServer;

  /// Under mailProblemLogin or mailProblemServer on the Mailbox page (obf-1399): the mail server's own answer, as it sent it. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'The server says: {said}'**
  String mailServerSaid(String said);

  /// Tooltip of the eye at the end of a field that hides what is typed: a password, a passphrase, a PIN, an API key (obf-1398). Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Show what is typed'**
  String get secretShow;

  /// Tooltip of the eye of secretShow while the field shows what is typed (obf-1398). Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Hide what is typed'**
  String get secretHide;

  /// Subtitle of 'importPasswords' while the picked file is read and imported. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Reading the passwords…'**
  String get importPasswordsReading;

  /// In the dialog behind 'importFinished' after an Import of passwords that skipped rows (obf-1199), above 'importPasswordsSkippedDetails'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 row was skipped:} other{{count} rows were skipped:}}'**
  String importPasswordsSkipped(int count);

  /// What an Import of passwords skipped, by reason (obf-1199), in the dialogs behind 'importFinished' and 'importPasswordsNothing'; never a value of a row. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'No password and no address: {noSecret}\nNot a login, such as a note: {notLogin}'**
  String importPasswordsSkippedDetails(int noSecret, int notLogin);

  /// Announced when an Import of passwords found no row to make a Login of (obf-1199); the tap opens the dialog with the cause and the fix, titled 'importNothingTitle'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'No password found to import.'**
  String get importPasswordsNothing;

  /// The cause in the dialog behind 'importPasswordsNothing'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'The file holds no row with a password or an address; rows of another kind, such as notes, are skipped.'**
  String get importPasswordsNothingCause;

  /// The fix in the dialog behind 'importPasswordsNothing'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Export the passwords again and pick that file. Nothing was changed.'**
  String get importPasswordsNothingFix;

  /// Announced when the file picked for an Import of passwords is no export known here (obf-1199); the tap opens the dialog with the cause and the fix, titled 'importNothingTitle'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'This file is no password export.'**
  String get importPasswordsNotExport;

  /// The cause in the dialog behind 'importPasswordsNotExport'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Its first row names none of the columns that Chrome, Google Password Manager, Apple Passwords, Firefox, Bitwarden, KeePassXC or KeePass write, or it is larger than 16 MB.'**
  String get importPasswordsNotExportCause;

  /// The fix in the dialog behind 'importPasswordsNotExport'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Export the passwords as a CSV file from one of them and pick that file. Nothing was changed.'**
  String get importPasswordsNotExportFix;

  /// Announced when the file picked for an Import of passwords could not be read (obf-1199); the tap opens the dialog with the cause and the fix. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'The passwords could not be imported.'**
  String get importPasswordsFailed;

  /// The cause in the dialog behind 'importPasswordsFailed'. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'The file could not be read.'**
  String get importPasswordsFailedCause;

  /// The fix in the dialog behind 'importPasswordsFailed' on the phone.
  ///
  /// In en, this message translates to:
  /// **'Nothing was imported. Save the file on the phone and import it from there.'**
  String get importPasswordsFailedFix;

  /// Title of the offer after an Import of passwords made its Area (obf-1199).
  ///
  /// In en, this message translates to:
  /// **'Lock this Area and hide it from AI?'**
  String get passwordsImportOfferTitle;

  /// Text of 'passwordsImportOfferTitle' (obf-1199): the Area the Import made, by its name.
  ///
  /// In en, this message translates to:
  /// **'The Area {area} holds the imported Logins. With the Area Lock it opens only with the PIN, and no AI reads it.'**
  String passwordsImportOfferText(String area);

  /// Main button of 'passwordsImportOfferTitle' (obf-1199): hides the Area from AI, gives it the key icon and locks it when a PIN is set.
  ///
  /// In en, this message translates to:
  /// **'Lock and hide'**
  String get passwordsImportOfferMake;

  /// Announced after 'passwordsImportOfferMake' locked the Area (obf-1199).
  ///
  /// In en, this message translates to:
  /// **'The Area is locked and hidden from AI.'**
  String get passwordsImportLocked;

  /// Title of the dialog after 'passwordsImportOfferMake' where no PIN is set (obf-1199), over 'passwordsAreaNotLocked'.
  ///
  /// In en, this message translates to:
  /// **'Area hidden from AI'**
  String get passwordsImportHiddenTitle;

  /// Asked once before an export that holds Logins runs (obf-1200): Send to a person, Share to an app, Copy text, Export as Pack…, Export as AXT file…, Save as Markdown… and Export as vault…. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Include the password and one-time code of 1 Login?} other{Include the passwords and one-time codes of {count} Logins?}}'**
  String loginSecretsTitle(int count);

  /// Body of 'loginSecretsTitle' (obf-1200). Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Without them, a Login goes with its name, username and addresses.'**
  String get loginSecretsText;

  /// The main button of 'loginSecretsTitle', picked at the start (obf-1200): the export goes without the passwords and one-time codes. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get loginSecretsNo;

  /// The other button of 'loginSecretsTitle' (obf-1200): the passwords and one-time codes go along. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Include them'**
  String get loginSecretsInclude;

  /// Title of the Legacy Contacts' card on the Backups page and of their page (obf-1201, ADR 0066).
  ///
  /// In en, this message translates to:
  /// **'Legacy Contacts'**
  String get legacyTitle;

  /// What Legacy Contacts are, on their card on the Backups page (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'People you trust can open your Backups once you are gone, each with a Legacy Sheet of their own and their Device together.'**
  String get backupLegacyIntro;

  /// How many Legacy Contacts are named, on their card on the Backups page (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No Legacy Contact named yet.} =1{1 Legacy Contact named.} other{{count} Legacy Contacts named.}}'**
  String backupLegacyCount(int count);

  /// Button on the Backups page that opens the page 'legacyTitle' (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'Show Legacy Contacts'**
  String get backupLegacyOpen;

  /// The intro of the page 'legacyTitle' (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'A Legacy Contact is a Device of another person. Whenever it syncs with one of your Devices, it receives your newest Backup, sealed again for it, and keeps only the newest. It opens it only together with that person\'s Legacy Sheet, every lock included; neither opens anything alone.'**
  String get legacyIntro;

  /// On the page 'legacyTitle' while Backups are not set up (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'A Legacy copy is made with each Backup, and Backups are not set up yet. Without them, a Legacy Contact receives nothing.'**
  String get legacyNoBackups;

  /// Button under 'legacyNoBackups': goes back to the Backups page, which sets them up (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'Set up Backups'**
  String get legacySetUpBackups;

  /// On the page 'legacyTitle' while the Legacy copy made last is not for the contacts named now (obf-1201); 'Back up now' follows where this Device writes Backups.
  ///
  /// In en, this message translates to:
  /// **'The last Legacy copy was made for other Legacy Contacts than those named now. The next Backup makes a new one.'**
  String get legacyStale;

  /// The main button of the page 'legacyTitle', and the title of the dialog it opens, which lists the Devices that can be named (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'Name a Legacy Contact'**
  String get legacyNameTitle;

  /// Text of the dialog 'legacyNameTitle', over the Devices to pick (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'Their Device receives your newest Backup at every sync and opens it only with the Legacy Sheet you give them.'**
  String get legacyNameText;

  /// Which Device a Legacy Contact is, by the name it was paired under or its key's short code (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'Device: {name}'**
  String legacyDevice(String name);

  /// The name of a Legacy Contact whose person is not kept in People here (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'Unknown person'**
  String get legacyPersonUnknown;

  /// Asked before a Legacy Contact is removed (obf-1201); its main button is 'remove'.
  ///
  /// In en, this message translates to:
  /// **'Remove {name} as a Legacy Contact?'**
  String legacyRemoveTitle(String name);

  /// Text of the dialog 'legacyRemoveTitle' (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'Their Legacy Sheet then opens no Backup made after this. Their Device is told to delete the copy it holds.'**
  String get legacyRemoveText;

  /// How a Legacy Contact's copy stands: no copy made on this Device is for them yet (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'Waiting for the next Backup.'**
  String get legacyWaitingForBackup;

  /// How a Legacy Contact's copy stands: made, not handed to their Device yet (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'Waiting to meet: the copy goes over at the next sync with their Device.'**
  String get legacyWaitingToMeet;

  /// How a Legacy Contact's copy stands: their Device took the newest copy, of the Backup made at {date} (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'Copy sent: the Backup of {date}.'**
  String legacySent(String date);

  /// Heading over a Legacy Contact's Legacy Sheet buttons on the page 'legacyTitle' (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'Legacy Sheet'**
  String get legacySheetTitle;

  /// What a Legacy Contact's Legacy Sheet is for, over its buttons (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'Print it for this person, or save it somewhere safe for them. Its key opens their copy only on their Device.'**
  String get legacySheetIntro;

  /// On the page 'legacyTitle' in place of 'legacyNameTitle' while no Device can be named (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'Only the Devices of people you share an Area with can be named.'**
  String get legacyNoCandidates;

  /// Announced when a Legacy Sheet could not be made or no app took it (obf-1201); the tap shows why and what to do.
  ///
  /// In en, this message translates to:
  /// **'The Legacy Sheet was not printed or shared.'**
  String get legacySheetNotOut;

  /// Title of the dialog behind 'legacySheetNotOut'.
  ///
  /// In en, this message translates to:
  /// **'Legacy Sheet not handed over'**
  String get legacySheetNotOutTitle;

  /// Why the Legacy Sheet did not go out: no app took it (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'No app here can take the Legacy Sheet.'**
  String get legacySheetNoApp;

  /// Why the Legacy Sheet did not go out: its file could not be written (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'The file for the Legacy Sheet could not be written.'**
  String get legacySheetFailedCause;

  /// Title printed on the Legacy Sheet (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix: Legacy Sheet'**
  String get legacySheetPdfTitle;

  /// Under the title of the Legacy Sheet: whose Backups it opens, by their Profile's name (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'From: {name}'**
  String legacySheetFrom(String name);

  /// Under the title of the Legacy Sheet: the Legacy Contact and their Device (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'For: {person}, Device {device}'**
  String legacySheetFor(String person, String device);

  /// The paragraph before the key on the Legacy Sheet (obf-1201); {owner} is the name of the person who made it.
  ///
  /// In en, this message translates to:
  /// **'{owner} named you a Legacy Contact. Your Device receives the newest Backup of {owner} whenever it syncs with one of their Devices. This key and that Device together open it, every lock included; neither opens anything alone. Keep this sheet apart from the Device.'**
  String legacySheetPdfIntro(String owner);

  /// The words over the key on the Legacy Sheet (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'Legacy key'**
  String get legacySheetKey;

  /// What to do with the Legacy Sheet, after its QR code (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'When the time comes, open the Legacy copy of {owner} in Old Brain Fix on that Device, and type this key or scan the QR code.'**
  String legacySheetStepOpen(String owner);

  /// The last paragraph of the Legacy Sheet (obf-1201).
  ///
  /// In en, this message translates to:
  /// **'Should {owner} remove you as a Legacy Contact, this key opens no Backup made after that.'**
  String legacySheetStepRemoved(String owner);

  /// Heading of the Legacy Contacts page's section listing the Legacy copies this Device holds for other people and the Legacy spaces opened from them (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Legacies you hold'**
  String get legacyHeldTitle;

  /// Under 'Legacies you hold' (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Copies of other people\'s Backups that this Device holds as their Legacy Contact. Each opens with the key on the Legacy Sheet they gave you, into a space of its own beside your Notes.'**
  String get legacyHeldIntro;

  /// Under the person on a Legacy copy held here: when the Backup in it was made (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Backup of {date}'**
  String legacyHeldBackup(String date);

  /// Button on a Legacy copy held here, or on a Legacy space opened, that opens it (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get legacyOpen;

  /// The name of a Legacy space: the Backup of the person {name} opened on this Device with their Legacy Sheet (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Legacy of {name}'**
  String legacySpaceName(String name);

  /// Under a Legacy space on the Legacy Contacts page: when it was opened here (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Opened on {date}'**
  String legacySpaceOpenedOn(String date);

  /// Asked before a Legacy space is closed; {space} is its name, such as 'Legacy of Ann' (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Close {space}?'**
  String legacySpaceCloseTitle(String space);

  /// The text of the question before a Legacy space is closed (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'It is deleted from this Device. Areas you took over stay in your Notes, and the copy you hold opens again with the Legacy Sheet.'**
  String get legacySpaceCloseText;

  /// Announced when a Legacy space could not be closed (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'The Legacy was not closed.'**
  String get legacySpaceNotClosed;

  /// Title of the details of a Legacy space that could not be closed (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Legacy not closed'**
  String get legacySpaceNotClosedTitle;

  /// Why a Legacy space was not closed (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Its files on this Device could not be deleted.'**
  String get legacySpaceNotClosedCause;

  /// Title of the page that opens a Legacy copy held here with the key of its Legacy Sheet (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Open the Legacy of {person}'**
  String legacyOpenTitle(String person);

  /// On the page that opens a Legacy copy, over the key's field (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Type the Legacy key from the Legacy Sheet of {person}, or scan its QR code. The key opens the copy only on this Device.'**
  String legacyOpenIntro(String person);

  /// Button that takes a photo of the Legacy Sheet with the camera app and reads the key in its QR code (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Scan the Legacy Sheet'**
  String get legacyOpenScan;

  /// Beside the spinner while a Legacy copy is opened (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Opening… this takes a moment.'**
  String get legacyOpening;

  /// Under the key's field when what was typed cannot be a Legacy key (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'That is not a Legacy key. Check it against the Legacy Sheet.'**
  String get legacyOpenNotAKey;

  /// Under the key's field when the key is not the one of this copy's Legacy Sheet, or the copy is for another Device (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'This key does not open the copy on this Device. Check it against the Legacy Sheet of this person.'**
  String get legacyOpenWrong;

  /// Under the key's field when a photo or picture held no QR code with a Legacy key (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'No Legacy key was found in the picture. Try again a little closer, or type the key.'**
  String get legacyOpenNoKey;

  /// Announced when a Legacy copy or space could not be opened (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'The Legacy was not opened.'**
  String get legacyNotOpened;

  /// Title of the details of a Legacy copy or space that could not be opened (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Legacy not opened'**
  String get legacyNotOpenedTitle;

  /// Why a Legacy copy was not opened (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'The Legacy copy is damaged or incomplete.'**
  String get legacyDamagedCause;

  /// What to do about a damaged Legacy copy (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Nothing was changed. A new copy comes only with a Backup of this person.'**
  String get legacyDamagedFix;

  /// Why a Legacy copy was not opened, when anything else went wrong (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'The Legacy copy could not be read into a space of its own.'**
  String get legacyOpenFailedCause;

  /// Why a Legacy space opened before could not be opened again (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Its files on this Device could not be read.'**
  String get legacySpaceUnreadable;

  /// What to do about a Legacy space that could not be opened again (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Close it, and open the copy you hold again with the Legacy Sheet.'**
  String get legacySpaceUnreadableFix;

  /// The band at the top of a Legacy space; {space} is its name, such as 'Legacy of Ann' (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'{space}: nothing here syncs or rings.'**
  String legacySpaceBand(String space);

  /// Under the band of a Legacy space, over its Areas (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Take an Area over to keep its Notes, Logins and files in your own Notes. Routines, Reminders and Frogs stay here.'**
  String get legacySpaceIntro;

  /// A Legacy space without Areas or Notes (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'There are no Notes in it.'**
  String get legacySpaceEmpty;

  /// Under an Area of a Legacy space: how many Notes it holds, its Topics' included (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No Notes} =1{1 Note} other{{count} Notes}}'**
  String legacyAreaNotes(int count);

  /// Button on an Area of a Legacy space that lists its Notes to read (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Show Notes'**
  String get legacyShowNotes;

  /// Button on an Area of a Legacy space that copies it into the user's own Notes as a new Area (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Take over into my Notes'**
  String get legacyTakeOver;

  /// Announced after an Area of a Legacy space was taken over into the user's own Notes (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Note taken over} other{{count} Notes taken over}}'**
  String legacyTakenOver(int count);

  /// Announced when an Area of a Legacy space could not be taken over (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'The Area was not taken over.'**
  String get legacyNotTakenOver;

  /// Title of the details of an Area of a Legacy space that could not be taken over (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Area not taken over'**
  String get legacyNotTakenOverTitle;

  /// Why an Area of a Legacy space was not taken over (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'A photo, recording or file of it is missing in the Legacy.'**
  String get legacyNotTakenOverCause;

  /// Put after the name of an Area taken over from a Legacy space when an Area has that name: 'Health (Legacy)' (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Legacy'**
  String get legacySuffix;

  /// The name of the new Area for Notes taken over from a Legacy space that were in no Area (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'From a Legacy'**
  String get legacyNoArea;

  /// Over the Notes of a Legacy space (obf-1202).
  ///
  /// In en, this message translates to:
  /// **'Read here. To change these Notes, take their Area over into your own Notes.'**
  String get legacyNotesReadOnly;

  /// The place at the top of the Areas list that lists what the user starred, and the title of its page (obf-1208).
  ///
  /// In en, this message translates to:
  /// **'Favourites'**
  String get favouritesTitle;

  /// The Note editor's badge for whether the Note is starred, and what a screen reader says for the small star on a starred Note's card (obf-1208).
  ///
  /// In en, this message translates to:
  /// **'Favourite'**
  String get favourite;

  /// The entry in a Note card's This Note group and in the menu of an Area and a Topic that stars it, for this person on all their Devices (obf-1208).
  ///
  /// In en, this message translates to:
  /// **'Add to Favourites'**
  String get addToFavourites;

  /// The entry that takes the star off a starred Note, Area or Topic, where Add to Favourites stands otherwise (obf-1208).
  ///
  /// In en, this message translates to:
  /// **'Remove from Favourites'**
  String get removeFromFavourites;

  /// The page Favourites while nothing is starred (obf-1208).
  ///
  /// In en, this message translates to:
  /// **'Star Areas, Topics and Notes to find them here.'**
  String get favouritesEmpty;

  /// The heading of the starred Areas on the page Favourites (obf-1208).
  ///
  /// In en, this message translates to:
  /// **'Areas'**
  String get favouritesAreas;

  /// The heading of the starred Topics on the page Favourites (obf-1208).
  ///
  /// In en, this message translates to:
  /// **'Topics'**
  String get favouritesTopics;

  /// The heading of the starred Notes on the page Favourites (obf-1208).
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get favouritesNotes;

  /// The heading of an Area's Topics, over its Notes on the Area's page (obf-1317).
  ///
  /// In en, this message translates to:
  /// **'Topics'**
  String get areaTopicsHeading;

  /// The heading of an Area's Notes, under its Topics on the Area's page (obf-1317).
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get areaNotesHeading;

  /// The one row of the Dashboard's Favourites while starred Topics and Notes are left out as their locked Areas are closed (obf-1295): how many, naming none; 'Unlock' stands beside it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Favourite in locked Areas} other{{count} Favourites in locked Areas}}'**
  String favouritesLocked(int count);

  /// Title of the fingerprint, face or PIN request behind the row 'favouritesLocked' (obf-1295): given, every locked Area holding a starred Topic or Note opens.
  ///
  /// In en, this message translates to:
  /// **'Show the Favourites in locked Areas'**
  String get favouritesUnlock;

  /// The entry of an Area's menu in the Areas list that opens Export as Pack… and Export as AXT file… in a second menu, so the menu keeps to seven entries (obf-1208).
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get areaExport;

  /// The place on the Areas list under Favourites that finds duplicates, empty Notes and import Areas when opened, and the title of its page (obf-1209).
  ///
  /// In en, this message translates to:
  /// **'Grooming'**
  String get groomingTitle;

  /// Asked with the fingerprint or PIN before Grooming searches, while a locked Area is closed; refused, only the open Areas are searched (obf-1209).
  ///
  /// In en, this message translates to:
  /// **'Search the locked Areas too'**
  String get groomingUnlock;

  /// A filter chip at the top of the page Grooming (obf-1271): only the ticked sections are searched and shown, remembered on this Device; only Same content is ticked at first; Same Person (obf-1282) finds Persons that are one.
  ///
  /// In en, this message translates to:
  /// **'{section, select, duplicates{Same content} junk{Junk} importAreas{Import Areas} versions{Versions} subjects{One subject} samePerson{Same Person} sameNames{Same name} other{Empty places}}'**
  String groomingSection(String section);

  /// On the page Grooming while its search runs (obf-1209).
  ///
  /// In en, this message translates to:
  /// **'Searching…'**
  String get groomingSearching;

  /// On the page Grooming when the search found nothing (obf-1209).
  ///
  /// In en, this message translates to:
  /// **'Nothing to tidy up.'**
  String get groomingNothing;

  /// On the page Grooming when its search failed (obf-1209).
  ///
  /// In en, this message translates to:
  /// **'The search did not finish. Open Grooming again to search anew.'**
  String get groomingFailed;

  /// The title of a group of exact duplicates on the page Grooming (obf-1209).
  ///
  /// In en, this message translates to:
  /// **'{count} Notes with the same content'**
  String groomingDuplicates(int count);

  /// What Do it does to a group of exact duplicates on the page Grooming (obf-1209); others is how many go to the trash.
  ///
  /// In en, this message translates to:
  /// **'{others, plural, =1{Do it keeps the first and moves the other one to the trash.} other{Do it keeps the first and moves the other {others} to the trash.}} Their Routines, Reminders and links go to the one kept.'**
  String groomingDuplicatesProposal(int others);

  /// The title of the group of empty Notes on the page Grooming (obf-1209).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 empty Note} other{{count} empty Notes}}'**
  String groomingEmpty(int count);

  /// What the card of a Note without any content shows in a group of the page Grooming, as on the desktop (obf-1395).
  ///
  /// In en, this message translates to:
  /// **'Empty Note'**
  String get groomingEmptyNote;

  /// The title of the group of Checklists whose every Line is checked on the page Grooming (obf-1209).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Checklist with every Line checked} other{{count} Checklists with every Line checked}}'**
  String groomingAllChecked(int count);

  /// What Do it does to a group of empty Notes or of Checklists with every Line checked on the page Grooming (obf-1209).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Do it moves it to the trash.} other{Do it moves them to the trash.}}'**
  String groomingJunkProposal(int count);

  /// The title of the group of an Area an Import made that still holds Notes on the page Grooming, such as "From Notes: 120 Notes since 3 Nov 2026" (obf-1209).
  ///
  /// In en, this message translates to:
  /// **'{area}: {count, plural, =1{1 Note} other{{count} Notes}} since {date}'**
  String groomingImportArea(String area, int count, String date);

  /// What Do it does to the group of an import Area on the page Grooming (obf-1209).
  ///
  /// In en, this message translates to:
  /// **'Do it opens the Area, where its Notes can be filed or deleted. Nothing is moved by itself.'**
  String get groomingImportProposal;

  /// The button of a group on the page Grooming that does what the group proposes (obf-1209).
  ///
  /// In en, this message translates to:
  /// **'Do it'**
  String get groomingDoIt;

  /// The button of a group on the page Grooming that hides it until the place is opened again (obf-1209).
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get groomingLater;

  /// The title of a group of older versions of one Note and its conflict copies on the page Grooming (obf-1210).
  ///
  /// In en, this message translates to:
  /// **'{count} versions of one Note'**
  String groomingVersions(int count);

  /// Under 'groomingVersions' on the page Grooming (obf-1210): why the Notes were found, then what Do it does. why is copyName (one is named like a sync copy) or lines (one holds 80 % of the lines of another); others is the number of Notes merged into the first.
  ///
  /// In en, this message translates to:
  /// **'{why, select, copyName{One is named as a copy of another, as “(conflicted copy)” or “(1)”.} lines{One holds at least 80 % of the lines of another.} other{They are versions of one Note.}} {others, plural, =1{Do it merges the other one into the first, where it becomes a Section.} other{Do it merges the other {others} into the first, where they become Sections.}} Their Routines and Reminders show under the one kept, and links go to it.'**
  String groomingVersionsProposal(String why, int others);

  /// The title of a group of Notes of one subject on the page Grooming (obf-1210).
  ///
  /// In en, this message translates to:
  /// **'{count} Notes about one subject'**
  String groomingSubject(int count);

  /// Under 'groomingSubject' on the page Grooming (obf-1210): why the Notes were found, then what Do it does. why is title, tags or words; others is the number of Notes merged into the first.
  ///
  /// In en, this message translates to:
  /// **'{why, select, title{They have the same title.} tags{They have the same tags.} words{They have many rare words in common.} other{They are about one subject.}} {others, plural, =1{Do it merges the other one into the first, where it becomes a Section.} other{Do it merges the other {others} into the first, where they become Sections.}} Their Routines and Reminders show under the one kept, and links go to it.'**
  String groomingSubjectProposal(String why, int others);

  /// The title of a group of Persons that are one on the page Grooming (obf-1282): the same name and a phone number or email address in common, or none at all, as an import matches a contact.
  ///
  /// In en, this message translates to:
  /// **'{count} Persons that are one'**
  String groomingSamePerson(int count);

  /// Under 'groomingSamePerson' on the page Grooming (obf-1282): why the Persons were found, then what Do it does: it opens Join (obf-1281) for the first two. others is the number of Persons after the first.
  ///
  /// In en, this message translates to:
  /// **'Same name, and a phone number or email address in common or none at all. {others, plural, =1{Do it joins the second into the first, asking where they differ.} other{Do it joins the second into the first, asking where they differ; the others follow one at a time.}}'**
  String groomingSamePersonProposal(int others);

  /// What Do it does for a group of Persons that are one in Grooming on the desktop (obf-1282): it opens Join (obf-1281) for the first two. others is the number of Persons after the first.
  ///
  /// In en, this message translates to:
  /// **'{others, plural, =1{Join the second Person into the first: same name, and a phone number or email address in common or none at all} other{Join the second Person into the first, then the others one at a time: same name, and a phone number or email address in common or none at all}}'**
  String deskGroomingSamePerson(int others);

  /// Announced at the top after Do it on older versions or one subject on the page Grooming merged Notes (obf-1210); name is the first line of the Note kept.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Note merged into {name}} other{{count} Notes merged into {name}}}'**
  String groomingMerged(int count, String name);

  /// The title of a group of two Areas of one name on the page Grooming (obf-1221); name is the name the first one shows.
  ///
  /// In en, this message translates to:
  /// **'Two Areas named {name}'**
  String groomingSameAreas(String name);

  /// The title of a group of two Topics of one name in one Area on the page Grooming (obf-1221).
  ///
  /// In en, this message translates to:
  /// **'Two Topics named {name} in {area}'**
  String groomingSameTopics(String name, String area);

  /// Under 'groomingSameAreas' on the page Grooming when the two Areas may be merged (obf-1221): what Do it does.
  ///
  /// In en, this message translates to:
  /// **'Do it merges the second Area into the first: its Notes and Topics move there, a Topic named as one of the first merges into that one, and the second Area is gone. The first keeps its name, colour and icon. This cannot be undone.'**
  String get groomingSameAreasProposal;

  /// Under 'groomingSameTopics' on the page Grooming when the two Topics may be merged (obf-1221): what Do it does.
  ///
  /// In en, this message translates to:
  /// **'Do it merges the second Topic into the first: its Notes move there, and the second Topic is gone. The first keeps its name and icon. This cannot be undone.'**
  String get groomingSameTopicsProposal;

  /// Under the title of two Areas or Topics of one name on the page Grooming when they may not be merged (obf-1221); there is no Do it then, only Rename and Later.
  ///
  /// In en, this message translates to:
  /// **'These two cannot be merged here: they are shared differently, one is locked, or this Device does not manage them. A new name tells them apart.'**
  String get groomingSameApart;

  /// A line of a group of two places of one name on the page Grooming (obf-1221): what the first one, the one kept, holds. kind is area or topic; what is 'groomingSameAreaHolds' or 'groomingSameTopicHolds'.
  ///
  /// In en, this message translates to:
  /// **'{kind, select, area{The first Area} other{The first Topic}}: {what}'**
  String groomingSameFirst(String kind, String what);

  /// A line of a group of two places of one name on the page Grooming (obf-1221): what the second one, the one merged, holds. kind is area or topic.
  ///
  /// In en, this message translates to:
  /// **'{kind, select, area{The second Area} other{The second Topic}}: {what}'**
  String groomingSameSecond(String kind, String what);

  /// What an Area of a group of two Areas of one name holds, after 'groomingSameFirst' or 'groomingSameSecond' (obf-1221).
  ///
  /// In en, this message translates to:
  /// **'{notes, plural, =0{no Note} =1{1 Note} other{{notes} Notes}}, {topics, plural, =0{no Topic} =1{1 Topic} other{{topics} Topics}}'**
  String groomingSameAreaHolds(int notes, int topics);

  /// What a Topic of a group of two Topics of one name holds, after 'groomingSameFirst' or 'groomingSameSecond' (obf-1221).
  ///
  /// In en, this message translates to:
  /// **'{notes, plural, =0{no Note} =1{1 Note} other{{notes} Notes}}'**
  String groomingSameTopicHolds(int notes);

  /// The button of a group of two places of one name on the page Grooming that swaps the first and the second, so Do it merges the other way (obf-1221).
  ///
  /// In en, this message translates to:
  /// **'Turn round'**
  String get groomingSameTurn;

  /// The button of a group of two places of one name on the page Grooming that renames the second one (obf-1221). kind is area or topic, for languages whose word for 'the second' follows the noun.
  ///
  /// In en, this message translates to:
  /// **'{kind, select, area{Rename the second} other{Rename the second}}'**
  String groomingSameRename(String kind);

  /// The button of a group of two places of one name on the page Grooming that renames the first one, offered in place of 'groomingSameRename' where only the first may be renamed on this Device (obf-1221). kind is area or topic.
  ///
  /// In en, this message translates to:
  /// **'{kind, select, area{Rename the first} other{Rename the first}}'**
  String groomingSameRenameFirst(String kind);

  /// The entry of the toolbar above marked text in the Note editor (obf-1236): the marked part of a Plain Note's or Section's text becomes a Plain Note of its own.
  ///
  /// In en, this message translates to:
  /// **'Split to own Note'**
  String get splitToOwnNote;

  /// The offer at the top after Split to own Note (obf-1236), followed by 'splitOpen' and 'Undo'.
  ///
  /// In en, this message translates to:
  /// **'Moved to its own Note'**
  String get splitDone;

  /// The word in the offer 'splitDone' at the top whose tap opens the Note just split off (obf-1236).
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get splitOpen;

  /// The tooltip of the button beside a Section's meta line in the Note editor (obf-1236) that opens the Text format dialog for that Section's text alone.
  ///
  /// In en, this message translates to:
  /// **'Text format of this Section'**
  String get sectionTextFormat;

  /// A Spotlight (obf-1043) on the Note's text in the Note editor (obf-1236): marked text can be split off into a Note of its own. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Mark text, then Split to own Note makes it a Note of its own.'**
  String get spotEditorSplit;

  /// The button in the Add group of the Note editor (obf-1237) that opens a page to pick another Note this Note gets a Relation to, and the title of that page.
  ///
  /// In en, this message translates to:
  /// **'Relate to…'**
  String get relateTo;

  /// The heading over the Relations of a Note at its end in the Note editor (obf-1237), just before Linked from; its parts show above it apart, so it reads Related (obf-1238).
  ///
  /// In en, this message translates to:
  /// **'Related'**
  String get relations;

  /// The title of the dialog after a Note is picked under Relate to… (obf-1237): the kinds of Relation as radio buttons and a field for its note.
  ///
  /// In en, this message translates to:
  /// **'How is it related?'**
  String get relateHow;

  /// The button of the dialog 'relateHow' (obf-1237) that gives this Note the Relation chosen.
  ///
  /// In en, this message translates to:
  /// **'Relate'**
  String get relate;

  /// The hint of the field for the note of a Relation in the dialog 'relateHow' (obf-1237).
  ///
  /// In en, this message translates to:
  /// **'About this Relation (optional)'**
  String get relationNoteHint;

  /// The error under the field for a Relation's note (obf-1237) when it holds more than 4096 bytes; Relate is greyed out meanwhile.
  ///
  /// In en, this message translates to:
  /// **'Too long for a Relation. Shorten the text.'**
  String get relationNoteTooLong;

  /// The tooltip of the button at the end of a Relation's row in the Note editor (obf-1237) that removes it at once, with an offer to undo at the top.
  ///
  /// In en, this message translates to:
  /// **'Remove Relation'**
  String get removeRelation;

  /// The offer at the top after a Relation was removed in the Note editor (obf-1237), followed by 'Undo'.
  ///
  /// In en, this message translates to:
  /// **'Relation removed'**
  String get undoRelationRemoved;

  /// The text of the page Relate to… (obf-1237) while it offers no Note.
  ///
  /// In en, this message translates to:
  /// **'There is no other Note to relate to.'**
  String get noNoteToRelateTo;

  /// A Relation's row in the Note editor (obf-1237): its kind in words, such as 'Part of', then the other Note's first line.
  ///
  /// In en, this message translates to:
  /// **'{kind}: {note}'**
  String relationLine(String kind, String note);

  /// A Relation's kind axt.related in words (obf-1237), the same both ways.
  ///
  /// In en, this message translates to:
  /// **'Related to'**
  String get relationRelated;

  /// A Relation's kind part_of in words from the Note that holds it (obf-1237): this Note is part of the other.
  ///
  /// In en, this message translates to:
  /// **'Part of'**
  String get relationPartOf;

  /// A Relation's kind part_of in words from the Note it points at (obf-1237): this Note has the other as a part.
  ///
  /// In en, this message translates to:
  /// **'Has part'**
  String get relationHasPart;

  /// A Relation's kind about in words from the Note that holds it (obf-1237): this Note is about the other.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get relationAbout;

  /// A Relation's kind about in words from the Note it points at (obf-1237): this Note is written about in the other.
  ///
  /// In en, this message translates to:
  /// **'Written about in'**
  String get relationWrittenAboutIn;

  /// A Relation's kind met in words (obf-1237), the same both ways: this Note's person met the other's, such as a person and an event.
  ///
  /// In en, this message translates to:
  /// **'Met'**
  String get relationMet;

  /// A Relation's kind follows in words from the Note that holds it (obf-1237): this Note comes after the other.
  ///
  /// In en, this message translates to:
  /// **'Follows'**
  String get relationFollows;

  /// A Relation's kind follows in words from the Note it points at (obf-1237): the other Note comes after this one.
  ///
  /// In en, this message translates to:
  /// **'Followed by'**
  String get relationFollowedBy;

  /// A Spotlight (obf-1043) on Relate to… in the Note editor (obf-1237). At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Relate this Note to another, such as a day to its trip.'**
  String get spotEditorRelate;

  /// A Spotlight (obf-1043) on Make a Login… under This Note in the Note editor (obf-1287). At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Make a Login of this Note\'s lines, each field picked or typed.'**
  String get spotEditorMakeLogin;

  /// The tooltip of the button beside a part of a Note in the Note editor (obf-1238): it removes the part's Relation "Part of", with Undo; the part stays a Note.
  ///
  /// In en, this message translates to:
  /// **'Take out of this document'**
  String get partTakeOut;

  /// A Spotlight (obf-1043) on the first part of a Note in the Note editor, shown below it as one document (obf-1238). At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'A Note\'s parts show below it. Drag one by its handle to move it.'**
  String get spotEditorParts;

  /// A Spotlight (obf-1043) on a Person's fields in the Note editor (obf-1241): one sentence of what it keeps. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'A Person keeps names, birthday, phone numbers and addresses; Search finds it by them.'**
  String get spotEditorPerson;

  /// A Spotlight (obf-1043) on a Person's birthday in the Note editor (obf-1243): a birthday makes a yearly all-day Routine on the Person, which can be deleted. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'A birthday reminds you every year, all day; you can delete its Routine.'**
  String get spotEditorPersonBirthday;

  /// A Spotlight (obf-1043) on an Account's balance in the Note editor (obf-1245): it keeps Transactions in one currency with balance and monthly sums; a transfer between own Accounts is two Transactions in Transfer. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Balance and monthly sums of transactions in one currency; record a transfer in both accounts.'**
  String get spotEditorAccount;

  /// Button under a long Note's text read in pages (obf-1240), on the detailed card: shows the page before. Greyed on the first page.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get readPageBack;

  /// Button under a long Note's text read in pages (obf-1240), on the detailed card: shows the next page. Greyed on the last page.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get readPageNext;

  /// Between Back and Next under a long Note's text read in pages (obf-1240): the page shown and how many there are.
  ///
  /// In en, this message translates to:
  /// **'Page {page} of {pages}'**
  String readPageOf(int page, int pages);

  /// Button after Back, the page number and Next under a long Note's text read in pages (obf-1240): shows the whole text at once instead, on every long Note, until Read in pages. Kept on this Device.
  ///
  /// In en, this message translates to:
  /// **'Whole Note'**
  String get readWholeNote;

  /// Button under a long Note's whole text once Whole Note was chosen (obf-1240): reads it, and every long Note, in pages again. Kept on this Device.
  ///
  /// In en, this message translates to:
  /// **'Read in pages'**
  String get readInPages;

  /// A Spotlight (obf-1043) on Back, the page number and Next under a long Note's text on its detailed card (obf-1240). At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'A long Note reads in pages. Whole Note shows it all at once.'**
  String get spotReadPages;

  /// Heading of the section of the Imports page that brings People in and out (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get importPeople;

  /// What the page of an Import of People says while the Persons are made, before it counts them (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'Making the Persons…'**
  String get importPeopleReading;

  /// Row of the Imports page that picks people of the phone's contacts and makes Persons of them (obf-1242); also the title of the page that picks them.
  ///
  /// In en, this message translates to:
  /// **'Import contacts'**
  String get importContacts;

  /// Subtitle of 'importContacts' (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'Pick people from this phone\'s contacts. Each becomes a Person in the Area People; nothing stays linked.'**
  String get importContactsDetail;

  /// Row of the Imports page that makes Persons of the cards of a .vcf file (obf-1242). Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Import a vCard file'**
  String get importVcards;

  /// Subtitle of 'importVcards' (obf-1242). Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Each contact of a .vcf file becomes a Person in the Area People.'**
  String get importVcardsDetail;

  /// Row of the Imports page that writes every Person into one .vcf file (obf-1242). Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Export people as vCard'**
  String get exportVcards;

  /// Subtitle of 'exportVcards' (obf-1242). Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'All your Persons in one .vcf file, for an address book.'**
  String get exportVcardsDetail;

  /// Row of the Imports page that adds every Person to the phone's contacts as new contacts (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'Write all to phone'**
  String get writeAllToPhone;

  /// Subtitle of 'writeAllToPhone' (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'Adds every Person to this phone\'s contacts, as new contacts each time.'**
  String get writeAllToPhoneDetail;

  /// Button in the Share group of a Person's editor that adds it to the phone's contacts as a new contact (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'Write to phone'**
  String get writeToPhone;

  /// On the page that picks contacts to import when the phone has none (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'This phone has no contacts.'**
  String get contactsNone;

  /// A contact without a name on the page that picks contacts to import (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'(no name)'**
  String get contactsNoName;

  /// The main button of the page that picks contacts to import, with how many are ticked (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Import} =1{Import 1 person} other{Import {count} people}}'**
  String contactsImport(int count);

  /// Announced when the contacts permission was not given for an Import of contacts (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'The contacts could not be read.'**
  String get contactsNotAllowed;

  /// Cause in the dialog behind 'contactsNotAllowed' and 'contactsWriteNotAllowed' (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'Old Brain Fix may not use this phone\'s contacts.'**
  String get contactsNotAllowedCause;

  /// Fix in the dialog behind 'contactsNotAllowed' and 'contactsWriteNotAllowed' (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'Allow Contacts for Old Brain Fix in the phone\'s settings, then try again.'**
  String get contactsNotAllowedFix;

  /// Announced when the contacts permission was not given for Write to phone (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'Nothing was written to the phone\'s contacts.'**
  String get contactsWriteNotAllowed;

  /// Announced when the phone took none of the Persons written to its contacts (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'The contacts could not be written.'**
  String get contactsWriteFailed;

  /// Cause in the dialog behind 'contactsWriteFailed' (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'The phone\'s contacts did not take them.'**
  String get contactsWriteFailedCause;

  /// In the dialog behind 'contactsWrittenDone' after Write to phone (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Person was added to this phone\'s contacts.} other{{count} Persons were added to this phone\'s contacts.}}'**
  String contactsWritten(int count);

  /// In the dialog behind 'importFinished' after contacts or a vCard file were imported (obf-1242), with Open the Area. Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Person went into the Area {area}.} other{{count} Persons went into the Area {area}.}}'**
  String peopleAdded(int count, String area);

  /// After 'peopleAdded' when imported contacts matched Persons already there and gave them new phone numbers, emails, addresses or fields instead of making them again (obf-1270). Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Person already there got new details.} other{{count} Persons already there got new details.}}'**
  String peopleUpdated(int count);

  /// After 'peopleAdded' and in the dialog behind 'peopleNothing': cards without any name, company, email or phone number (obf-1242). Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No card was skipped.} =1{1 card named nobody and was skipped.} other{{count} cards named nobody and were skipped.}}'**
  String peopleSkipped(int count);

  /// Announced when contacts or a vCard file held no card naming anybody (obf-1242). Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'No person found to import.'**
  String get peopleNothing;

  /// Cause in the dialog behind 'peopleNothing' (obf-1242). Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'The file holds no vCard that names a person.'**
  String get peopleNothingCause;

  /// Fix in the dialog behind 'peopleNothing' (obf-1242). Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Pick a .vcf file an address book exported. Nothing was changed.'**
  String get peopleNothingFix;

  /// Announced when a vCard file could not be read or is larger than 32 MB (obf-1242). Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'The vCard file could not be read.'**
  String get vcardsFailed;

  /// Cause in the dialog behind 'vcardsFailed' (obf-1242). Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'It could not be read, or it is larger than 32 MB.'**
  String get vcardsFailedCause;

  /// Fix in the dialog behind 'vcardsFailed' (obf-1242). Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'Nothing was imported. Export the contacts again and import the new file.'**
  String get vcardsFailedFix;

  /// Announcement when writing the Persons of an Import of People failed on the way (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'The Persons could not all be made.'**
  String get peopleFailed;

  /// Cause in the dialog behind 'peopleFailed' (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'Writing them on this Device failed.'**
  String get peopleFailedCause;

  /// Fix in the dialog behind 'peopleFailed' (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'The Persons made before stay. Import the rest again.'**
  String get peopleFailedFix;

  /// Announced when Export people as vCard or Write to phone finds no Person (obf-1242). Shared with the desktop.
  ///
  /// In en, this message translates to:
  /// **'There is no Person to write.'**
  String get vcardsNoPeople;

  /// Announced when the vCard file of the Persons could not be written or handed to an app (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'The vCard file was not sent.'**
  String get vcardsNotSent;

  /// Cause in the dialog behind 'vcardsNotSent' (obf-1242).
  ///
  /// In en, this message translates to:
  /// **'The file could not be written on this phone.'**
  String get vcardsNotSentCause;

  /// A Spotlight (obf-1043) on the People section of the Imports page (obf-1242). At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'People come from this phone\'s contacts or a vCard file into the Area People.'**
  String get spotImportsPeople;

  /// Announced after Write to phone (obf-1242), without values; a tap shows 'contactsWritten'.
  ///
  /// In en, this message translates to:
  /// **'Written to the phone\'s contacts.'**
  String get contactsWrittenDone;

  /// A built-in category of the starter set (obf-1246): money coming in, such as a salary.
  ///
  /// In en, this message translates to:
  /// **'Income'**
  String get categoryIncome;

  /// A built-in category of the starter set (obf-1246).
  ///
  /// In en, this message translates to:
  /// **'Rent'**
  String get categoryRent;

  /// A built-in category of the starter set (obf-1246): food and groceries.
  ///
  /// In en, this message translates to:
  /// **'Food'**
  String get categoryFood;

  /// A built-in category of the starter set (obf-1246): travel, fuel, tickets.
  ///
  /// In en, this message translates to:
  /// **'Transport'**
  String get categoryTransport;

  /// A built-in category of the starter set (obf-1246).
  ///
  /// In en, this message translates to:
  /// **'Health'**
  String get categoryHealth;

  /// A built-in category of the starter set (obf-1246).
  ///
  /// In en, this message translates to:
  /// **'Insurance'**
  String get categoryInsurance;

  /// A built-in category of the starter set (obf-1246): hobbies and going out.
  ///
  /// In en, this message translates to:
  /// **'Leisure'**
  String get categoryLeisure;

  /// A built-in category of the starter set (obf-1246): things bought other than food.
  ///
  /// In en, this message translates to:
  /// **'Shopping'**
  String get categoryShopping;

  /// Section title in Settings for the person's categories of Transactions and their payee rules (obf-1246).
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get settingsCategories;

  /// The line on top of Settings ▸ Categories (obf-1246). At most two sentences.
  ///
  /// In en, this message translates to:
  /// **'The categories your transactions are summed by, the same on all your Devices. A new name shows on every transaction of the category.'**
  String get categoriesHint;

  /// The row under the categories in Settings ▸ Categories, and the title of the dialog it opens (obf-1246).
  ///
  /// In en, this message translates to:
  /// **'Add category'**
  String get categoryAdd;

  /// The title of the dialog that renames a category in Settings ▸ Categories (obf-1246).
  ///
  /// In en, this message translates to:
  /// **'Rename category'**
  String get categoryRenameTitle;

  /// Under Transfer in Settings ▸ Categories (obf-1246): it is built in and can be neither renamed nor removed.
  ///
  /// In en, this message translates to:
  /// **'Built in: money between your own accounts'**
  String get categoryTransferBuiltIn;

  /// Under the name field of Add category or Rename category when the name is taken, Transfer included (obf-1246).
  ///
  /// In en, this message translates to:
  /// **'Another category already has this name.'**
  String get categoryNameTaken;

  /// Under the name field of Add category or Rename category when the name starts with the prefix of the built-in values (obf-1246).
  ///
  /// In en, this message translates to:
  /// **'A name can\'t start with “oldbrainfix.”.'**
  String get categoryNameReserved;

  /// The question before a category is removed in Settings ▸ Categories (obf-1246).
  ///
  /// In en, this message translates to:
  /// **'Remove {name}?'**
  String categoryRemoveTitle(String name);

  /// The body of the question before a category is removed (obf-1246): two short sentences.
  ///
  /// In en, this message translates to:
  /// **'Its transactions keep it. Its payee rules are removed.'**
  String get categoryRemoveText;

  /// The heading of the payee rules under the categories in Settings ▸ Categories (obf-1246).
  ///
  /// In en, this message translates to:
  /// **'Payee rules'**
  String get payeeRulesHeading;

  /// The line above the payee rules in Settings ▸ Categories (obf-1246).
  ///
  /// In en, this message translates to:
  /// **'When you save a transaction with a payee and a category, every later transaction of that payee gets that category.'**
  String get payeeRulesHint;

  /// In Settings ▸ Categories while there is no payee rule (obf-1246).
  ///
  /// In en, this message translates to:
  /// **'No payee rules yet.'**
  String get payeeRulesNone;

  /// Announced at the top after Remove on a payee rule, with Undo (obf-1246).
  ///
  /// In en, this message translates to:
  /// **'Payee rule removed'**
  String get payeeRuleRemoved;

  /// A Spotlight (obf-1043) on Add category on the Finances page's Categories (obf-1246, obf-1283). At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Rename, add or remove the categories of your transactions; payee rules fill them in.'**
  String get spotSettingsCategories;

  /// The button beside Add transaction on an Account's page (obf-1247): imports a bank's CAMT or CSV statement.
  ///
  /// In en, this message translates to:
  /// **'Import statement'**
  String get accountImportStatement;

  /// The title of the page that asks which columns of a CSV statement hold the date, amount, payee and text (obf-1247).
  ///
  /// In en, this message translates to:
  /// **'Import columns'**
  String get statementColumnsTitle;

  /// The line on top of the Import columns page (obf-1247). At most two sentences.
  ///
  /// In en, this message translates to:
  /// **'Pick the columns of the file. They are remembered for this account.'**
  String get statementColumnsHint;

  /// In the Date or Amount field of the Import columns page while no column is chosen (obf-1247).
  ///
  /// In en, this message translates to:
  /// **'Choose a column'**
  String get statementColumnChoose;

  /// The choice of no column for the payee or the text on the Import columns page (obf-1247).
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get statementColumnNone;

  /// The heading over the first row of the file as it would be imported, on the Import columns page (obf-1247).
  ///
  /// In en, this message translates to:
  /// **'First row'**
  String get statementFirstRow;

  /// Under First row on the Import columns page when no row reads with the columns chosen (obf-1247).
  ///
  /// In en, this message translates to:
  /// **'No row can be read with these columns.'**
  String get statementNoRow;

  /// The filled button of the Import columns page (obf-1247): imports the statement with the columns chosen.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get statementImport;

  /// The first part of what is announced at the top after a statement was imported, with Undo (obf-1247); joined by commas with the counts of statementThere and statementNotRead.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 transaction imported} other{{count} transactions imported}}'**
  String statementImported(int count);

  /// A part of what is announced after a statement import (obf-1247): rows skipped because the account holds them already.
  ///
  /// In en, this message translates to:
  /// **'{count} already there'**
  String statementThere(int count);

  /// A part of what is announced after a statement import (obf-1247): rows whose date or amount could not be read.
  ///
  /// In en, this message translates to:
  /// **'{count} not read'**
  String statementNotRead(int count);

  /// A part of what is announced after a statement import (obf-1362): rows the bank marks as pending (Vorgemerkt), left out because they come again once booked.
  ///
  /// In en, this message translates to:
  /// **'{count} pending, left out'**
  String statementPending(int count);

  /// On the Import columns page (obf-1362): the column read as the payee when money goes out.
  ///
  /// In en, this message translates to:
  /// **'Payee for money out'**
  String get statementColumnPayeeOut;

  /// On the Import columns page (obf-1362): the column read as the payee when money comes in; a bank with one name column picks it in both.
  ///
  /// In en, this message translates to:
  /// **'Payee for money in'**
  String get statementColumnPayeeIn;

  /// On the Import columns page (obf-1362): the optional column whose Vorgemerkt or pending leaves a row out.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get statementColumnStatus;

  /// On the Import columns page (obf-1362): the optional column of the bank's reference of a booking, such as Kundenreferenz, that tells two equal bookings apart.
  ///
  /// In en, this message translates to:
  /// **'Bank reference'**
  String get statementColumnReference;

  /// On the Import columns page (obf-1362): adds another column to the text; the texts are joined with a middle dot.
  ///
  /// In en, this message translates to:
  /// **'Add a text column'**
  String get statementColumnTextAdd;

  /// The heading over what the bank wrote about a Transaction beyond its day, amount, payee and text, each column with its value, read-only (obf-1362).
  ///
  /// In en, this message translates to:
  /// **'Bank details'**
  String get transactionDetails;

  /// Switch on the Finances page (obf-1362), off by default, the person's own on all their Devices: Ask and the AI port see a Transaction's bank details.
  ///
  /// In en, this message translates to:
  /// **'AI reads the bank details'**
  String get financesAiReadsDetails;

  /// Under the switch financesAiReadsDetails (obf-1362).
  ///
  /// In en, this message translates to:
  /// **'Ask and the AI see the IBAN, mandate and the other columns of your statements. Off: only the day, amount, payee, category and text.'**
  String get financesAiReadsDetailsDetail;

  /// Announced at the top when a statement import added nothing (obf-1247); details are the counts of statementThere and statementNotRead joined by commas.
  ///
  /// In en, this message translates to:
  /// **'Nothing imported: {details}.'**
  String statementNothing(String details);

  /// Announced at the top when no row of a statement read (obf-1247).
  ///
  /// In en, this message translates to:
  /// **'Nothing imported: no row of the statement could be read.'**
  String get statementNoneRead;

  /// Announced at the top when nothing was imported because the statement is in another currency (obf-1247); both are currency codes such as USD.
  ///
  /// In en, this message translates to:
  /// **'Nothing imported: the statement is in {statement}, the account keeps {account}.'**
  String statementOtherCurrency(String statement, String account);

  /// Announced at the top when the picked file is no statement, or larger than 10 MiB (obf-1247).
  ///
  /// In en, this message translates to:
  /// **'This file is no bank statement (CAMT or CSV).'**
  String get statementNone;

  /// Announced at the top when the picked statement file could not be read on this Device (obf-1247).
  ///
  /// In en, this message translates to:
  /// **'The file could not be read.'**
  String get statementUnreadable;

  /// A Spotlight (obf-1043) on Import statement on an Account's page (obf-1247). At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Import your bank\'s CAMT or CSV statement; transactions already there are skipped.'**
  String get spotEditorImportStatement;

  /// Weak line in the list the Ask page's model badge opens while the provider listed no models (obf-1249, obf-1346): not allowed yet, no reply, or none listed. The field Other model… is under it.
  ///
  /// In en, this message translates to:
  /// **'No list from the provider. Type the model\'s name.'**
  String get phoneAskModelsNone;

  /// Tooltip and screen-reader label of the x beside a model in the list the Ask page's model badge opens (obf-1249, obf-1346); it takes the model off the list on this phone only.
  ///
  /// In en, this message translates to:
  /// **'Remove {model} from the list'**
  String phoneAskModelRemove(String model);

  /// A Spotlight (obf-1043) on the model badge over the Ask page's question field (obf-1249, obf-1346). At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Pick the model from the provider\'s list or type its name; it stays picked.'**
  String get spotAskModel;

  /// Bar action of the Ask page (obf-1232) that keeps the thread among the earlier chats and leaves an empty one.
  ///
  /// In en, this message translates to:
  /// **'New chat'**
  String get phoneAskNewChat;

  /// Bar action of the Ask page (obf-1232), and the title of its page listing the earlier chats kept on this phone, the one left last first, to open one again.
  ///
  /// In en, this message translates to:
  /// **'Chats'**
  String get phoneAskChats;

  /// A Spotlight (obf-1043) on New chat in the Ask page's bar (obf-1232). At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'New chat keeps this chat under Chats, where you open it again later.'**
  String get spotAskNewChat;

  /// A Spotlight (obf-1043) on the changes under an answer of Ask, on the phone and the desktop (obf-1418). At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Under its answer, Ask shows what it changed; nothing is kept until you accept it.'**
  String get spotAskReview;

  /// A Spotlight (obf-1043) on the field Your own emoji, where an Area or a Topic gets its icon (obf-1426): one sentence of what it does. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Type or paste an emoji here, and it becomes the icon.'**
  String get spotOwnEmoji;

  /// A Spotlight (obf-1043) on the first paired Device's Sync now, on the phone's Sync page and the desktop's Sync dialog (obf-1298). At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Each Device shows if it is reachable; Sync now syncs with that one at once.'**
  String get spotSyncNow;

  /// A Spotlight (obf-1043) on the first job's Pause or Resume on the page Running, on the phone and the desktop (obf-1325): one sentence of what they do. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Pause holds a job where it is; Resume goes on from there.'**
  String get spotRunningPause;

  /// The title of the group of empty Areas and Topics on the page Grooming (obf-1250): those in which no Note outside the trash is filed; each is a row with a tick box.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 empty Area or Topic} other{{count} empty Areas and Topics}}'**
  String groomingEmptyPlaces(int count);

  /// Under 'groomingEmptyPlaces' on the page Grooming (obf-1250): what Do it does; every row starts ticked, an unticked place is kept.
  ///
  /// In en, this message translates to:
  /// **'Do it deletes the ticked ones. A Note in the trash stays there.'**
  String get groomingEmptyPlacesProposal;

  /// A Spotlight (obf-1043) on the group of empty Areas and Topics on the page Grooming (obf-1250): one sentence of what it does. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Areas and Topics that hold no Note show here; Do it deletes the ticked ones.'**
  String get spotGroomingEmptyPlaces;

  /// The title of the dialog that asks once before Do it deletes the ticked empty Areas and Topics on the page Grooming (obf-1250); its buttons are Cancel and Delete.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Delete 1 empty Area or Topic?} other{Delete {count} empty Areas and Topics?}}'**
  String groomingEmptyDeleteQuestion(int count);

  /// The body of the dialog 'groomingEmptyDeleteQuestion' on the page Grooming (obf-1250).
  ///
  /// In en, this message translates to:
  /// **'This cannot be undone.'**
  String get groomingEmptyDeleteBody;

  /// The type of an AXT record of a Person (obf-1033), shown under the record on the page of an AXT file.
  ///
  /// In en, this message translates to:
  /// **'Person'**
  String get axtTypePerson;

  /// The tick on the page of an app's first AXT file (obf-1033, ADR 0085), ticked at first: ticked, Accept remembers the sender and its later files come in without asking.
  ///
  /// In en, this message translates to:
  /// **'Always take from this sender'**
  String get axtRemember;

  /// The button that takes the ticked records of an app's first AXT file (obf-1033), and on the popup of an app nearby lets it send.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get axtAccept;

  /// The button that takes nothing of an app's first AXT file and closes its page (obf-1033); on the popup of an app nearby it closes the connection.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get axtDecline;

  /// Announced when a file of a Remembered sender was taken on opening, without a page (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 record taken from {app}} other{{count} records taken from {app}}}'**
  String axtTakenFrom(int count, String app);

  /// As 'axtTakenFrom', for a sender whose file names no app (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 record taken from an app without a name} other{{count} records taken from an app without a name}}'**
  String axtTakenFromNoName(int count);

  /// The heading of the section on the Imports page that holds 'Take from an app nearby' (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'Apps nearby'**
  String get nearbyHeading;

  /// The row on the Imports page and the title of its page (obf-1033): another app on the same local network sends its records after scanning a QR code.
  ///
  /// In en, this message translates to:
  /// **'Take from an app nearby'**
  String get nearbyTake;

  /// The line under 'nearbyTake' on the Imports page (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'Another app on the same Wi-Fi scans a code and sends its records here.'**
  String get nearbyTakeDetail;

  /// The one line above the QR code on the page 'Take from an app nearby' (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'Scan this code in the other app; its records come into Unsorted.'**
  String get nearbyTakeHint;

  /// How many records came in while the page 'Take from an app nearby' is open (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No records taken yet} =1{1 record taken} other{{count} records taken}}'**
  String nearbyTakenCount(int count);

  /// The title of the popup when an app nearby that this phone does not know connects (obf-1033); its buttons are Decline and Accept.
  ///
  /// In en, this message translates to:
  /// **'Take records from {app}?'**
  String nearbyAskTitle(String app);

  /// As 'nearbyAskTitle', for an app that gives no name (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'Take records from an app without a name?'**
  String get nearbyAskTitleNoName;

  /// The body of the popup 'nearbyAskTitle' (obf-1033): the app's short key to compare with the one the other app shows.
  ///
  /// In en, this message translates to:
  /// **'Its key is {fingerprint}. Accepted, its records come in without asking from now on.'**
  String nearbyAskText(String fingerprint);

  /// Announced on the page 'Take from an app nearby' when a Device of the user's own connected; it is closed (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'That was your own Device: nothing was taken.'**
  String get nearbyOwnDevice;

  /// Announced when the page 'Take from an app nearby' could not start listening (obf-1033); a tap shows why.
  ///
  /// In en, this message translates to:
  /// **'Apps nearby cannot send here now.'**
  String get nearbyNotListening;

  /// The title of the dialog behind 'nearbyNotListening' (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'Not listening'**
  String get nearbyNotListeningTitle;

  /// Why apps nearby cannot send (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'This phone could not listen on its local network.'**
  String get nearbyNotListeningCause;

  /// What to do about 'nearbyNotListeningCause' (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'Connect to a Wi-Fi network and open the page again.'**
  String get nearbyNotListeningFix;

  /// The entry beside 'Export as AXT file…' on a Note, a selection, a Topic and an Area (obf-1033): scans the other app's QR code and sends the Notes over the local network.
  ///
  /// In en, this message translates to:
  /// **'Send to an app nearby…'**
  String get nearbySend;

  /// The title of the page that scans an app's code and sends the Notes to it (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'Send to an app nearby'**
  String get nearbySendTitle;

  /// The one line on the page 'Send to an app nearby' (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'Open “Take from an app nearby” in the other app and scan its code.'**
  String get nearbySendHint;

  /// The button that scans the other app's QR code with the camera (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'Scan its code'**
  String get nearbyScan;

  /// The progress line while Notes go to an app nearby (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Sending…} =1{Sending… 1 record sent} other{Sending… {count} records sent}}'**
  String nearbySending(int count);

  /// Announced when Notes went to an app nearby (obf-1033): how many went and how many the other app answered.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 record sent, {answered} answered} other{{count} records sent, {answered} answered}}'**
  String nearbySent(int count, int answered);

  /// Announced when sending to an app nearby did not happen (obf-1033); a tap shows why.
  ///
  /// In en, this message translates to:
  /// **'The Notes were not sent.'**
  String get nearbyNotSent;

  /// The title of the dialog behind 'nearbyNotSent' (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'Notes not sent'**
  String get nearbyNotSentTitle;

  /// Why the Notes were not sent: no AXT code was read (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'The picture holds no code of an app nearby.'**
  String get nearbyNoCode;

  /// What to do about 'nearbyNoCode' (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'Scan the code the other app shows under “Take from an app nearby”.'**
  String get nearbyNoCodeFix;

  /// Why the Notes were not sent: the code or key is the user's own (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'That code is one of your own Devices; the Notes are there already.'**
  String get nearbyOwnCode;

  /// What to do about 'nearbyOwnCode' (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'Scan the code of the other app instead.'**
  String get nearbyOwnCodeFix;

  /// Why the Notes were not sent: the other app declined (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'The other app took none of them.'**
  String get nearbyDeclined;

  /// What to do about 'nearbyDeclined' (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'Check what the other app takes, or send an AXT file instead.'**
  String get nearbyDeclinedFix;

  /// Why the Notes were not sent: no address of the code answered (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'The other app could not be reached.'**
  String get nearbyNotConnected;

  /// What to do about 'nearbyNotConnected' (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'Both on the same Wi-Fi? Keep its page open and scan again.'**
  String get nearbyNotConnectedFix;

  /// Why the Notes were not sent: the connection failed (obf-1033).
  ///
  /// In en, this message translates to:
  /// **'Sending broke off.'**
  String get nearbyBrokeOff;

  /// A Spotlight (obf-1043) on 'Take from an app nearby' on the Imports page (obf-1033). At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Another app on the same Wi-Fi sends its records here by a code.'**
  String get spotImportsNearby;

  /// A Spotlight (obf-1043) on Mail on the Imports page (obf-1323). At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Forward Mails to a mailbox of your own, and they come in as Notes.'**
  String get spotImportsMail;

  /// A Spotlight (obf-1043) on 'Always take from this sender' on the page of an AXT file (obf-1033). At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Ticked, this app\'s later files come in without asking.'**
  String get spotAxtRemember;

  /// The start page (obf-1276), one swipe left of the Agenda, with a button for every place of the app; its title and the sidebar's row.
  ///
  /// In en, this message translates to:
  /// **'Dashboard'**
  String get dashboardTitle;

  /// The heading over the Dashboard's navigation buttons (obf-1276).
  ///
  /// In en, this message translates to:
  /// **'Go to'**
  String get dashboardNavigation;

  /// The Dashboard's button to the Persons (obf-1276): the Area for people until People have a page of their own.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get dashboardPeople;

  /// The Dashboard's button to money (obf-1276): the Categories and payee rules until Finances have a page of their own.
  ///
  /// In en, this message translates to:
  /// **'Finances'**
  String get dashboardFinances;

  /// The Dashboard's button to the page of the Imports (obf-1276).
  ///
  /// In en, this message translates to:
  /// **'Imports'**
  String get dashboardImports;

  /// The count on the Dashboard's Agenda button (obf-1276): today's Occurrences of Routines and Reminders neither Done nor skipped.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 due today} other{{count} due today}}'**
  String dashboardDueToday(int count);

  /// The count on the Dashboard's Areas button (obf-1276): how many Notes are Unsorted.
  ///
  /// In en, this message translates to:
  /// **'{count} Unsorted'**
  String dashboardUnsorted(int count);

  /// The count on the Dashboard's People button (obf-1276): how many Persons there are.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Person} other{{count} People}}'**
  String dashboardPersons(int count);

  /// The count on the Dashboard's Finances button (obf-1276): how many Accounts there are.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Account} other{{count} Accounts}}'**
  String dashboardAccounts(int count);

  /// A Spotlight (obf-1043) on the Dashboard's buttons (obf-1276). At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Every place of the app starts here; the numbers say what waits.'**
  String get spotDashboardButtons;

  /// The heading over the Dashboard's Quick section (obf-1277), on its top (obf-1299): a button for each way to capture a Note, then Reminder.
  ///
  /// In en, this message translates to:
  /// **'Quick'**
  String get dashboardQuick;

  /// A Spotlight (obf-1043) on the Dashboard's Quick section (obf-1277): Text, Voice, Photo, Gallery, Paste, File, Editor and Reminder. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Each button captures a Note at once; Reminder sets one up.'**
  String get spotDashboardQuick;

  /// A Spotlight (obf-1043) on the Dashboard's Favourites (obf-1278), under the Quick section: one sentence of where a star is set; 'Add to Favourites' as the ⋮ menus name it. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Add to Favourites, in the ⋮ of an Area, Topic or card, lists it here.'**
  String get spotDashboardFavourites;

  /// A Spotlight (obf-1043) on the Dashboard's Favourites (obf-1278): the home-screen widget that opens one Area, Topic or Note (obf-1329), added from the phone's widget list. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'A home screen widget opens an Area, Topic or Note with one tap.'**
  String get spotDashboardPlaceWidget;

  /// A Spotlight (obf-1043) on the button of a change of Ask that shows its two versions beside each other (obf-1421), phone and desktop; 'Side by side' is the button's name. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Side by side shows the old and the new text next to each other.'**
  String get spotAskSideBySide;

  /// A Spotlight (obf-1043) on the button of the Note page's top bar that turns the page sideways (obf-1420); a PDF has the same button. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Turn a wide table, code or PDF sideways here, however you hold the phone.'**
  String get spotEditorTurn;

  /// A Spotlight (obf-1043) on Ask's model badge: the home-screen widget, and on the iPhone the Capture widget's choice and Control Center control, that opens Ask (obf-1337). At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Put the Ask widget on your home screen to ask with one tap.'**
  String get spotAskWidget;

  /// The Dashboard's button that opens the search over every Note filtered to the Logins (obf-1299).
  ///
  /// In en, this message translates to:
  /// **'Logins'**
  String get dashboardLogins;

  /// The Dashboard's button that opens the search over every Note filtered to the Tallies (obf-1299).
  ///
  /// In en, this message translates to:
  /// **'Tallies'**
  String get dashboardTallies;

  /// The Dashboard's button that opens the search over every Note filtered to the Shopping Lists (obf-1299).
  ///
  /// In en, this message translates to:
  /// **'Shopping Lists'**
  String get dashboardShoppingLists;

  /// The Dashboard's button that opens the search over every Note filtered to the Checklists (obf-1299).
  ///
  /// In en, this message translates to:
  /// **'Checklists'**
  String get dashboardChecklists;

  /// The count on the Dashboard's Logins button (obf-1299): how many Logins there are.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Login} other{{count} Logins}}'**
  String dashboardLoginCount(int count);

  /// The count on the Dashboard's Tallies button (obf-1299): how many Tallies there are.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Tally} other{{count} Tallies}}'**
  String dashboardTallyCount(int count);

  /// The count on the Dashboard's Shopping Lists button (obf-1299): how many Shopping Lists there are.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Shopping List} other{{count} Shopping Lists}}'**
  String dashboardShoppingListCount(int count);

  /// The count on the Dashboard's Checklists button (obf-1299): how many Checklists there are.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Checklist} other{{count} Checklists}}'**
  String dashboardChecklistCount(int count);

  /// Title of the fingerprint, face or PIN request behind a Kind button of the Dashboard (Logins, Tallies, Shopping Lists, Checklists, obf-1299) while a locked Area holding such Notes is closed: given, those Areas open and the search lists their Notes too.
  ///
  /// In en, this message translates to:
  /// **'Show those in locked Areas too'**
  String get dashboardKindUnlock;

  /// A Spotlight (obf-1043) on the Dashboard's Logins button (obf-1299): it and Tallies, Shopping Lists and Checklists open the search with a Kind filter typed in. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Logins, Tallies and lists each open the search, showing only that Kind.'**
  String get spotDashboardKinds;

  /// The hint in the search field of the People page (obf-1280), which finds Persons only, by their names, company, emails and phone numbers.
  ///
  /// In en, this message translates to:
  /// **'Search People'**
  String get peopleSearchHint;

  /// The button beside the People page's search (obf-1280) that empties the search and lists every Person again.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get peopleAll;

  /// An action of the People page (obf-1280): asks a name and makes a Person of it in the Area for people. Also the title of the dialog that asks the name.
  ///
  /// In en, this message translates to:
  /// **'New Person'**
  String get peopleNew;

  /// The People page (obf-1280) while there is no Person; 'New Person' as its button says.
  ///
  /// In en, this message translates to:
  /// **'No People yet. Import them or make a New Person.'**
  String get peopleNoneYet;

  /// The People page (obf-1280) while its search finds no Person.
  ///
  /// In en, this message translates to:
  /// **'No Person matches.'**
  String get peopleNothingFound;

  /// An action of the People page (obf-1281) and the title of its page: joins two Persons that are one person into one, field by field. Join is not Merge.
  ///
  /// In en, this message translates to:
  /// **'Join two Persons'**
  String get peopleJoin;

  /// Phone announcement (obf-1281) when Join two Persons is tapped while not exactly two Persons are ticked; it starts Select.
  ///
  /// In en, this message translates to:
  /// **'Tick the two Persons to join, then tap Join two Persons.'**
  String get peopleJoinSelect;

  /// Desktop notice (obf-1281) when Join two Persons is clicked while not exactly two Persons are selected.
  ///
  /// In en, this message translates to:
  /// **'Select the two Persons to join with Ctrl+click, then click Join two Persons.'**
  String get deskPeopleJoinSelect;

  /// The line under the title of the Join page (obf-1281): the Person kept and the one moved to the trash.
  ///
  /// In en, this message translates to:
  /// **'{keep} stays and takes what you pick; {other} goes to the trash. The phone numbers, email and postal addresses of both stay, each once.'**
  String peopleJoinKeeps(String keep, String other);

  /// A choice on the Join page (obf-1281): take the left Person's value, the one kept.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get peopleJoinLeft;

  /// A choice on the Join page (obf-1281): take the right Person's value.
  ///
  /// In en, this message translates to:
  /// **'Right'**
  String get peopleJoinRight;

  /// A choice on the Join page (obf-1281) for the Name and the Description: keep both, the other name as the first line of the Description.
  ///
  /// In en, this message translates to:
  /// **'Both'**
  String get peopleJoinBoth;

  /// The main action of the Join page (obf-1281).
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get peopleJoinDo;

  /// Announcement after a Join of two Persons (obf-1281), with Undo.
  ///
  /// In en, this message translates to:
  /// **'Persons joined'**
  String get peopleJoined;

  /// Announcement on the phone and notice on the desktop (obf-1281) when the two Persons selected for Join two Persons may not be joined: the same Person twice.
  ///
  /// In en, this message translates to:
  /// **'These two cannot be joined: it is the same Person twice.'**
  String get peopleJoinRefusedSame;

  /// Announcement on the phone and notice on the desktop (obf-1281) when the two Persons selected for Join two Persons may not be joined: one of them is no Person this Device may change.
  ///
  /// In en, this message translates to:
  /// **'These two cannot be joined: you may not change one of them here.'**
  String get peopleJoinRefusedMayNotChange;

  /// Announcement on the phone and notice on the desktop (obf-1281) when the two Persons selected for Join two Persons may not be joined: the two are in different Areas and one is a Shared Area.
  ///
  /// In en, this message translates to:
  /// **'These two cannot be joined: they are in different Areas, one of them a Shared Area. File them in the same Area first.'**
  String get peopleJoinRefusedSharedArea;

  /// Announcement on the phone and notice on the desktop (obf-1281) when the two Persons selected for Join two Persons may not be joined: one is Hidden from AI and the other shared.
  ///
  /// In en, this message translates to:
  /// **'These two cannot be joined: one is Hidden from AI and the other is shared. Show it to the AI first.'**
  String get peopleJoinRefusedHiddenFromAi;

  /// A Spotlight (obf-1043) on the People page's actions (obf-1280): New Person and the imports, and Select in its bar. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Make a Person or import them here; Select acts on several cards at once.'**
  String get spotPeopleActions;

  /// A Spotlight (obf-1043) on a group of Persons that are one on the page Grooming (obf-1282): one sentence of what it does. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Persons that are one show here; Do it joins them.'**
  String get spotGroomingSamePerson;

  /// A Spotlight (obf-1043) on the People page's Join two Persons (obf-1281). At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Select two Persons that are one; Join two Persons makes one of them.'**
  String get spotPeopleJoin;

  /// The Finances page's search (obf-1283), which finds Accounts only.
  ///
  /// In en, this message translates to:
  /// **'Search Accounts'**
  String get financesSearchHint;

  /// The Finances page's action (obf-1283) that asks a name and a currency and makes an Account; also the name dialog's title.
  ///
  /// In en, this message translates to:
  /// **'New Account'**
  String get financesNewAccount;

  /// Title of the list of Accounts the Finances page's Import statement (obf-1283) asks from while there are more than one.
  ///
  /// In en, this message translates to:
  /// **'Import into which Account?'**
  String get financesImportInto;

  /// Heading of the Finances page's card (obf-1283) of the current month across all Accounts.
  ///
  /// In en, this message translates to:
  /// **'This month'**
  String get financesThisMonth;

  /// On the Finances page's This month card (obf-1283): the money that came in this month, transfers left out.
  ///
  /// In en, this message translates to:
  /// **'In'**
  String get financesIn;

  /// On the Finances page's This month card (obf-1283): the money that went out this month, transfers left out.
  ///
  /// In en, this message translates to:
  /// **'Out'**
  String get financesOut;

  /// On the Finances page's This month card (obf-1283): In and Out added, what is left of the month.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get financesLeft;

  /// On the Finances page's This month card (obf-1283): heads the 3 categories most spent on this month.
  ///
  /// In en, this message translates to:
  /// **'Most spent on'**
  String get financesMostSpent;

  /// On the Finances page's This month card (obf-1283): heads the sums of the Accounts without a currency.
  ///
  /// In en, this message translates to:
  /// **'No currency'**
  String get financesNoCurrency;

  /// The Finances page (obf-1283) while there is no Account.
  ///
  /// In en, this message translates to:
  /// **'No Accounts yet. Make a New Account.'**
  String get financesNoneYet;

  /// The Finances page (obf-1283) while its search finds no Account.
  ///
  /// In en, this message translates to:
  /// **'No Account matches.'**
  String get financesNothingFound;

  /// A Spotlight (obf-1043) on the Finances page's actions (obf-1283): Import statement, Categories, Payee rules and New Account. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Import a statement, sort by categories or make a New Account here.'**
  String get spotFinancesActions;

  /// Tooltip of the tune button on a Relation's row in the Note editor (obf-1352), where this Device may change the Note holding it, and the title of its dialog: the kind of the Relation as radio buttons, worded from the Note open, and its note, with Save.
  ///
  /// In en, this message translates to:
  /// **'Change Relation'**
  String get editRelation;

  /// Tooltip of the pencil on a Relation's row in the Note editor (obf-1352): opens the Note at the Relation's other end in its own editor on top of this one; Back comes back.
  ///
  /// In en, this message translates to:
  /// **'Open the other Note'**
  String get relationOpenNote;

  /// The button in the Routine editor of a saved repeating Routine (obf-1378) that opens the dialog Pause this Routine; never on a Reminder. While paused it changes the back-on day.
  ///
  /// In en, this message translates to:
  /// **'Pause…'**
  String get routinePause;

  /// Title of the dialog Pause… opens in the Routine editor (obf-1378): a calendar to pick the first day the Routine runs again, or none, with Cancel and OK.
  ///
  /// In en, this message translates to:
  /// **'Pause this Routine'**
  String get routinePauseTitle;

  /// In the dialog Pause this Routine (obf-1378): the switch that offers a day the Routine runs again by itself; off pauses it until Unpause.
  ///
  /// In en, this message translates to:
  /// **'Come back by itself on a day?'**
  String get routinePauseBackOnAsk;

  /// In the dialog Pause this Routine (obf-1378), above the calendar: the day picked is the first day the Routine runs again; without one it stays paused until Unpause.
  ///
  /// In en, this message translates to:
  /// **'Pick the first day it runs again, or none to pause it until you unpause it.'**
  String get routinePauseBackOnHint;

  /// The line of a Routine paused until Unpause (obf-1378), in the Routine editor, in All Routines and Reminders and on its Note's card.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get routinePaused;

  /// The line of a Routine paused until a day (obf-1378), in the Routine editor, in All Routines and Reminders and on its Note's card: the first day it runs again, a short date in words.
  ///
  /// In en, this message translates to:
  /// **'Back on {day}'**
  String routineBackOn(String day);

  /// The button in the Routine editor of a paused Routine (obf-1378): ends the pause at once.
  ///
  /// In en, this message translates to:
  /// **'Unpause'**
  String get routineUnpause;

  /// A Relation's kind holds in words from the Note that holds it (obf-1363): this Person holds the other, a bank account.
  ///
  /// In en, this message translates to:
  /// **'Holds'**
  String get relationHolds;

  /// A Relation's kind holds in words from the Note it points at (obf-1363): this bank account is held by the other, a Person.
  ///
  /// In en, this message translates to:
  /// **'Held by'**
  String get relationHeldBy;

  /// The heading of the bank accounts a Person holds, in the Person editor (obf-1363).
  ///
  /// In en, this message translates to:
  /// **'Bank accounts'**
  String get bankAccounts;

  /// The button in the Person editor that makes a bank account the Person holds (obf-1363): it asks for the IBAN, BIC and holder.
  ///
  /// In en, this message translates to:
  /// **'Add bank account…'**
  String get bankAccountAdd;

  /// The title of the dialog of Add bank account… (obf-1363).
  ///
  /// In en, this message translates to:
  /// **'New bank account'**
  String get bankAccountNew;

  /// The field of a bank account's name, the bank's (obf-1363); it may stay empty.
  ///
  /// In en, this message translates to:
  /// **'Bank'**
  String get bankAccountBank;

  /// The field of a bank account's IBAN (obf-1363).
  ///
  /// In en, this message translates to:
  /// **'IBAN'**
  String get bankAccountIban;

  /// The field of a bank account's BIC (obf-1363).
  ///
  /// In en, this message translates to:
  /// **'BIC'**
  String get bankAccountBic;

  /// The field of the name of a bank account's holder, as the bank has it (obf-1363).
  ///
  /// In en, this message translates to:
  /// **'Account holder'**
  String get bankAccountHolder;

  /// Under an IBAN whose ISO 13616 check fails (obf-1363). It is kept anyway.
  ///
  /// In en, this message translates to:
  /// **'Check this IBAN: its check digits do not match.'**
  String get bankAccountIbanInvalid;

  /// In the dialog New bank account while all its fields are empty (obf-1363).
  ///
  /// In en, this message translates to:
  /// **'Type an IBAN, a BIC, a holder or a bank.'**
  String get bankAccountNothing;

  /// The line on a bank account's card and page naming the Persons who hold it (obf-1363); names are joined by commas.
  ///
  /// In en, this message translates to:
  /// **'Held by {names}'**
  String bankAccountHeldBy(String names);

  /// The tooltip of the button beside an IBAN that copies it without spaces (obf-1363).
  ///
  /// In en, this message translates to:
  /// **'Copy IBAN'**
  String get bankAccountCopyIban;

  /// The message after Copy IBAN (obf-1363).
  ///
  /// In en, this message translates to:
  /// **'IBAN copied'**
  String get bankAccountIbanCopied;

  /// The switch of an Account (obf-1363): on, it is the person's own and counts in Finances' list and totals; off, it is someone else's, kept on their Person.
  ///
  /// In en, this message translates to:
  /// **'Mine'**
  String get accountMine;

  /// The line under the switch Mine of an Account (obf-1363).
  ///
  /// In en, this message translates to:
  /// **'Count it in Finances and its totals'**
  String get accountMineDetail;

  /// The heading of an Account's IBAN, BIC and holder in its editor (obf-1363).
  ///
  /// In en, this message translates to:
  /// **'Account details'**
  String get accountDetails;

  /// The heading of an Account's payment card in its editor (obf-1379): number, expiry, name on card and security code.
  ///
  /// In en, this message translates to:
  /// **'Card'**
  String get accountCard;

  /// The button on the Finances page that makes a new Account holding a payment card (obf-1379).
  ///
  /// In en, this message translates to:
  /// **'Add card…'**
  String get cardAdd;

  /// The title of the dialog of Add card… (obf-1379).
  ///
  /// In en, this message translates to:
  /// **'New card'**
  String get cardNew;

  /// The field of the new card Account's name, such as the bank's or the card's (obf-1379); it may stay empty.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get cardTitle;

  /// The field of a payment card's number (obf-1379).
  ///
  /// In en, this message translates to:
  /// **'Card number'**
  String get cardNumber;

  /// The field of a payment card's expiry, month and year (obf-1379).
  ///
  /// In en, this message translates to:
  /// **'Valid until (MM/YY)'**
  String get cardExpiry;

  /// The field of the name printed on a payment card (obf-1379).
  ///
  /// In en, this message translates to:
  /// **'Name on card'**
  String get cardNameOnCard;

  /// The field of a payment card's security code, kept secret like a password (obf-1379).
  ///
  /// In en, this message translates to:
  /// **'Security code'**
  String get cardCode;

  /// Under a card number whose Luhn check fails (obf-1379). It is kept anyway.
  ///
  /// In en, this message translates to:
  /// **'Check this number: its check digit does not match.'**
  String get cardNumberInvalid;

  /// Under the card number field when it holds something else (obf-1379).
  ///
  /// In en, this message translates to:
  /// **'A card number has 12 to 19 digits.'**
  String get cardNumberBad;

  /// Under the expiry field when it holds no month and year (obf-1379).
  ///
  /// In en, this message translates to:
  /// **'Type the month and year, such as 08/27.'**
  String get cardExpiryBad;

  /// The mark of a payment card past its expiry month (obf-1379).
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get cardExpired;

  /// In the dialog New card while its fields are empty (obf-1379).
  ///
  /// In en, this message translates to:
  /// **'Type a card number or a name.'**
  String get cardNothing;

  /// The tooltip of the button that shows a payment card's whole number (obf-1379).
  ///
  /// In en, this message translates to:
  /// **'Show card number'**
  String get cardShowNumber;

  /// The tooltip of the button that hides a payment card's number again (obf-1379).
  ///
  /// In en, this message translates to:
  /// **'Hide card number'**
  String get cardHideNumber;

  /// The tooltip of the button that shows a payment card's security code (obf-1379).
  ///
  /// In en, this message translates to:
  /// **'Show security code'**
  String get cardShowCode;

  /// The tooltip of the button that hides a payment card's security code again (obf-1379).
  ///
  /// In en, this message translates to:
  /// **'Hide security code'**
  String get cardHideCode;

  /// The tooltip of the button that copies a payment card's number without spaces (obf-1379).
  ///
  /// In en, this message translates to:
  /// **'Copy card number'**
  String get cardCopyNumber;

  /// The tooltip of the button that copies a payment card's expiry as MM/YY (obf-1379).
  ///
  /// In en, this message translates to:
  /// **'Copy expiry'**
  String get cardCopyExpiry;

  /// The tooltip of the button that copies the name on a payment card (obf-1379).
  ///
  /// In en, this message translates to:
  /// **'Copy name on card'**
  String get cardCopyName;

  /// The tooltip of the button that copies a payment card's security code (obf-1379).
  ///
  /// In en, this message translates to:
  /// **'Copy security code'**
  String get cardCopyCode;

  /// A Spotlight (obf-1043) on First day of the week in the Settings under Look (obf-1376): one sentence of what it does. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Pick the day your weeks start on, for the Agenda, Routines and the Month calendar.'**
  String get spotSettingsFirstDay;

  /// A Spotlight (obf-1043) on Pictograms in the Settings under Look (obf-1422): one sentence of what it does. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Switch on Pictograms: every button shows a large symbol with its text small underneath.'**
  String get spotSettingsPictograms;

  /// A Spotlight (obf-1043) on Pause… in the Routine editor (obf-1378): one sentence of what it does. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'On vacation? Pause… stops this Routine until a day you pick or until Unpause.'**
  String get spotRoutinePause;

  /// A Spotlight (obf-1043) on Add bank account… of a Person (obf-1363): one sentence of what it does. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Keep this Person\'s bank accounts here, with IBAN, BIC and holder.'**
  String get spotPersonBankAccounts;

  /// A Spotlight (obf-1043) on Add card… on the Finances page (obf-1379): one sentence of what it does. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'Add card… keeps a payment card in an Account, its number and code hidden.'**
  String get spotFinancesAddCard;

  /// Tooltip and screen reader label of the ⋮ at the end of an Attachment's row (obf-1401): opens what can be done with the file.
  ///
  /// In en, this message translates to:
  /// **'More for {name}'**
  String attachmentMenu(String name);

  /// Entry of an Attachment row's menu (obf-1401): opens the file, as a tap on the row does.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get attachmentOpen;

  /// Entry of an Attachment row's menu on the desktop (obf-1401): saves a copy of the file where the user picks.
  ///
  /// In en, this message translates to:
  /// **'Save as…'**
  String get attachmentSaveAs;

  /// Title of the desktop's file dialog that saves a copy of an Attachment (obf-1401).
  ///
  /// In en, this message translates to:
  /// **'Save Attachment'**
  String get attachmentSaveTitle;

  /// Announcement at the top when an attached file could not be shared to another app (obf-1401); its tap gives the reason.
  ///
  /// In en, this message translates to:
  /// **'An Attachment was not shared.'**
  String get attachmentNotShared;

  /// Title of the details of that announcement.
  ///
  /// In en, this message translates to:
  /// **'Attachment not shared'**
  String get attachmentNotSharedTitle;

  /// Cause in the details when an Attachment could not be shared because its copy could not be written (obf-1401).
  ///
  /// In en, this message translates to:
  /// **'The file could not be written for the other app.'**
  String get attachmentNotWrittenCause;

  /// Cause in the details when no app took a shared Attachment (obf-1401).
  ///
  /// In en, this message translates to:
  /// **'No app here can take the file.'**
  String get attachmentNoAppCause;

  /// Announcement at the top of the desktop when a copy of an attached file could not be saved (obf-1401); its click gives the reason.
  ///
  /// In en, this message translates to:
  /// **'An Attachment was not saved.'**
  String get attachmentNotSaved;

  /// Title of the details of that announcement.
  ///
  /// In en, this message translates to:
  /// **'Attachment not saved'**
  String get attachmentNotSavedTitle;

  /// Cause in the details when a copy of an Attachment could not be saved on the desktop (obf-1401).
  ///
  /// In en, this message translates to:
  /// **'The file could not be written there.'**
  String get attachmentNotSavedCause;

  /// Fix in the details of that announcement.
  ///
  /// In en, this message translates to:
  /// **'Pick another folder and save it again; the Attachment itself is untouched.'**
  String get attachmentNotSavedFix;

  /// A Spotlight (obf-1043) on the ⋮ of an Attachment's row (obf-1401): one sentence of what it does. At most 15 words.
  ///
  /// In en, this message translates to:
  /// **'The ⋮ of an attached file hands out a copy or moves it to another Note.'**
  String get spotAttachmentMenu;

  /// Entry in the menu of an Attachment's row on the phone (obf-1403), for a file left to a computer whose text was not read yet: reads its text on this phone now.
  ///
  /// In en, this message translates to:
  /// **'Read text now'**
  String get attachmentReadNow;

  /// Entry in the menu of an Attachment's row (obf-1404): opens the Note picker and moves this file to the Note picked.
  ///
  /// In en, this message translates to:
  /// **'Move to another Note…'**
  String get attachmentMoveTo;

  /// Entry in the menu of an Attachment's row (obf-1404): makes a new Note in the same Area holding this file, its text the Note's text.
  ///
  /// In en, this message translates to:
  /// **'Make a Note of it'**
  String get attachmentMakeNote;

  /// Announcement after an Attachment moved to another Note (obf-1404). {title} is that Note's title.
  ///
  /// In en, this message translates to:
  /// **'Moved to “{title}”'**
  String attachmentMoved(String title);

  /// Entry in the menu of an Attachment's row for a contact file (obf-1405) or a calendar file (obf-1407): imports what the file holds.
  ///
  /// In en, this message translates to:
  /// **'Import…'**
  String get attachmentImport;

  /// Announcement at the top after Read text now (obf-1403) read an attached file that holds no text.
  ///
  /// In en, this message translates to:
  /// **'No text was found in the Attachment.'**
  String get attachmentNoText;

  /// Dimmed line under an Attachment's row on the phone while its text is read because the user asked with Read text now (obf-1403).
  ///
  /// In en, this message translates to:
  /// **'Reading the text…'**
  String get attachmentReadingNow;

  /// Announcement at the top when Move to another Note… or Make a Note of it (obf-1404) was refused; its tap gives the reason.
  ///
  /// In en, this message translates to:
  /// **'An Attachment was not moved.'**
  String get attachmentNotMoved;

  /// Title of the details of that announcement.
  ///
  /// In en, this message translates to:
  /// **'Attachment not moved'**
  String get attachmentNotMovedTitle;

  /// Cause in those details: a Note went to the trash, or the file is no longer there, since the menu opened.
  ///
  /// In en, this message translates to:
  /// **'The Attachment or one of the Notes was changed meanwhile.'**
  String get attachmentNotMovedCause;

  /// Title of the question asked before a contact file attached to a Note is imported (obf-1405).
  ///
  /// In en, this message translates to:
  /// **'Import these contacts?'**
  String get attachmentImportPeopleTitle;

  /// Body of the question asked before a contact file attached to a Note is imported (obf-1405). {count} is the number of contacts the file holds.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{The file holds 1 contact. It becomes a Person.} other{The file holds {count} contacts. Each becomes a Person.}}'**
  String attachmentImportPeople(int count);

  /// Announcement when a contact file attached to a Note holds nothing to import (obf-1405).
  ///
  /// In en, this message translates to:
  /// **'The file holds no contact.'**
  String get attachmentImportNoPeople;

  /// Title of the preview shown before a calendar file attached to a Note is imported (obf-1407).
  ///
  /// In en, this message translates to:
  /// **'Import these events?'**
  String get attachmentImportEventsTitle;

  /// Line of the calendar file import's preview over the events that will be imported (obf-1407).
  ///
  /// In en, this message translates to:
  /// **'Each becomes a Reminder.'**
  String get attachmentImportEventsBecome;

  /// Heading of the calendar file import's preview over the events that are skipped, each with its reason (obf-1407).
  ///
  /// In en, this message translates to:
  /// **'Not imported'**
  String get attachmentImportEventsSkipped;

  /// Announcement or line when a calendar file attached to a Note holds nothing to import (obf-1407).
  ///
  /// In en, this message translates to:
  /// **'The file holds no event that can be imported.'**
  String get attachmentImportNoEvents;

  /// Announcement after a calendar file attached to a Note was imported (obf-1407). {count} is the number of Reminders made.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 Reminder made.} other{{count} Reminders made.}}'**
  String attachmentImportedEvents(int count);

  /// Reason beside an event the calendar file import skips (obf-1407): the event is cancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get calendarSkipCancelled;

  /// Reason beside an event the calendar file import skips (obf-1407): the event has no start.
  ///
  /// In en, this message translates to:
  /// **'Has no date'**
  String get calendarSkipNoStart;

  /// Reason beside an event the calendar file import skips (obf-1407): the event has no title.
  ///
  /// In en, this message translates to:
  /// **'Has no title'**
  String get calendarSkipNoTitle;

  /// Reason beside an event the calendar file import skips (obf-1407): its repetition has no rule in the app, or leaves out single dates.
  ///
  /// In en, this message translates to:
  /// **'Repeats in a way Old Brain Fix cannot repeat'**
  String get calendarSkipRepetition;

  /// Reason beside an event the calendar file import skips (obf-1407): a one-time event in the past, or a series with no date left.
  ///
  /// In en, this message translates to:
  /// **'Is already over'**
  String get calendarSkipPast;

  /// Reason beside an event the calendar file import skips (obf-1407): it was imported before, or is the app's own.
  ///
  /// In en, this message translates to:
  /// **'Is already here'**
  String get calendarSkipAlready;

  /// Line under an event in the calendar file import's preview (obf-1407) whose time is given for a named time zone: the app takes the time as written. {zone} is the zone's name from the file, like Europe/Berlin.
  ///
  /// In en, this message translates to:
  /// **'Time as written for {zone}, not converted'**
  String calendarEventZone(String zone);

  /// Announcement when a calendar file attached to a Note cannot be read (obf-1407).
  ///
  /// In en, this message translates to:
  /// **'The file is not a calendar file Old Brain Fix can read.'**
  String get calendarNotRead;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['de', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
