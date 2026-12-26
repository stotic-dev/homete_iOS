//
//  Scenario+HouseworkDetail.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

public extension Scenario {

    static let houseworkDetail = Scenario(
        name: "detail",
        summary: "家事詳細。今日の未完了の洗濯（メモ: 洗剤はチェック済み・柔軟剤は未チェック）を開く",
        root: .houseworkDetail(houseworkId: "laundry", isPremium: false),
        items: houseworkDetailItems
    )

    static let houseworkDetailCompleted = Scenario(
        name: "detail-completed",
        summary: "家事詳細。パートナーが今日完了にした料理を開く",
        root: .houseworkDetail(houseworkId: "cooking", isPremium: false),
        items: houseworkDetailItems
    )

    static let houseworkDetailPostponeSameTitle = Scenario(
        name: "detail-postpone-same-title",
        summary: "detailと同じ。明日にも洗濯があり、明日へまわすと確認のアラートを出す",
        root: .houseworkDetail(houseworkId: "laundry", isPremium: false),
        items: { today in
            houseworkDetailItems(today: today) + [
                houseworkDetailItem(
                    id: "laundry-tomorrow",
                    title: "洗濯",
                    point: 10,
                    day: Scenario.calendar.date(byAdding: .day, value: 1, to: today) ?? today
                ),
            ]
        }
    )

    static let houseworkDetailImages = Scenario(
        name: "detail-images",
        summary: "家事詳細。プレミアムプランで、自分と同居人が画像を1枚ずつ添えた今日の未完了の洗濯を開く",
        root: .houseworkDetail(houseworkId: "laundry", isPremium: true),
        items: houseworkDetailImageItems
    )

}

extension Scenario {

    @MainActor
    func makeHouseworkDetailRoot(
        houseworkId: String,
        isPremium: Bool,
        _ dependencies: ScenarioRootDependencies
    ) -> AgentSession.Root {
        let houseworkListStore = dependencies.houseworkListStore
        let calendar = dependencies.calendar
        let tasks = dependencies.tasks
        let host = FixtureHouseworkDetailHost(
            houseworkId: houseworkId,
            context: .init(
                account: ownAccount,
                members: Self.members,
                isPremium: isPremium,
                templateContext: .init(metadata: nil, houseworkTemplate: [])
            ),
            houseworkListStore: houseworkListStore,
            now: Self.now,
            calendar: calendar,
            tasks: tasks
        )
        host.openDetail()
        return .houseworkDetail(host)
    }

}

extension Scenario {

    /// detail-imagesの家事。自分と同居人が画像を1枚ずつ添えた、今日の未完了の洗濯
    static func houseworkDetailImageItems(today: Date) -> [HouseworkItem] {
        [
            houseworkDetailItem(
                id: "laundry",
                title: "洗濯",
                point: 10,
                day: today,
                images: [
                    .make(id: "own-image", houseworkId: "laundry", cohabitantId: cohabitantId, uploaderId: "own"),
                    .make(
                        id: "partner-image",
                        houseworkId: "laundry",
                        cohabitantId: cohabitantId,
                        uploaderId: "partner"
                    ),
                ]
            ),
        ]
    }

    static func houseworkDetailItems(today: Date) -> [HouseworkItem] {
        [
            houseworkDetailItem(
                id: "laundry",
                title: "洗濯",
                point: 10,
                day: today,
                memo: .init(
                    text: "",
                    checklist: [
                        .init(id: "detergent", title: "洗剤", isChecked: true),
                        .init(id: "softener", title: "柔軟剤", isChecked: false),
                    ]
                )
            ),
            houseworkDetailItem(
                id: "cooking",
                title: "料理",
                point: 30,
                day: today,
                state: .completed,
                executors: [.init(userId: "partner", percentage: 100, point: 30)]
            ),
        ]
    }

    static func houseworkDetailItem(
        id: String,
        title: String,
        point: Int,
        day: Date,
        state: HouseworkState = .incomplete,
        executors: [HouseworkExecutor] = [],
        memo: HouseworkMemo? = nil,
        images: [HouseworkImage]? = nil // swiftlint:disable:this discouraged_optional_collection
    ) -> HouseworkItem {
        HouseworkItem(
            id: id,
            indexedDate: .init(value: day),
            title: title,
            point: point,
            state: state,
            executors: executors,
            effort: .normal,
            executedAt: state == .completed ? day : nil,
            templateHouseworkItemId: nil,
            createdAt: day,
            memo: memo,
            images: images
        )
    }

}
