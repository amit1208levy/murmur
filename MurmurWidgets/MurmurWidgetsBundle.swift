import SwiftUI
import WidgetKit

@main
struct MurmurWidgetsBundle: WidgetBundle {
    var body: some Widget {
        MurmurLiveActivity()
        MurmurControl()
    }
}
