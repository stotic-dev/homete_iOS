//
//  AppIntrospector+Encouragement.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

// MARK: - ダッシュボードの励ましのカード

extension AppIntrospector {

    static let encouragementActionNames: Set<String> = ["dismissReceivedThanks"]

    /// 励ましのカードの操作
    ///
    /// ありがとうの促しのボタン（ありがとうの一覧をpushする）は、pushする画面の並びを持つダッシュボードの操作に置く（`thanksPromptActions`）。
    /// AIのコメントの評価は、Viewが持つポップアップの中にあり、評価したかもViewが覚えているので並べない
    func encouragementActions(_ encouragement: EncouragementCommentViewModel) -> [AvailableAction] {
        guard encouragement.shownReceivedThanks != nil else { return [] }
        return [
            AvailableAction("dismissReceivedThanks", summary: "届いたありがとうの×を押す（その日は出さない）") { _ in
                encouragement.send(.receivedThanksDismissed)
            },
        ]
    }

}
