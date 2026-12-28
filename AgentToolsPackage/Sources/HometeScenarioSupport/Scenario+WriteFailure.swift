//
//  Scenario+WriteFailure.swift
//  AgentToolsPackage
//

import Foundation

/// 家事の書き込みに失敗したときの分岐を確かめるシナリオ
///
/// 開いた状態は同じ名前のシナリオ（`-fails-once`を除いたもの）と同じで、最初の家事の書き込みだけ失敗する
public extension Scenario {

    static let houseworkDetailFailsOnce = Scenario(
        name: "detail-fails-once",
        summary: "detailと同じ。最初の書き込みだけ失敗する",
        root: .houseworkDetail(houseworkId: "laundry", isPremium: false),
        writeFailures: 1,
        items: houseworkDetailItems
    )

    static let houseworkDetailCompletedFailsOnce = Scenario(
        name: "detail-completed-fails-once",
        summary: "detail-completedと同じ。最初の書き込みだけ失敗する",
        root: .houseworkDetail(houseworkId: "cooking", isPremium: false),
        writeFailures: 1,
        items: houseworkDetailItems
    )

    static let houseworkDetailImagesFailsOnce = Scenario(
        name: "detail-images-fails-once",
        summary: "detail-imagesと同じ。最初の書き込みだけ失敗する",
        root: .houseworkDetail(houseworkId: "laundry", isPremium: true),
        writeFailures: 1,
        items: houseworkDetailImageItems
    )

    static let incompleteHouseworkListFailsOnce = Scenario(
        name: "incomplete-list-fails-once",
        summary: "incomplete-listと同じ。最初の書き込みだけ失敗する",
        root: .incompleteHouseworkList,
        writeFailures: 1,
        items: todayItems
    )

}
