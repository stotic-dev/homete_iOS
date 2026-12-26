//
//  RegisteredContentRoute.swift
//  homete
//
//  Created by 佐藤汰一 on 2026/05/18.
//

import HometeAppCore
import SwiftUI

/// ダッシュボードからpushで開く画面。CLI・行動テストと同じ値を使うため、`HometeAppCore`に置いている（doc/adr/0086）
typealias RegisteredContentRoute = DashboardRoute

extension EnvironmentValues {

    @Entry var registeredContentNavigationPath = ScreenNavigationPath<RegisteredContentRoute>()

}
