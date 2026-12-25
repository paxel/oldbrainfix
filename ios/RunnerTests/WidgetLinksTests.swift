import XCTest

@testable import Runner

/// The links a widget or a control opens the app with (#242): each reads
/// back as it was made, ids of any characters included, and nothing
/// else is taken for one.
class WidgetLinksTests: XCTestCase {
  func testEveryLinkReadsBackAsItWasMade() {
    let links: [WidgetLink] = [
      .agenda, .unsorted,
      .pick(session: "s-1", occurrence: "2026-10-24T18:00", note: "n-2"),
      .capture("voice"), .capture("text"), .capture("photo"),
      .place(kind: "note", id: "note:a1"), .place(kind: "area", id: "topic:b2"),
    ]
    for link in links {
      XCTAssertEqual(WidgetLink(url: link.url), link, link.url.absoluteString)
      XCTAssertEqual(link.url.scheme, "oldbrainfix")
    }
    XCTAssertEqual(WidgetLink.capture("voice").url.absoluteString, "oldbrainfix://capture/voice")
    XCTAssertEqual(WidgetLink.agenda.url.absoluteString, "oldbrainfix://agenda")
  }

  func testIdsWithAnyCharacterSurvive() {
    let pick = WidgetLink.pick(session: "a&b=c", occurrence: "2026-10-24T08:00+x", note: "ä ö/?#")
    XCTAssertEqual(WidgetLink(url: pick.url), pick)
    let place = WidgetLink.place(kind: "note", id: "note:a/b?c#d ä")
    XCTAssertEqual(WidgetLink(url: place.url), place)
  }

  /// A place widget's link is the app's own (ADR 0046), as
  /// lib/src/alarm_platform.dart's `placeLink` and the core's AppLink
  /// read it: `:` encoded, which AppLink decodes as written.
  func testAPlaceLinkIsTheAppsOwn() {
    XCTAssertEqual(
      WidgetLink.place(kind: "note", id: "note:a1").url.absoluteString,
      "oldbrainfix://note/note%3Aa1")
    XCTAssertEqual(
      WidgetLink.place(kind: "area", id: "topic:b2").url.absoluteString,
      "oldbrainfix://area/topic%3Ab2")
    XCTAssertEqual(
      WidgetLink(url: URL(string: "oldbrainfix://area/area:x")!), .place(kind: "area", id: "area:x"))
  }

  func testNothingElseIsALink() throws {
    let urls = [
      "https://example.org/agenda", "file:///tmp/a.obfpack", "oldbrainfix://capture/video",
      "oldbrainfix://capture", "oldbrainfix://pick?session=s&occurrence=o",
      "oldbrainfix://settings", "oldbrainfix://note", "oldbrainfix://note/",
      "oldbrainfix://note/a/b", "oldbrainfix://topic/topic:x", "oldbrainfix://area/x?y=1",
    ]
    for text in urls {
      XCTAssertNil(WidgetLink(url: try XCTUnwrap(URL(string: text))), text)
    }
    XCTAssertEqual(
      WidgetLink(url: try XCTUnwrap(URL(string: "OldBrainFix://unsorted"))), .unsorted)
  }

  /// iOS opens the app with the links only for a scheme it declares,
  /// and Flutter must not push them as routes.
  func testTheAppDeclaresItsSchemeAndKeepsFlutterFromRouting() {
    let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
    XCTAssertTrue(
      types.contains { ($0["CFBundleURLSchemes"] as? [String] ?? []).contains(WidgetLink.scheme) })
    XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "FlutterDeepLinkingEnabled") as? Bool, false)
  }

  /// The Widgets extension rides inside the app with the app's version.
  func testTheWidgetsExtensionIsEmbedded() throws {
    let plugIns = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
    let widgets = try XCTUnwrap(Bundle(url: plugIns.appendingPathComponent("Widgets.appex")))
    XCTAssertEqual(widgets.bundleIdentifier, "io.github.paxel.oldbrainfix.Widgets")
    XCTAssertEqual(
      widgets.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
      Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
    let point = (widgets.object(forInfoDictionaryKey: "NSExtension") as? [String: Any])?[
      "NSExtensionPointIdentifier"] as? String
    XCTAssertEqual(point, "com.apple.widgetkit-extension")
  }

  func testTheCaptureModesAreThoseOfCaptureRequests() {
    // lib/src/capture_requests.dart's CaptureMode names.
    XCTAssertEqual(Set(WidgetLink.modes), ["text", "voice", "photo", "ask"])
  }
}

/// A Tally's quick actions on the app icon (#284): the one added comes
/// first and once, and no more show than iOS lists.
class TallyQuickActionsTests: XCTestCase {
  func testTheTallyAddedComesFirstAndOnce() {
    let tallies = [(note: "a", label: "Water"), (note: "b", label: "Weight")]
    let merged = TallyQuickActions.merged(tallies, adding: "b", label: "Body weight")
    XCTAssertEqual(merged.map { $0.note }, ["b", "a"])
    XCTAssertEqual(merged.map { $0.label }, ["Body weight", "Water"])
  }

