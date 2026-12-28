//
//  HouseworkDetailThanksBehaviorTests.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain
import HometeIntrospection
import HometeScenarioSupport
import Testing

/// 家事詳細から開く、ありがとうを伝えるシート
@MainActor
struct HouseworkDetailThanksBehaviorTests {

    /// 送った後の画面と、サーバーに記録した自分のありがとう
    struct SendResult: Equatable {

        let snapshot: AppSnapshot
        let ownThanks: HouseworkThanks?

    }

    @Test("同居人が完了にした家事の詳細で「ありがとうを伝える」を押すと、空の入力でシートを出す")
    func openThanks() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailCompleted)

        // Act

        try driver.perform("sendThanks")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkThanks,
            availableActions: emptyThanksActions,
            houseworkDetailHost: .init(housework: cooking),
            houseworkDetail: detail(primaryAction: "sendThanks"),
            houseworkThanks: .init(houseworkId: "cooking", title: "料理", message: "", mode: "send", canSubmit: false)
        )
        #expect(driver.snapshot == expected)
    }

    @Test("メッセージを添えて送ると、コメント付きで記録してシートを閉じ、閉じきった後に詳細へ演出を出す")
    func sendMessage() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailCompleted)
        try driver.perform("sendThanks")
        try driver.perform("inputMessage", ["message": "助かったよ"])

        // Act

        try await driver.performAndSettle("send")

        // Assert

        let ownThanks = try await driver.serverItems().first { $0.id == "cooking" }?.thanks["own"]
        let sentAt = driver.expectedServerTime(ownThanks?.sentAt, fixture: now)
        let actual = SendResult(snapshot: driver.snapshot, ownThanks: ownThanks)
        let expected = SendResult(
            snapshot: AppSnapshot(
                currentScreen: .houseworkDetail,
                availableActions: detailActions(primaryAction: "editThanksMessage"),
                houseworkDetailHost: .init(housework: cooking),
                houseworkDetail: detail(
                    primaryAction: "editThanksMessage",
                    thanksFeedbackCount: 1,
                    // 送った自分（プロフィール画像を登録していない）のありがとうとして、詳細に出す
                    thanksMessages: [.init(sender: .own, comment: "助かったよ")]
                )
            ),
            ownThanks: .init(comment: "助かったよ", sentAt: sentAt)
        )
        #expect(actual == expected)
    }

    @Test("シートを下へスワイプして閉じると、送らずに詳細へ戻る")
    func dismissThanks() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailCompleted)
        try driver.perform("sendThanks")

        // Act

        try driver.perform("dismiss")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkDetail,
            availableActions: detailActions(primaryAction: "sendThanks"),
            houseworkDetailHost: .init(housework: cooking),
            houseworkDetail: detail(primaryAction: "sendThanks")
        )
        #expect(driver.snapshot == expected)
    }

    // MARK: - Helper

    /// シナリオの現在日時（2026/1/1 12:00 JST）
    private let now = Date(timeIntervalSince1970: 1_767_236_400)

    /// detail-completedの、パートナーが完了にした料理
    private let cooking = HouseworkDetailItemSnapshot(
        id: "cooking",
        title: "料理",
        point: 30,
        state: "completed",
        executorIds: ["partner"]
    )

    private func detail(
        primaryAction: String,
        thanksFeedbackCount: Int = 0,
        thanksMessages: [HouseworkThanksMessageSnapshot] = []
    ) -> HouseworkDetailSnapshot {
        .init(
            housework: cooking,
            image: .init(addState: "hidden"),
            primaryAction: primaryAction,
            menuActions: ["addHelper", "redo", "returnToIncomplete", "remove"],
            thanksFeedbackCount: thanksFeedbackCount,
            thanksMessages: thanksMessages
        )
    }

    private func detailActions(primaryAction: String) -> [ActionDescriptor] {
        let primary = switch primaryAction {
        case "editThanksMessage":
            ActionDescriptor(name: primaryAction, summary: "「送ったメッセージを編集」を押す（ありがとうを伝えるシートを出す）")

        default:
            ActionDescriptor(name: primaryAction, summary: "「ありがとうを伝える」を押す（ありがとうを伝えるシートを出す）")
        }
        return [
            primary,
            ActionDescriptor(name: "addHelper", summary: "「手伝った人を追加」を押す（手伝った人を足すシートを出す）"),
            ActionDescriptor(name: "redo", summary: "「もう一度やった」を押す"),
            ActionDescriptor(name: "returnToIncomplete", summary: "「未完了に戻す」を押す"),
            ActionDescriptor(name: "remove", summary: "「やらない」を押す"),
            ActionDescriptor(name: "back", summary: "戻るボタンを押す（家事詳細を閉じる）"),
        ]
    }

    /// 入力が空のシートで実行できる操作（送るボタンは押せない）
    private let emptyThanksActions = [
        ActionDescriptor(name: "inputMessage", summary: "メッセージを入力する（入力欄を置き換える）", arguments: ["message"]),
        ActionDescriptor(name: "dismiss", summary: "シートを下へスワイプして閉じる"),
    ]

}
