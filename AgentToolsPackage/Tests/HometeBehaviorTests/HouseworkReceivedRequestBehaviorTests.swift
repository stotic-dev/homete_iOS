//
//  HouseworkReceivedRequestBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 同居人からお願いされた家事の詳細で、お願いし直す・完了にする（ADR-0087）
@MainActor
struct HouseworkReceivedRequestBehaviorTests {

    @Test("お願いされた家事をパートナーにお願いし直すと、自分がお願いした家事として詳細に出す")
    func reassignRequest() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailRequested)
        try driver.perform("reassignRequest")

        // Act

        try await driver.performAndSettle("request")

        // Assert

        let laundry = laundry(requesteeId: "partner", requesterId: "own")
        let expected = AppSnapshot(
            currentScreen: .houseworkDetail,
            availableActions: [
                ActionDescriptor(name: "complete", summary: "「完了にする」を押す（完了にするシートを出す）"),
                ActionDescriptor(name: "withdrawRequest", summary: "「お願いを取り下げる」を押す"),
            ] + commonDetailActions,
            houseworkDetailHost: .init(housework: laundry),
            houseworkDetail: .init(
                housework: laundry,
                image: .init(addState: "premiumRequired"),
                primaryAction: "complete",
                // 2人暮らしで、パートナーのほかにお願いし直せる人がいない
                menuActions: ["withdrawRequest", "postpone", "remove"]
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("お願いされた家事を完了にするシートでは、お願いされた自分を担当者にしておく")
    func openCompletion() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailRequested)

        // Act

        try driver.perform("complete")

        // Assert

        let expected = HouseworkCompleteSnapshot(
            houseworkId: "laundry",
            title: "洗濯",
            effort: "normal",
            selectableMemberIds: ["own", "partner"],
            executors: [.init(userId: "own", percentage: 100)],
            totalPoint: 10
        )
        #expect(driver.snapshot.houseworkComplete == expected)
    }

    @Test("お願いされた家事を完了にしても、お願いは残る")
    func complete() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailRequested)
        try driver.perform("complete")

        // Act

        try await driver.performAndSettle("save")

        // Assert

        let expected = HouseworkDetailItemSnapshot(
            id: "laundry",
            title: "洗濯",
            point: 10,
            state: "completed",
            executorIds: ["own"],
            requesteeId: "own",
            requesterId: "partner"
        )
        #expect(driver.snapshot.houseworkDetail?.housework == expected)
    }

    // MARK: - Helper

    /// detail-requestedの洗濯（メモが無い）の詳細で、家事の状態によらず実行できる操作
    private let commonDetailActions = [
        ActionDescriptor(name: "postpone", summary: "「別の日にまわす…」を押す（まわす日を選ぶカレンダーを出す）"),
        ActionDescriptor(name: "remove", summary: "「やらない」を押す"),
        ActionDescriptor(name: "editMemo", summary: "メモの「編集」を押す（メモの編集シートを出す）"),
        ActionDescriptor(name: "showPremium", summary: "画像の欄の追加ボタンを押す（ペイウォールを出す）"),
        ActionDescriptor(name: "back", summary: "戻るボタンを押す（家事詳細を閉じる）"),
    ]

    /// detail-requestedの洗濯
    private func laundry(requesteeId: String, requesterId: String) -> HouseworkDetailItemSnapshot {
        .init(
            id: "laundry",
            title: "洗濯",
            point: 10,
            state: "incomplete",
            requesteeId: requesteeId,
            requesterId: requesterId
        )
    }

}
