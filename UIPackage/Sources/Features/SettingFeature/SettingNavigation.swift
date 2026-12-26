//
//  SettingNavigation.swift
//  homete
//

import HometeAppCore
import SwiftUI

extension EnvironmentValues {

    /// 設定画面のNavigationStackに画面を積む。設定画面からpushした画面（問い合わせの一覧など）から使う
    @Entry var pushSettingDestination: @MainActor (SettingDestination) -> Void = { _ in }

}
