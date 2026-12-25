import Foundation

/// One Area, Topic or Note of the list the app hands the place widgets
/// (obf-1329), as lib/src/place_widget.dart writes it: its look while its
/// Area is not locked, only its id and kind while it is. The rules are
/// android/…/PlaceWidgetPlan.kt's; the app and the Widgets extension
/// both compile this file.
struct WidgetPlace: Equatable {
  static let areaKind = "area"
  static let topicKind = "topic"
  static let noteKind = "note"

  let id: String
  let kind: String
  var locked = false
  var name = ""
  /// Where it lies, "Area" or "Area / Topic"; empty for an Area.
  var within = ""
  var glyph = ""
  /// Its Area's colour and the colour of the words on it, as 0xRRGGBB;
  /// nil without one.
  var colour: Int?
  var ink: Int?

  init(
    id: String, kind: String, locked: Bool = false, name: String = "", within: String = "",
    glyph: String = "", colour: Int? = nil, ink: Int? = nil
  ) {
    self.id = id
    self.kind = kind
    self.locked = locked
    self.name = name
    self.within = within
    self.glyph = glyph
    self.colour = colour
    self.ink = ink
  }

  /// The place `json` holds; nil without an id or of an unknown kind.
  init?(json: [String: Any]) {
    guard let id = json["id"] as? String, !id.isEmpty,
      let kind = json["kind"] as? String,
      [Self.areaKind, Self.topicKind, Self.noteKind].contains(kind)
    else { return nil }
    self.init(
      id: id, kind: kind, locked: json["locked"] as? Bool ?? false,
      name: json["name"] as? String ?? "", within: json["within"] as? String ?? "",
      glyph: json["glyph"] as? String ?? "", colour: Self.rgb(json["colour"]),
      ink: Self.rgb(json["ink"]))
  }

  /// What a tap opens: a Note's link, or an Area's or Topic's.
  var link: WidgetLink { Self.link(kind: kind, id: id) }

  /// The link of the place `id` of `kind`.
  static func link(kind: String, id: String) -> WidgetLink {
    .place(kind: kind == noteKind ? "note" : "area", id: id)
  }

  /// The kind its id says: `note:`, `topic:` or `area:` before it.
  static func kind(of id: String) -> String {
    if id.hasPrefix("note:") { return noteKind }
    if id.hasPrefix("topic:") { return topicKind }
    return areaKind
  }

  /// `RRGGBB` as 0xRRGGBB, or nil when it is no such colour.
  private static func rgb(_ value: Any?) -> Int? {
    guard let text = value as? String, text.count == 6 else { return nil }
    return Int(text, radix: 16)
  }
}

/// The app's list for the place widgets: the places, and the words for a
/// locked and a gone one.
struct PlaceList: Equatable {
  let places: [WidgetPlace]
  /// "Locked".
  let locked: String
  /// "Not available here".
  let gone: String

  func place(_ id: String) -> WidgetPlace? { places.first { $0.id == id } }

  /// What a widget's settings offer: every place not in a locked Area,
  /// in the app's order.
  var offered: [WidgetPlace] { places.filter { !$0.locked } }
}

/// What a place widget's tile shows.
enum PlaceTile: Equatable {
  /// The place with its glyph, name and colour.
  case shown(WidgetPlace)
  /// Only a lock and the words, "Locked": its Area is locked.
  case locked(String)
  /// The words, "Not available here": the place is not listed, or none
  /// was picked.
  case gone(String)
}

enum PlaceWidgetPlan {
  /// The glyphs of a locked place's tile and of one that is gone.
  static let lock = "🔒"
  static let goneGlyph = "❔"

  /// The list in `data`; nil when there is none, it does not read, or it
  /// is of a later version (ADR 0034: 1 writes no `v`).
  static func list(_ data: Data?) -> PlaceList? {
    guard let data,
      let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    else { return nil }
    if let v = json["v"] {
      guard let number = v as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
        number.doubleValue == 1
      else { return nil }
    }
    return PlaceList(
      places: (json["places"] as? [Any] ?? []).compactMap {
        ($0 as? [String: Any]).flatMap(WidgetPlace.init(json:))
      },
      locked: json["locked"] as? String ?? "",
      gone: json["gone"] as? String ?? "")
  }

  /// What the tile of the place `id` shows in `list`: the place as the
  /// list has it now, so a rename or a new colour shows; only the lock
  /// while it lies in a locked Area. A place no longer listed, such as
  /// one deleted or a Note no longer starred, is gone, as is a tile with
  /// nothing picked or before the app handed a list over. A widget keeps
  /// nothing but the id, so nothing of a place shows once it is locked.
  static func tile(_ list: PlaceList?, id: String?) -> PlaceTile {
    guard let list, let id else { return .gone(list?.gone ?? "") }
    guard let place = list.place(id) else { return .gone(list.gone) }
    return place.locked ? .locked(list.locked) : .shown(place)
  }
}
