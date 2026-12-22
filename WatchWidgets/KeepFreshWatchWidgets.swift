import DesignSystem
import SwiftUI
import WidgetKit

@main
struct KeepFreshWatchWidgets: WidgetBundle {
    init() {
        FontRegistration.registerFonts()
    }

    var body: some Widget {
        UseSoonWidget()
        ShoppingWidget()
        ShoppingNowWidget()
        NextThreeWidget()
        LauncherWidget()
    }
}