  func testNoMoreThanIosShows() {
    let tallies = (1...4).map { (note: "n\($0)", label: "T\($0)") }
    let merged = TallyQuickActions.merged(tallies, adding: "new", label: "New")
    XCTAssertEqual(merged.count, TallyQuickActions.limit)
    XCTAssertEqual(merged.map { $0.note }, ["new", "n1", "n2", "n3"])
  }
}

/// The place widget's rules (obf-1329), as android/…/PlaceWidgetPlanTest.kt
/// checks them: the app's list, what a tile shows and what it opens.
class PlaceWidgetPlanTests: XCTestCase {
  /// As lib/src/place_widget.dart writes it.
  private let handed = """
    {"locked": "Locked", "gone": "Not available here", "places": [
      {"id": "area:home", "kind": "area", "name": "Home", "glyph": "H", "colour": "C62828", "ink": "FFFFFF"},
      {"id": "topic:repairs", "kind": "topic", "name": "Repairs", "within": "Home",
       "glyph": "R", "colour": "C62828", "ink": "FFFFFF"},
      {"id": "area:vault", "kind": "area", "locked": true},
      {"id": "topic:bank", "kind": "topic", "locked": true},
      {"id": "note:roof", "kind": "note", "name": "Fix the roof", "within": "Home / Repairs",
       "glyph": "N", "colour": "C62828", "ink": "FFFFFF"},
      {"id": "note:pin", "kind": "note", "locked": true},
      {"id": "", "kind": "area", "name": "No id"},
      {"id": "x:1", "kind": "folder", "name": "Unknown kind"}
    ]}
    """

  private func handedList() throws -> PlaceList {
    try XCTUnwrap(PlaceWidgetPlan.list(Data(handed.utf8)))
  }

  func testReadsTheListAsTheAppWritesIt() throws {
    let places = try handedList()
    XCTAssertEqual(
      places.places.map(\.id),
      ["area:home", "topic:repairs", "area:vault", "topic:bank", "note:roof", "note:pin"])
    let repairs = try XCTUnwrap(places.place("topic:repairs"))
    XCTAssertEqual(repairs.name, "Repairs")
    XCTAssertEqual(repairs.within, "Home")
    XCTAssertEqual(repairs.glyph, "R")
    XCTAssertEqual(repairs.colour, 0xC62828)
    XCTAssertEqual(repairs.ink, 0xFFFFFF)
    XCTAssertEqual(
      places.place("area:vault"), WidgetPlace(id: "area:vault", kind: "area", locked: true))
    XCTAssertEqual(places.locked, "Locked")
    XCTAssertEqual(places.gone, "Not available here")
  }

  func testReadsNothingThatIsNoListOrOfALaterVersion() {
    XCTAssertNil(PlaceWidgetPlan.list(nil))
    XCTAssertNil(PlaceWidgetPlan.list(Data("not json".utf8)))
    XCTAssertNil(PlaceWidgetPlan.list(Data(#"{"v": 2, "places": []}"#.utf8)))
    XCTAssertEqual(PlaceWidgetPlan.list(Data("{}".utf8))?.places, [])
  }

  func testTheSettingsOfferNothingOfALockedArea() throws {
    XCTAssertEqual(
      try handedList().offered.map(\.id), ["area:home", "topic:repairs", "note:roof"])
  }

  func testATileShowsItsPlaceAsTheListHasItNow() throws {
    let places = try handedList()
    let repairs = try XCTUnwrap(places.place("topic:repairs"))
    XCTAssertEqual(PlaceWidgetPlan.tile(places, id: "topic:repairs"), .shown(repairs))
  }

  func testAPlaceInALockedAreaShowsOnlyTheLock() throws {
    let places = try handedList()
    for id in ["area:vault", "topic:bank", "note:pin"] {
      XCTAssertEqual(PlaceWidgetPlan.tile(places, id: id), .locked("Locked"), id)
    }
  }

  func testAPlaceNoLongerListedIsGoneAsIsATileWithNothingPicked() throws {
    let places = try handedList()
    XCTAssertEqual(PlaceWidgetPlan.tile(places, id: "topic:gone"), .gone("Not available here"))
    XCTAssertEqual(
      PlaceWidgetPlan.tile(places, id: "note:unstarred"), .gone("Not available here"))
    XCTAssertEqual(PlaceWidgetPlan.tile(places, id: nil), .gone("Not available here"))
    XCTAssertEqual(PlaceWidgetPlan.tile(nil, id: "area:home"), .gone(""))
  }

  func testATapOpensANoteOrAnAreaOrTopicByItsLink() throws {
    let places = try handedList()
    XCTAssertEqual(places.place("note:roof")?.link, .place(kind: "note", id: "note:roof"))
    XCTAssertEqual(places.place("topic:repairs")?.link, .place(kind: "area", id: "topic:repairs"))
    XCTAssertEqual(places.place("area:home")?.link, .place(kind: "area", id: "area:home"))
    // A picked place no longer listed still opens by its id.
    XCTAssertEqual(WidgetPlace.kind(of: "note:x"), WidgetPlace.noteKind)
    XCTAssertEqual(WidgetPlace.kind(of: "topic:x"), WidgetPlace.topicKind)
    XCTAssertEqual(WidgetPlace.kind(of: "area:x"), WidgetPlace.areaKind)
  }
}
