//
//  SettingNotificationPermissionGuideScreen.swift
//  homete
//

import HometeAppCore
import HometeDomainUI
import SettingFeatureUI
import SwiftUI

/// 通知が許可されていないときの通知設定画面。許可の判断は`SettingNotificationViewModel`が受け持つ
struct SettingNotificationPermissionGuideScreen: View {

    let viewModel: SettingNotificationViewModel

    var body: some View {
        SettingNotificationPermissionGuideView {
            viewModel.send(.skipTapped)
        } onTapEnableNotification: {
            viewModel.send(.enableNotificationTapped)
        }
        .trackScreenView(.settingNotificationPermission)
    }

}
