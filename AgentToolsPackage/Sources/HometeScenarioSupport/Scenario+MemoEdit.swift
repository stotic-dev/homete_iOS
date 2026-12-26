//
//  Scenario+MemoEdit.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

public extension Scenario {

    static let memoNew = Scenario(
        name: "memo-new",
        summary: "メモの編集シート。メモが無い家事に新しく書く（無料プラン）",
        root: .memoEdit(memo: nil, isPremium: false)
    )

    static let memoEdit = Scenario(
        name: "memo-edit",
        summary: "メモの編集シート。書いてあるメモ（テキストと、チェック済みの牛乳・未チェックの卵）を直す（無料プラン）",
        root: .memoEdit(memo: shoppingMemo, isPremium: false)
    )

    static let memoNewPremium = Scenario(
        name: "memo-new-premium",
        summary: "memo-newと同じ。プレミアムプランを購読中",
        root: .memoEdit(memo: nil, isPremium: true)
    )

}

private extension Scenario {

    static let shoppingMemo = HouseworkMemo(
        text: "駅前のスーパーで",
        checklist: [
            .init(id: "milk", title: "牛乳", isChecked: true),
            .init(id: "egg", title: "卵", isChecked: false),
        ]
    )

}
