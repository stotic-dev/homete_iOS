//
//  HouseworkDetailBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

@MainActor
struct HouseworkDetailBehaviorTests {

    @Test("メモのチェックを切り替えると、詳細と家事の一覧のメモに反映する")
    func toggleMemoItem() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetail)

        // Act

        try await driver.performAndSettle("toggleMemoItem", ["id": "softener"])

        // Assert

        let laundry = laundry(memo: laundryMemo(isSoftenerChecked: true))
        let expected = AppSnapshot(
            currentScreen: .houseworkDetail,
            availableActions: incompleteDetailActions,
            houseworkDetailHost: .init(housework: laundry),
            houseworkDetail: .init(
                housework: laundry,
                image: freePlanImage,
                primaryAction: "complete",
                menuActions: ["postpone", "remove"]
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("メモの編集シートで保存すると、シートが閉じて、保存したメモを詳細に出す")
    func saveMemo() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetail)
        try driver.perform("editMemo")
        try driver.perform("inputText", ["text": "ネットに入れる"])

        // Act

        try await driver.performAndSettle("save")

        // Assert

        let laundry = laundry(memo: laundryMemo(text: "ネットに入れる"))
        let expected = AppSnapshot(
            currentScreen: .houseworkDetail,
            availableActions: incompleteDetailActions,
            houseworkDetailHost: .init(housework: laundry),
            houseworkDetail: .init(
                housework: laundry,
                image: freePlanImage,
                primaryAction: "complete",
                menuActions: ["postpone", "remove"]
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("完了にして演出を見せ終えると、シートが閉じて、自分が完了にした家事として詳細に出す")
    func completeFromDetail() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetail)
        try driver.perform("complete")
        try await driver.performAndSettle("save")

        // Act

        try driver.perform("finishPraise")

        // Assert

        let laundry = laundry(state: "completed", executorIds: ["own"])
        let expected = AppSnapshot(
            currentScreen: .houseworkDetail,
            availableActions: completedDetailActions(thanksAction: nil),
            houseworkDetailHost: .init(housework: laundry),
            houseworkDetail: .init(
                housework: laundry,
                image: hiddenImage,
                primaryAction: nil,
                menuActions: ["addHelper", "redo", "returnToIncomplete", "remove"]
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("「やらない」にすると、詳細が閉じて元の画面に戻り、家事が「やらない」になる")
    func remove() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetail)

        // Act

        try await driver.performAndSettle("remove")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkDetailHost,
            availableActions: hostActions,
            houseworkDetailHost: .init(housework: laundry(state: "notTodo"), outcome: "removed")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("まわす先に同じ名前の家事がある日を選ぶと、カレンダーが閉じて確認のアラートを出す")
    func postponeNeedsConfirmation() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailPostponeSameTitle)
        try driver.perform("postpone")

        // Act

        try await driver.performAndSettle("selectPostponeDate", ["date": "2026-01-02"])

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkDetail,
            availableActions: [
                ActionDescriptor(name: "confirmPostpone", summary: "確認のアラートで「まわす」「まとめる」を押す"),
                ActionDescriptor(name: "cancelPostpone", summary: "確認のアラートで「キャンセル」を押す"),
            ],
            houseworkDetailHost: .init(housework: laundry()),
            houseworkDetail: .init(
                housework: laundry(),
                image: freePlanImage,
                primaryAction: "complete",
                menuActions: ["postpone", "remove"],
                postponeConfirmation: .init(destination: "2026-01-02", reason: "sameTitle")
            )
        )
        #expect(driver.snapshot == expected)
    }

    @Test("確認のアラートで了承すると、まわして詳細が閉じ、元の画面に戻る")
    func postponeConfirmed() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailPostponeSameTitle)
        try driver.perform("postpone")
        try await driver.performAndSettle("selectPostponeDate", ["date": "2026-01-02"])

        // Act

        try await driver.performAndSettle("confirmPostpone")

        // Assert

        let expected = AppSnapshot(
            currentScreen: .houseworkDetailHost,
            availableActions: hostActions,
            houseworkDetailHost: .init(housework: laundry(), outcome: "postponed")
        )
        #expect(driver.snapshot == expected)
    }

    @Test("今の日はカレンダーで選べないので、まわす日として受け付けない")
    func selectCurrentDayRejected() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetail)
        try driver.perform("postpone")

        // Act

        let error = #expect(throws: IntrospectionError.self) {
            try driver.perform("selectPostponeDate", ["date": "2026-01-01"])
        }

        // Assert

        let expected = IntrospectionError(
            code: .invalidArguments,
            message: "date 2026-01-01 はカレンダーで選べません（houseworkDetail.postponeDateRange の範囲で、今の日以外）"
        )
        #expect(error == expected)
    }

    @Test(
        "まわす日は、yyyy-MM-ddの形でない日・実在しない日を別の日に読み替えずに受け付けない",
        arguments: ["2025-13-02", "2026-01-garbage-02", "2026-02-30", "2026-1-02"]
    )
    func selectMalformedDateRejected(date: String) async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetail)
        try driver.perform("postpone")

        // Act

        let error = #expect(throws: IntrospectionError.self) {
            try driver.perform("selectPostponeDate", ["date": date])
        }

        // Assert

        let expected = IntrospectionError(
            code: .invalidArguments,
            message: "date \(date) は yyyy-MM-dd の形の、実在する日で指定してください"
        )
        #expect(error == expected)
    }

    @Test("ありがとうのシートは中身を動かせないので、下へスワイプして閉じることだけができる")
    func thanksSheetCanOnlyBeDismissed() async throws {
        // Arrange

        let driver = try await BehaviorDriver(.houseworkDetailCompleted)

        // Act

        try driver.perform("sendThanks")

        // Assert

        let cooking = HouseworkDetailItemSnapshot(
            id: "cooking",
            title: "料理",
            point: 30,
            state: "completed",
            executorIds: ["partner"]
        )
        let expected = AppSnapshot(
            currentScreen: .houseworkThanks,
            availableActions: [ActionDescriptor(name: "dismiss", summary: "シートを下へスワイプして閉じる")],
            houseworkDetailHost: .init(housework: cooking),
            houseworkDetail: .init(
                housework: cooking,
                image: hiddenImage,
                primaryAction: "sendThanks",
                menuActions: ["addHelper", "redo", "returnToIncomplete", "remove"]
            )
        )
        #expect(driver.snapshot == expected)
    }

    // MARK: - Helper

    /// 家事詳細を開く元の画面（代役）で実行できる操作
    private let hostActions = [ActionDescriptor(name: "openDetail", summary: "家事を押す（家事詳細を開く）")]

    /// detailの、未完了の洗濯の詳細で実行できる操作
    private let incompleteDetailActions = [
        ActionDescriptor(name: "complete", summary: "「完了にする」を押す（完了にするシートを出す）"),
        ActionDescriptor(name: "postpone", summary: "「別の日にまわす…」を押す（まわす日を選ぶカレンダーを出す）"),
        ActionDescriptor(name: "remove", summary: "「やらない」を押す"),
        ActionDescriptor(name: "editMemo", summary: "メモの「編集」を押す（メモの編集シートを出す）"),
        ActionDescriptor(name: "toggleMemoItem", summary: "メモのチェックリストの項目のチェックを切り替える", arguments: ["id"]),
        ActionDescriptor(name: "showPremium", summary: "画像の欄の追加ボタンを押す（ペイウォールを出す）"),
        ActionDescriptor(name: "back", summary: "戻るボタンを押す（家事詳細を閉じる）"),
    ]

    /// 無料プランの、未完了で画像が無い家事の画像の欄
    private let freePlanImage = HouseworkDetailImageSnapshot(addState: "premiumRequired")

    @Test("届いたありがとうを、送った人の名前とプロフィール画像を添えて出す")
    func thanksMessagesWithSender() async throws {
        // Act

        let driver = try await BehaviorDriver(.houseworkDetailThanksReceived)

        // Assert

        let laundry = HouseworkDetailItemSnapshot(
            id: "laundry",
            title: "洗濯",
            point: 10,
            state: "completed",
            executorIds: ["own"]
        )
        let expected = AppSnapshot(
            currentScreen: .houseworkDetail,
            availableActions: completedDetailActions(thanksAction: nil),
            houseworkDetailHost: .init(housework: laundry),
            houseworkDetail: .init(
                housework: laundry,
                image: hiddenImage,
                primaryAction: nil,
                menuActions: ["addHelper", "redo", "returnToIncomplete", "remove"],
                thanksMessages: [.init(sender: .partner)]
            )
        )
        #expect(driver.snapshot == expected)
    }

    /// 完了した家事の画像の欄（追加ボタンを出さない）
    private let hiddenImage = HouseworkDetailImageSnapshot(addState: "hidden")

    /// 完了した家事の詳細で実行できる操作
    private func completedDetailActions(thanksAction: ActionDescriptor?) -> [ActionDescriptor] {
        [thanksAction].compactMap(\.self) + [
            ActionDescriptor(name: "addHelper", summary: "「手伝った人を追加」を押す（手伝った人を足すシートを出す）"),
            ActionDescriptor(name: "redo", summary: "「もう一度やった」を押す"),
            ActionDescriptor(name: "returnToIncomplete", summary: "「未完了に戻す」を押す"),
            ActionDescriptor(name: "remove", summary: "「やらない」を押す"),
            ActionDescriptor(name: "back", summary: "戻るボタンを押す（家事詳細を閉じる）"),
        ]
    }

    /// detailの洗濯のメモ
    private func laundryMemo(text: String = "", isSoftenerChecked: Bool = false) -> HouseworkMemoSnapshot {
        .init(
            text: text,
            checklist: [
                .init(id: "detergent", title: "洗剤", isChecked: true),
                .init(id: "softener", title: "柔軟剤", isChecked: isSoftenerChecked),
            ]
        )
    }

    /// detailの洗濯
    private func laundry(
        state: String = "incomplete",
        executorIds: [String] = [],
        memo: HouseworkMemoSnapshot? = nil
    ) -> HouseworkDetailItemSnapshot {
        .init(
            id: "laundry",
            title: "洗濯",
            point: 10,
            state: state,
            executorIds: executorIds,
            memo: memo ?? laundryMemo()
        )
    }

}
