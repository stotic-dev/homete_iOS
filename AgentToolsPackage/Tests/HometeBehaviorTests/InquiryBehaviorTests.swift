//
//  InquiryBehaviorTests.swift
//  AgentToolsPackage
//

import HometeIntrospection
import HometeScenarioSupport
import Testing

private typealias Expected = InquiryExpectations

/// 問い合わせの一覧・作成・詳細。問い合わせのFunctionsはfixtureで、作った問い合わせ・送ったメッセージを覚える
@MainActor
@Suite(.supported(by: .inquiries))
struct InquiryBehaviorTests {

    // MARK: - 一覧

    @Test("開くと、問い合わせの一覧と、運営の返信が未読の数を出す")
    func open() async throws {
        // Act

        let driver = try await settledInquiryDriver(.inquiries)

        // Assert

        #expect(driver.snapshot == Expected.listScreen())
    }

    @Test("問い合わせが無ければ、作成ボタンと取り直しだけを出す")
    func openEmpty() async throws {
        // Act

        let driver = try await settledInquiryDriver(.inquiriesEmpty)

        // Assert

        #expect(driver.snapshot == Expected.listScreen(
            .init(inquiries: []),
            actions: [Expected.create, Expected.refreshList]
        ))
    }

    @Test("一覧の取得に失敗したら、作成ボタンと再読み込みを出し、再読み込みを押すと取り直す")
    func retryList() async throws {
        // Arrange

        let driver = try await settledInquiryDriver(.inquiriesLoadFailsOnce)
        let failed = driver.snapshot

        // Act

        try await driver.performAndSettle("retry")

        // Assert

        #expect(failed == Expected.listScreen(
            .init(inquiries: [], hasLoaded: false, loadFailure: "noNetwork"),
            actions: [Expected.create, Expected.retry]
        ))
        #expect(driver.snapshot == Expected.listScreen())
    }

    @Test("一覧の取得に失敗していても、作成ボタンから問い合わせを作るシートを出せる")
    func createAfterLoadFailure() async throws {
        // Arrange

        let driver = try await settledInquiryDriver(.inquiriesLoadFailsOnce)

        // Act

        try driver.perform("create")

        // Assert

        #expect(driver.snapshot == Expected.creationScreen(
            .init(),
            actions: Expected.emptyCreationActions,
            list: .init(inquiries: [], hasLoaded: false, loadFailure: "noNetwork")
        ))
    }

    // MARK: - 詳細

    @Test("問い合わせを開くと、最新のメッセージを出し、運営の返信を既読にする")
    func openDetail() async throws {
        // Arrange

        let driver = try await settledInquiryDriver(.inquiries)

        // Act

        try await driver.performAndSettle("openInquiry", ["id": "bug-report"])

        // Assert

        #expect(driver.snapshot == Expected.detailScreen(
            .init(inquiryId: "bug-report", messages: Expected.bugLatestMessages, hasOlder: true),
            actions: [Expected.inputMessage, Expected.loadOlder, Expected.refreshDetail, Expected.back]
        ))
    }

    @Test("オフラインと分かっていれば、運営の返信が未読の問い合わせを開いても既読にしない")
    func openInquiryOffline() async throws {
        // Arrange

        let driver = try await settledInquiryDriver(.inquiriesOffline)

        // Act

        try await driver.performAndSettle("openInquiry", ["id": "bug-report"])

        // Assert

        #expect(driver.snapshot == Expected.detailScreen(
            .init(inquiryId: "bug-report", messages: Expected.bugLatestMessages, hasUnreadReply: true, hasOlder: true),
            actions: [Expected.inputMessage, Expected.loadOlder, Expected.refreshDetail, Expected.back],
            list: Expected.loadedList
        ))
    }

    @Test("「さらに読み込む」を押すと、古いメッセージを先頭に足す")
    func loadOlder() async throws {
        // Arrange

        let driver = try await settledInquiryDriver(.inquiries)
        try await driver.performAndSettle("openInquiry", ["id": "bug-report"])

        // Act

        try await driver.performAndSettle("loadOlder")

        // Assert

        #expect(driver.snapshot == Expected.detailScreen(
            .init(
                inquiryId: "bug-report",
                messages: [
                    Expected.message("bug-1", "user", "アプリが落ちます"),
                    Expected.message("bug-2", "admin", "端末とOSのバージョンを教えてください"),
                ] + Expected.bugLatestMessages
            ),
            actions: [Expected.inputMessage, Expected.refreshDetail, Expected.back]
        ))
    }

    @Test("本文を書くと、送信ボタンを押せるようになる")
    func inputMessage() async throws {
        // Arrange

        let driver = try await settledInquiryDriver(.inquiries)
        try await driver.performAndSettle("openInquiry", ["id": "usage"])

        // Act

        try driver.perform("inputBody", ["body": "追加です"])

        // Assert

        #expect(driver.snapshot == Expected.detailScreen(
            .init(
                inquiryId: "usage",
                messages: [Expected.message("usage-1", "user", "テンプレートの使い方を教えてください")],
                body: "追加です",
                canSubmit: true
            ),
            actions: [Expected.inputMessage, Expected.submit, Expected.refreshDetail, Expected.back],
            list: Expected.loadedList
        ))
    }

    @Test("送信すると、送ったメッセージを末尾に足して入力を空にする")
    func sendMessage() async throws {
        // Arrange

        let driver = try await settledInquiryDriver(.inquiries)
        try await driver.performAndSettle("openInquiry", ["id": "usage"])
        try driver.perform("inputBody", ["body": "追加です"])

        // Act

        try await driver.performAndSettle("submit")

        // Assert

        #expect(driver.snapshot == Expected.detailScreen(
            .init(
                inquiryId: "usage",
                messages: [
                    Expected.message("usage-1", "user", "テンプレートの使い方を教えてください"),
                    Expected.message("sent-1", "user", "追加です"),
                ]
            ),
            actions: [Expected.inputMessage, Expected.refreshDetail, Expected.back],
            // 送った問い合わせは更新が新しくなるので、一覧の先頭へ移る
            list: .init(inquiries: [Expected.usage, Expected.bugReport], unreadCount: 1)
        ))
    }

    @Test("送れなければ、入力を残してアラートを出す")
    func sendMessageFails() async throws {
        // Arrange

        let driver = try await settledInquiryDriver(.inquiriesSendFails)
        try await driver.performAndSettle("openInquiry", ["id": "usage"])
        try driver.perform("inputBody", ["body": "追加です"])

        // Act

        try await driver.performAndSettle("submit")

        // Assert

        #expect(driver.snapshot == Expected.detailScreen(
            .init(
                inquiryId: "usage",
                messages: [Expected.message("usage-1", "user", "テンプレートの使い方を教えてください")],
                body: "追加です",
                canSubmit: true,
                failure: "rateLimited"
            ),
            actions: [Expected.closeAlert],
            list: Expected.loadedList
        ))
    }

    @Test("詳細から戻ると、一覧に戻って取り直し、既読にした返信は未読でなくなる")
    func backToList() async throws {
        // Arrange

        let driver = try await settledInquiryDriver(.inquiries)
        try await driver.performAndSettle("openInquiry", ["id": "bug-report"])

        // Act

        try await driver.performAndSettle("back")

        // Assert

        #expect(driver.snapshot == Expected.listScreen(Expected.readList))
    }

    @Test("送信してから一覧に戻ると、取り直した一覧でも送った問い合わせが先頭に並ぶ")
    func backToListAfterSending() async throws {
        // Arrange

        let driver = try await settledInquiryDriver(.inquiries)
        try await driver.performAndSettle("openInquiry", ["id": "usage"])
        try driver.perform("inputBody", ["body": "追加です"])
        try await driver.performAndSettle("submit")

        // Act

        try await driver.performAndSettle("back")

        // Assert

        #expect(driver.snapshot == Expected.listScreen(
            .init(inquiries: [Expected.usage, Expected.bugReport], unreadCount: 1)
        ))
    }

    // MARK: - 作成

    @Test("作成ボタンを押すと、入力の空の、問い合わせを作るシートを出す")
    func openCreation() async throws {
        // Arrange

        let driver = try await settledInquiryDriver(.inquiries)

        // Act

        try driver.perform("create")

        // Assert

        #expect(driver.snapshot == Expected.creationScreen(.init(), actions: Expected.emptyCreationActions))
    }

    @Test("種類と本文を入れると、送信ボタンを押せるようになる")
    func fillCreation() async throws {
        // Arrange

        let driver = try await settledInquiryDriver(.inquiries)
        try driver.perform("create")
        try driver.perform("selectCategory", ["category": "feature"])

        // Act

        try driver.perform("inputBody", ["body": "ダークモードがほしいです"])

        // Assert

        #expect(driver.snapshot == Expected.creationScreen(
            .init(category: "feature", body: "ダークモードがほしいです", canSubmit: true),
            actions: [Expected.selectCategory, Expected.inputCreationBody, Expected.submit, Expected.close]
        ))
    }

    @Test("送信すると、シートを閉じて一覧に足し、作った問い合わせの詳細を開く")
    func submitCreation() async throws {
        // Arrange

        let driver = try await settledInquiryDriver(.inquiries)
        try driver.perform("create")
        try driver.perform("selectCategory", ["category": "feature"])
        try driver.perform("inputBody", ["body": "ダークモードがほしいです"])

        // Act

        try await driver.performAndSettle("submit")

        // Assert

        let created = InquiryListSnapshot.Item(id: "created-1", category: "feature", status: "open")
        #expect(driver.snapshot == Expected.detailScreen(
            .init(
                inquiryId: "created-1",
                messages: [Expected.message("created-1-1", "user", "ダークモードがほしいです")]
            ),
            actions: [Expected.inputMessage, Expected.refreshDetail, Expected.back],
            list: .init(inquiries: [created, Expected.bugReport, Expected.usage], unreadCount: 1)
        ))
    }

    @Test("作成を送れなければ、入力を残してアラートを出す")
    func submitCreationFails() async throws {
        // Arrange

        let driver = try await settledInquiryDriver(.inquiriesSendFails)
        try driver.perform("create")
        try driver.perform("selectCategory", ["category": "feature"])
        try driver.perform("inputBody", ["body": "ダークモードがほしいです"])

        // Act

        try await driver.performAndSettle("submit")

        // Assert

        #expect(driver.snapshot == Expected.creationScreen(
            .init(category: "feature", body: "ダークモードがほしいです", canSubmit: true, failure: "rateLimited"),
            actions: [Expected.closeAlert]
        ))
    }

    @Test("入力してから閉じると破棄の確認を出し、破棄すると一覧に戻る")
    func discardCreation() async throws {
        // Arrange

        let driver = try await settledInquiryDriver(.inquiries)
        try driver.perform("create")
        try driver.perform("selectCategory", ["category": "feature"])
        try driver.perform("close")
        let confirming = driver.snapshot

        // Act

        try driver.perform("discard")

        // Assert

        #expect(confirming == Expected.creationScreen(
            .init(category: "feature", isPresentedDiscardConfirm: true),
            actions: [Expected.discard, Expected.cancelDiscard]
        ))
        #expect(driver.snapshot == Expected.listScreen())
    }

    @Test("種類がどれでもなければ、引数の誤りを返す")
    func invalidCategory() async throws {
        // Arrange

        let driver = try await settledInquiryDriver(.inquiries)
        try driver.perform("create")

        // Act

        let error = #expect(throws: IntrospectionError.self) {
            try driver.perform("selectCategory", ["category": "unknown"])
        }

        // Assert

        #expect(error == IntrospectionError(
            code: .invalidArguments,
            message: "category は [\"bug\", \"feature\", \"usage\", \"account\", \"other\"] のどれかです"
        ))
    }

}
