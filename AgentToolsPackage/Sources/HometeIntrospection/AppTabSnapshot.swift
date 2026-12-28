//
//  AppTabSnapshot.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// ログイン後のタブの画面（doc/adr/0086）
///
/// タブは重ねる画面ではないので`screenStack`の層にしない。選んでいるタブの画面が、`screenStack`の一番下（`root`）になる
public struct AppTabSnapshot: Codable, Equatable, Sendable {

    /// 選んでいるタブ（`dashboard`・`homework`）
    public var selectedTab: String

    public init(selectedTab: String) {
        self.selectedTab = selectedTab
    }

    @MainActor
    init(_ tab: AppTabViewModel) {
        self.init(selectedTab: tab.state.selectedTab.snapshotName)
    }

}

extension TabType {

    /// CLIの`selectTab`の引数・`AppTabSnapshot`に出す名前
    var snapshotName: String {
        switch self {
        case .dashboard: "dashboard"
        case .homework: "homework"
        }
    }

}
