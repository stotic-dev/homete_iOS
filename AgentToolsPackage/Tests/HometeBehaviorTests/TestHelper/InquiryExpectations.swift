//
//  InquiryExpectations.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport

/// 問い合わせの一覧を開き、最初の取得を終えるまで待ったドライバー
@MainActor
func settledInquiryDriver(_ scenario: Scenario) async throws -> BehaviorDriver {
    let driver = try await BehaviorDriver(scenario)
    await driver.introspector.settle()
    return driver
}

/// 問い合わせの行動テストで使う、期待する値
enum InquiryExpectations {

    static let create = ActionDescriptor(name: "create", summary: "作成ボタンを押す（問い合わせを作るシートを出す）")
    static let openInquiry = ActionDescriptor(
        name: "openInquiry",
        summary: "問い合わせを押す（id は inquiryList.inquiries のどれか）",
        arguments: ["id"]
    )
    static let refreshList = ActionDescriptor(name: "refresh", summary: "一覧を下へ引っ張って取り直す")
    static let retry = ActionDescriptor(name: "retry", summary: "「再読み込み」を押す")
    static let selectCategory = ActionDescriptor(
        name: "selectCategory",
        summary: "種類を選ぶ（category は bug・feature・usage・account・other）",
        arguments: ["category"]
    )
    static let inputCreationBody = ActionDescriptor(
        name: "inputBody",
        summary: "本文を書く（body は書いた後の本文全体）",
        arguments: ["body"]
    )
    static let submit = ActionDescriptor(name: "submit", summary: "送信ボタンを押す")
    static let close = ActionDescriptor(name: "close", summary: "閉じるボタンを押す（入力していれば破棄の確認を出す）")
    static let discard = ActionDescriptor(name: "discard", summary: "破棄の確認で「破棄する」を押す")
    static let cancelDiscard = ActionDescriptor(name: "cancelDiscard", summary: "破棄の確認を閉じる")
    static let closeAlert = ActionDescriptor(name: "closeAlert", summary: "送れなかったときのアラートで「OK」を押す")
    static let inputMessage = ActionDescriptor(
        name: "inputBody",
        summary: "入力欄に本文を書く（body は書いた後の本文全体）",
        arguments: ["body"]
    )
    static let loadOlder = ActionDescriptor(name: "loadOlder", summary: "「さらに読み込む」を押す")
    static let refreshDetail = ActionDescriptor(name: "refresh", summary: "下へ引っ張って取り直す")
    static let back = ActionDescriptor(name: "back", summary: "戻るボタンを押す")

    static let listActions = [create, openInquiry, refreshList]
    static let emptyCreationActions = [selectCategory, inputCreationBody, close]

    static let bugReport = InquiryListSnapshot.Item(
        id: "bug-report",
        category: "bug",
        status: "open",
        hasUnreadReply: true
    )
    static let usage = InquiryListSnapshot.Item(id: "usage", category: "usage", status: "open")

    /// 最初に取得した一覧（不具合の報告は運営の返信が未読）
    static let loadedList = InquiryListSnapshot(inquiries: [bugReport, usage], unreadCount: 1)
    /// 不具合の報告を開いて既読にした後の一覧
    static let readList = InquiryListSnapshot(
        inquiries: [.init(id: "bug-report", category: "bug", status: "open"), usage]
    )

    static func message(_ id: String, _ sender: String, _ body: String) -> InquiryDetailSnapshot.Message {
        .init(id: id, sender: sender, body: body)
    }

    /// 不具合の報告の、最新のページ（2件）
    static let bugLatestMessages = [
        message("bug-3", "user", "iPhone 16、iOS 27です"),
        message("bug-4", "admin", "次のアップデートで直します"),
    ]

    static func listScreen(
        _ list: InquiryListSnapshot = loadedList,
        actions: [ActionDescriptor] = listActions
    ) -> AppSnapshot {
        AppSnapshot(currentScreen: .inquiryList, availableActions: actions, inquiryList: list)
    }

    static func creationScreen(
        _ creation: InquiryCreationSnapshot,
        actions: [ActionDescriptor],
        list: InquiryListSnapshot = loadedList
    ) -> AppSnapshot {
        var list = list
        list.isPresentedCreation = true
        return AppSnapshot(
            currentScreen: .inquiryCreation,
            availableActions: actions,
            inquiryList: list,
            inquiryCreation: creation
        )
    }

    static func detailScreen(
        _ detail: InquiryDetailSnapshot,
        actions: [ActionDescriptor],
        list: InquiryListSnapshot = readList
    ) -> AppSnapshot {
        AppSnapshot(currentScreen: .inquiryDetail, availableActions: actions, inquiryList: list, inquiryDetail: detail)
    }

}
