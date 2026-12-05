//
//  HometeWidgetBundle.swift
//  hometeWidgetExtension
//

import SwiftUI
import WidgetKit

/// Widget Extensionの入口
/// - Note: 今はLive Activityだけを持つ。ホーム画面のウィジェットを足すときもここに並べる
@main
struct HometeWidgetBundle: WidgetBundle {

    var body: some Widget {
        ThanksReminderLiveActivity()
    }

}
