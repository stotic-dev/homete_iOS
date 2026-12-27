//
//  HouseworkRequestBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 家事詳細から家事をお願いする・取り下げる（ADR-0087）
@MainActor
struct HouseworkRequestBehaviorTests {

    @Test("未完了の家事の詳細で「お願いする…」を押すと、2人暮らしなのでパートナーを選んだ状態でシートを出す")
    func openRequest() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetail)

        // Act

        try driver.perform("request")

        // Assert

        let laundry = laundry()
        let expected = AppSnapshot(
            currentScreen: .houseworkRequest,
            availableActions: requestSheetActions,
            houseworkDetailHost: .init(housework: laundry),
            houseworkDetail: .init(
                housework: laundry,
                image: freePlanImage,
                primaryAction: "complete",
                menuActions: ["request", "postpone", "remove"]
            ),
            houseworkRequest: .init(
                houseworkIds: ["laundry"],
                selectableMemberIds: ["partner"],
                selectedMemberId: "partner",
                isReassigning: false,
                canRequest: true
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("お願いすると、シートが閉じて、パートナーにお願いした家事として詳細に出し、取り下げられるようになる")
    func request() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetail)
        try driver.perform("request")

        // Act

        try await driver.performAndSettle("request")

        // Assert

        let laundry = laundry(requesteeId: "partner", requesterId: "own")
        let expected = AppSnapshot(
            currentScreen: .houseworkDetail,
            availableActions: requestedDetailActions,
            houseworkDetailHost: .init(housework: laundry),
            houseworkDetail: .init(
                housework: laundry,
                image: freePlanImage,
                primaryAction: "complete",
                // 2人暮らしで、パートナーのほかにお願いし直せる人がいない
                menuActions: ["withdrawRequest", "postpone", "remove"]
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("お願いを取り下げると、お願いしていない家事として詳細に出し、またお願いできるようになる")
    func withdrawRequest() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetail)
        try driver.perform("request")
        try await driver.performAndSettle("request")

        // Act

        try await driver.performAndSettle("withdrawRequest")

        // Assert

        let laundry = laundry()
        let expected = AppSnapshot(
            currentScreen: .houseworkDetail,
            availableActions: incompleteDetailActions,
            houseworkDetailHost: .init(housework: laundry),
            houseworkDetail: .init(
                housework: laundry,
                image: freePlanImage,
                primaryAction: "complete",
                menuActions: ["request", "postpone", "remove"]
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("閉じるボタンを押すと、お願いせずにシートを閉じる")
    func close() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetail)
        try driver.perform("request")

        // Act

        try await driver.performAndSettle("close")

        // Assert

        let laundry = laundry()
        let expected = AppSnapshot(
            currentScreen: .houseworkDetail,
            availableActions: incompleteDetailActions,
            houseworkDetailHost: .init(housework: laundry),
            houseworkDetail: .init(
                housework: laundry,
                image: freePlanImage,
                primaryAction: "complete",
                menuActions: ["request", "postpone", "remove"]
            )
        )
        #expect(driver.snapshot == expected)
    }

    // MARK: - Helper

    /// 無料プランの、未完了で画像が無い家事の画像の欄
    private let freePlanImage = HouseworkDetailImageSnapshot(addState: "premiumRequired")

    /// お願いする人を選ぶシートで実行できる操作（お願いする人を選んでいる）
    private let requestSheetActions = [
        ActionDescriptor(
            name: "selectMember",
            summary: "お願いする人を選ぶ（userIdはselectableMemberIdsのどれか）",
            arguments: ["userId"]
        ),
        ActionDescriptor(name: "request", summary: "お願いするボタンを押す"),
        ActionDescriptor(name: "close", summary: "閉じるボタンを押す"),
        ActionDescriptor(name: "dismiss", summary: "シートを下へスワイプして閉じる"),
    ]

    /// detailの、お願いしていない洗濯の詳細で実行できる操作
    private let incompleteDetailActions = [
        ActionDescriptor(name: "complete", summary: "「完了にする」を押す（完了にするシートを出す）"),
        ActionDescriptor(name: "request", summary: "「お願いする…」を押す（お願いする人を選ぶシートを出す）"),
    ] + Self.commonDetailActions

    /// detailの、パートナーにお願いした洗濯の詳細で実行できる操作
    private let requestedDetailActions = [
        ActionDescriptor(name: "complete", summary: "「完了にする」を押す（完了にするシートを出す）"),
        ActionDescriptor(name: "withdrawRequest", summary: "「お願いを取り下げる」を押す"),
    ] + Self.commonDetailActions

    private static let commonDetailActions = [
        ActionDescriptor(name: "postpone", summary: "「別の日にまわす…」を押す（まわす日を選ぶカレンダーを出す）"),
        ActionDescriptor(name: "remove", summary: "「やらない」を押す"),
        ActionDescriptor(name: "editMemo", summary: "メモの「編集」を押す（メモの編集シートを出す）"),
        ActionDescriptor(name: "toggleMemoItem", summary: "メモのチェックリストの項目のチェックを切り替える", arguments: ["id"]),
        ActionDescriptor(name: "showPremium", summary: "画像の欄の追加ボタンを押す（ペイウォールを出す）"),
        ActionDescriptor(name: "back", summary: "戻るボタンを押す（家事詳細を閉じる）"),
    ]

    /// detailの洗濯
    private func laundry(requesteeId: String? = nil, requesterId: String? = nil) -> HouseworkDetailItemSnapshot {
        .init(
            id: "laundry",
            title: "洗濯",
            point: 10,
            state: "incomplete",
            memo: .init(
                text: "",
                checklist: [
                    .init(id: "detergent", title: "洗剤", isChecked: true),
                    .init(id: "softener", title: "柔軟剤", isChecked: false),
                ]
            ),
            requesteeId: requesteeId,
            requesterId: requesterId
        )
    }

}
