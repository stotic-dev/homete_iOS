//
//  CohabitantRegistrationExpectations.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport

/// P2Pで登録する画面の、操作と画面の期待値
enum CohabitantRegistrationExpectations {

    static let open = ActionDescriptor(name: "openRegistration", summary: "「近くの相手と登録」を押す（P2Pで登録する画面を出す）")
    static let startRegistration = ActionDescriptor(
        name: "startRegistration",
        summary: "「登録を開始する」を押し、確認で「OK」を押す"
    )
    static let cancelStartRegistration = ActionDescriptor(
        name: "cancelStartRegistration",
        summary: "「登録を開始する」を押し、確認で「キャンセル」を押す"
    )
    static let invite = ActionDescriptor(name: "invite", summary: "「リンクで招待」を押す（招待を発行して共有シートを出す）")
    static let tick = ActionDescriptor(
        name: "tick",
        summary: "1秒進める（画面のTimerが役割の通知を送り直す。相手の端末も送り直す）"
    )
    static let close = ActionDescriptor(name: "close", summary: "閉じるボタンを押す（終了するかを確かめる）")
    static let closeAlert = ActionDescriptor(name: "closeAlert", summary: "登録のアラートの「OK」を押す")
    static let finish = ActionDescriptor(name: "finish", summary: "登録完了の画面のボタンを押す（画面を閉じる）")
    static let confirmClose = ActionDescriptor(name: "confirmClose", summary: "終了の確認で「終了する」を押す")
    static let continueRegistration = ActionDescriptor(
        name: "continueRegistration",
        summary: "終了の確認を閉じて登録を続ける"
    )
    static let finishShare = ActionDescriptor(
        name: "finishShare",
        summary: "共有シートを閉じる（completed: 共有まで完了したなら`true`、キャンセルなら`false`）",
        arguments: ["completed"]
    )

    /// はなこさんの端末のピアIDの表示名。自分（たいち）より後に並ぶので、自分がリーダーになる
    static let hanako = "はなこ_partner"
    /// あいこさんの端末のピアIDの表示名。自分より前に並ぶので、相手がリーダーになる
    static let aiko = "あいこ_partner"

    /// 相手が見つかってつながり、「登録を開始する」を押せる画面
    static func found(_ partner: String) -> AppSnapshot {
        AppSnapshot(
            currentScreen: .cohabitantRegistration,
            availableActions: [startRegistration, cancelStartRegistration, tick, close],
            cohabitantRegistrationHost: .init(),
            cohabitantRegistration: .init(connectedPeers: [partner])
        )
    }

    /// 互いに登録を開始し、登録処理に入った画面
    static func processing(_ partner: String, role: String) -> AppSnapshot {
        AppSnapshot(
            currentScreen: .cohabitantRegistration,
            availableActions: [tick, close],
            cohabitantRegistrationHost: .init(partnerPhase: "processing"),
            cohabitantRegistration: .init(phase: "processing", role: role, connectedPeers: [partner])
        )
    }

    /// 登録を終えた画面。自分のアカウントにグループのIDが入っている
    static func completed(_ partner: String) -> AppSnapshot {
        AppSnapshot(
            currentScreen: .cohabitantRegistration,
            availableActions: [finish],
            cohabitantRegistrationHost: .init(cohabitantId: "p2p-cohabitant", partnerPhase: "completed"),
            cohabitantRegistration: .init(phase: "completed", connectedPeers: [partner])
        )
    }

    /// 登録の画面を閉じた後の、開く元の画面
    static func host(cohabitantId: String? = nil, partnerPhase: String = "scanning") -> AppSnapshot {
        AppSnapshot(
            currentScreen: .cohabitantRegistrationHost,
            availableActions: [open],
            cohabitantRegistrationHost: .init(cohabitantId: cohabitantId, partnerPhase: partnerPhase)
        )
    }

}

extension BehaviorDriver {

    /// iOSで画面を出したときにアカウントを確かめてセッションを張り、相手を探し始めるのと同じく、つながるまで待ってから始める
    static func settledRegistration(_ scenario: Scenario) async throws -> BehaviorDriver {
        let driver = try await BehaviorDriver(scenario)
        await driver.introspector.settle()
        return driver
    }

}
