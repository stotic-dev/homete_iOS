//
//  SettingNavigationExpectations.swift
//  AgentToolsPackage
//

import HometeIntrospection

/// 設定画面から開いた画面を重ねたときの、期待する値（doc/adr/0086）
enum SettingNavigationExpectations {

    /// pushした画面の戻るボタン
    static let back = ActionDescriptor(name: "back", summary: "戻るボタンを押す（pushした画面を閉じる）")
    /// スワイプで閉じられるシート
    static let swipeToDismiss = ActionDescriptor(name: "dismiss", summary: "シートを下へスワイプして閉じる")

    /// `expected`に、設定画面の上に`layers`を重ねた並びを添える
    static func layered(
        _ expected: AppSnapshot,
        _ layers: (ScreenName, ScreenLayer.Presentation)...
    ) -> AppSnapshot {
        var expected = expected
        expected.screenStack = [ScreenLayer(screen: .setting, presentation: .root)]
            + layers.map { ScreenLayer(screen: $0.0, presentation: $0.1) }
        return expected
    }

}
