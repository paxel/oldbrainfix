import AppIntents
import SwiftUI
import WidgetKit

/// The place widget on the iPhone (obf-1329), small: an Area's, a
/// Topic's or a Note's glyph, colour and name, as android/…/PlaceWidget.kt
/// shows it, from the list the app writes into the App Group
/// (`WidgetFiles`); a tap opens it in the app through its link
/// (`WidgetLink.place`). Which place is picked in the widget's settings,
/// from what the app listed, those in a locked Area left out. A place in
/// a locked Area shows only a lock and "Locked"; its tap asks for Face
/// ID or the PIN in the app before it opens.
struct PlaceWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(
      kind: WidgetFiles.placeKind, intent: PlaceConfiguration.self, provider: PlaceProvider()
    ) { entry in
      PlaceWidgetView(entry: entry)
    }
    .configurationDisplayName("place.name")
    .description("place.description")
    .supportedFamilies([.systemSmall])
  }
}

/// An Area, Topic or Note as the widget's settings offer it, named by
/// its tile now: a place in a locked Area only as "Locked".
struct PlaceEntity: AppEntity {
  static let typeDisplayRepresentation: TypeDisplayRepresentation = "place.place"
  static let defaultQuery = PlaceQuery()

  let id: String
  let tile: PlaceTile

  /// The entity of the place `id` as `list` has it now; one not listed
  /// is gone, but still the one picked.
  init(_ id: String, in list: PlaceList?) {
    self.id = id
    tile = PlaceWidgetPlan.tile(list, id: id)
  }

  /// Where a tap goes: the place's link, by the kind its id says.
  var link: WidgetLink { WidgetPlace.link(kind: WidgetPlace.kind(of: id), id: id) }

  var displayRepresentation: DisplayRepresentation {
    switch tile {
    case .shown(let place):
      let within: LocalizedStringResource? = place.within.isEmpty ? nil : "\(place.within)"
      return DisplayRepresentation(title: "\(place.glyph) \(place.name)", subtitle: within)
    case .locked(let text):
      return DisplayRepresentation(title: "\(PlaceWidgetPlan.lock) \(text)")
    case .gone(let text):
      return DisplayRepresentation(title: "\(text)")
    }
  }
}

/// The places the app listed: any of them by id, as a picked one is
/// looked up, so every id gets its entity, and those not in a locked
/// Area as the settings' choice.
struct PlaceQuery: EntityQuery {
  func entities(for identifiers: [String]) async throws -> [PlaceEntity] {
    let list = PlaceWidgetPlan.list(WidgetFiles.readPlaces())
    return identifiers.map { PlaceEntity($0, in: list) }
  }

  func suggestedEntities() async throws -> [PlaceEntity] {
    let list = PlaceWidgetPlan.list(WidgetFiles.readPlaces())
    return (list?.offered ?? []).map { PlaceEntity($0.id, in: list) }
  }
}

/// Which place a widget shows, picked when it is edited; none until
/// then. Only its id is kept.
struct PlaceConfiguration: WidgetConfigurationIntent {
  static let title: LocalizedStringResource = "place.name"
  static let description = IntentDescription("place.description")

  @Parameter(title: "place.place") var place: PlaceEntity?

  init() {}
}

struct PlaceEntry: TimelineEntry {
  let date: Date
  let tile: PlaceTile
  /// Where a tap goes: the place's link, the app alone while none is
  /// picked.
  let link: URL
}

/// Nothing on the widget changes by itself: the app reloads it with
/// every list it hands over.
struct PlaceProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> PlaceEntry {
    PlaceEntry(
      date: Date(),
      tile: .shown(
        WidgetPlace(
          id: "", kind: WidgetPlace.areaKind, name: String(localized: "place.name"),
          glyph: "📁")),
      link: WidgetLink.agenda.url)
  }

  func snapshot(for configuration: PlaceConfiguration, in context: Context) async -> PlaceEntry {
    context.isPreview && configuration.place == nil
      ? placeholder(in: context) : Self.entry(configuration)
  }

  func timeline(for configuration: PlaceConfiguration, in context: Context) async -> Timeline<
    PlaceEntry
  > {
    Timeline(entries: [Self.entry(configuration)], policy: .never)
  }

  /// The tile of the place `configuration` picked, as the list has it
  /// now.
  static func entry(_ configuration: PlaceConfiguration) -> PlaceEntry {
    guard let id = configuration.place?.id else {
      return PlaceEntry(
        date: Date(), tile: .gone(String(localized: "place.pick")), link: WidgetLink.agenda.url)
    }
    let entity = PlaceEntity(id, in: PlaceWidgetPlan.list(WidgetFiles.readPlaces()))
    return PlaceEntry(date: Date(), tile: entity.tile, link: entity.link.url)
  }
}

struct PlaceWidgetView: View {
  let entry: PlaceEntry

  var body: some View {
    VStack(spacing: 6) {
      Text(verbatim: glyph).font(.system(size: 40))
      Text(verbatim: name)
        .font(.headline)
        .multilineTextAlignment(.center)
        .lineLimit(2)
        .minimumScaleFactor(0.7)
        .foregroundStyle(ink)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: name))
    .containerBackground(for: .widget) { background }
    .widgetURL(entry.link)
  }

  private var glyph: String {
    switch entry.tile {
    case .shown(let place): return place.glyph
    case .locked: return PlaceWidgetPlan.lock
    case .gone: return PlaceWidgetPlan.goneGlyph
    }
  }

  private var name: String {
    switch entry.tile {
    case .shown(let place): return place.name
    case .locked(let text), .gone(let text): return text
    }
  }

  /// The place's colour, the home screen's own look without one; a
  /// locked place shows none, so its colour does not tell its Area.
  private var background: Color {
    if case .shown(let place) = entry.tile, let colour = place.colour {
      return Self.color(colour)
    }
    return Color(uiColor: .systemBackground)
  }

  private var ink: Color {
    if case .shown(let place) = entry.tile, place.colour != nil, let ink = place.ink {
      return Self.color(ink)
    }
    return .primary
  }

  private static func color(_ rgb: Int) -> Color {
    Color(
      red: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255,
      blue: Double(rgb & 0xFF) / 255)
  }
}
