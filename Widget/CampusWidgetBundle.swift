import SwiftUI
import WidgetKit

@main
struct CampusWidgetBundle: WidgetBundle {
    var body: some Widget {
        CampusWidgetPlaceholder()
        if #available(iOS 16.1, *) {
            WashingMachineLiveActivity()
            WiFiStatusLiveActivity()
        }
    }
}
