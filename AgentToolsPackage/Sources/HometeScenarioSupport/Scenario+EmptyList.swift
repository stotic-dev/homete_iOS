//
//  Scenario+EmptyList.swift
//  AgentToolsPackage
//

/// 並べる家事が無いときの分岐を確かめるシナリオ
///
/// 家事を1件も保存していない。並べるものが無いときに出さない操作（完了にする・ありがとうを伝える・メニューなど）を確かめる
public extension Scenario {

    static let houseworkBoardEmpty = Scenario(
        name: "board-empty",
        summary: "家事ボード。家事が1件も無い（無料プラン）",
        root: .houseworkBoard(.init())
    )

    static let incompleteHouseworkListEmpty = Scenario(
        name: "incomplete-list-empty",
        summary: "今日の未完了の家事の一覧。家事が1件も無い",
        root: .incompleteHouseworkList
    )

    static let thanksTodayEmpty = Scenario(
        name: "thanks-today-empty",
        summary: "ありがとうを伝えられる今日の家事の一覧。パートナーが終えた家事が無い",
        root: .thanksTargetList(isPast: false)
    )

    static let thanksPastEmpty = Scenario(
        name: "thanks-past-empty",
        summary: "過去のありがとう漏れの一覧。ありがとう漏れが無い",
        root: .thanksTargetList(isPast: true)
    )

}
