import AppIntents
import SwiftUI
import WidgetKit

// iOS 18 controls: buttons she can put in Control Center and on the Lock Screen (in place of
// the flashlight and camera). Each opens the app at a rashaqa:// action through
// OpenRashaqaLinkIntent (Shared/RashaqaIntents.swift), which hands the link to OpenURLIntent.

@available(iOS 18.0, *)
struct RashaqaOpenControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.rashaqa.app.control.open") {
            ControlWidgetButton(action: OpenRashaqaLinkIntent(action: WLink.today)) {
                Label("رشاقة", systemImage: "figure.strengthtraining.functional")
            }
        }
        .displayName("رشاقة")
        .description("يفتح التطبيق على صفحة اليوم.")
    }
}

@available(iOS 18.0, *)
struct RashaqaWaterControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.rashaqa.app.control.water") {
            ControlWidgetButton(action: OpenRashaqaLinkIntent(action: WLink.water)) {
                Label("تسجيل ماء", systemImage: "drop.fill")
            }
        }
        .displayName("تسجيل ماء")
        .description("يفتح رشاقة ويضيف كوب ماء (250 مل).")
    }
}

@available(iOS 18.0, *)
struct RashaqaBarcodeControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.rashaqa.app.control.barcode") {
            ControlWidgetButton(action: OpenRashaqaLinkIntent(action: WLink.barcode)) {
                Label("مسح باركود", systemImage: "barcode.viewfinder")
            }
        }
        .displayName("مسح باركود")
        .description("يفتح ماسح الباركود لإضافة منتج.")
    }
}

@available(iOS 18.0, *)
struct RashaqaWalkControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.rashaqa.app.control.walk") {
            ControlWidgetButton(action: OpenRashaqaLinkIntent(action: WLink.walk)) {
                Label("بدء مشية", systemImage: "figure.walk")
            }
        }
        .displayName("بدء مشية")
        .description("يفتح رشاقة على صفحة المشي.")
    }
}
