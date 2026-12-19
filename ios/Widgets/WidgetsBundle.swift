import SwiftUI
import WidgetKit

/// The Widgets extension (#242): the Agenda widget, the Capture widget
/// for the home and lock screen, the three Capture controls, and the
/// place widget (obf-1329).
@main
struct OldBrainFixWidgets: WidgetBundle {
  var body: some Widget {
    AgendaWidget()
    CaptureWidget()
    VoiceCaptureControl()
    TextCaptureControl()
    PhotoCaptureControl()
    AskCaptureControl()
    PlaceWidget()
  }
}
