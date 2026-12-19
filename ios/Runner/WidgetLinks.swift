import Foundation

/// Where a tap on a widget or a control opens the app (#242), as a URL
/// of the app's own scheme, which SceneDelegate hands to `WidgetOpens`:
/// the Agenda, the Unsorted list, a Session's pick's entry form (#209)
/// or a capture screen, the same requests Android's widgets and tiles
/// send (`capture_requests`); and an Area, Topic or Note a place widget
/// opens (obf-1329), as the app's own links name it (ADR 0046):
/// `oldbrainfix://note/<id>`, `oldbrainfix://area/<id>` for an Area or
/// Topic. The app and the Widgets extension both compile this file.
enum WidgetLink: Equatable {
  case agenda
  case unsorted
  case pick(session: String, occurrence: String, note: String)
  case capture(String)
  /// `kind` is one of `placeKinds`.
  case place(kind: String, id: String)

  static let scheme = "oldbrainfix"

  /// The capture modes, as lib/src/capture_requests.dart names them.
  static let modes = ["voice", "text", "photo", "ask"]

  /// A Note's link, and an Area's or a Topic's, as AppLink in the core
  /// writes them.
  static let placeKinds = ["note", "area"]

  /// Every character but these is percent-encoded in a query value, so
  /// an id with `&`, `=` or `+` reads back as it was.
  private static let plain = CharacterSet(
    charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")

  var url: URL {
    var parts = URLComponents()
    parts.scheme = Self.scheme
    switch self {
    case .agenda:
      parts.host = "agenda"
    case .unsorted:
      parts.host = "unsorted"
    case .pick(let session, let occurrence, let note):
      parts.host = "pick"
      parts.percentEncodedQueryItems = [
        ("session", session), ("occurrence", occurrence), ("note", note),
      ].map {
        URLQueryItem(
          name: $0.0, value: $0.1.addingPercentEncoding(withAllowedCharacters: Self.plain))
      }
    case .capture(let mode):
      parts.host = "capture"
      parts.path = "/\(mode)"
    case .place(let kind, let id):
      parts.host = kind
      parts.percentEncodedPath =
        "/" + (id.addingPercentEncoding(withAllowedCharacters: Self.plain) ?? "")
    }
    return parts.url ?? URL(fileURLWithPath: "/")
  }

  /// The link `url` is; nil for any other URL, such as a file opened
  /// with the app, or one that does not read.
  init?(url: URL) {
    guard url.scheme?.lowercased() == Self.scheme,
      let parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
    else { return nil }
    switch parts.host {
    case "agenda":
      self = .agenda
    case "unsorted":
      self = .unsorted
    case "pick":
      let items = parts.queryItems ?? []
      let value = { (name: String) in items.first { $0.name == name }?.value ?? "" }
      let (session, occurrence, note) = (value("session"), value("occurrence"), value("note"))
      guard !session.isEmpty, !occurrence.isEmpty, !note.isEmpty else { return nil }
      self = .pick(session: session, occurrence: occurrence, note: note)
    case "capture":
      let mode = String(parts.path.drop { $0 == "/" })
      guard Self.modes.contains(mode) else { return nil }
      self = .capture(mode)
    case let kind? where Self.placeKinds.contains(kind):
      // One part after the host: an id's own `/` comes encoded.
      let encoded = String(parts.percentEncodedPath.dropFirst())
      guard parts.percentEncodedPath.hasPrefix("/"), !encoded.contains("/"),
        parts.percentEncodedQuery == nil,
        let id = encoded.removingPercentEncoding, !id.isEmpty
      else { return nil }
      self = .place(kind: kind, id: id)
    default:
      return nil
    }
  }
}
