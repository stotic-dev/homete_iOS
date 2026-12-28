//
//  InquiryDetailViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

@MainActor
struct InquiryDetailViewModelTest {

    let tasks = TaskTracker()
    /// 一覧へ反映した問い合わせ
    let updated = TestBox<[Inquiry]>(value: [])

    @Test("画面が出ると、最新のメッセージを古い順に並べて出す")
    func appeared() async {
        // Arrange

        let viewModel = makeViewModel(fetch: { _, _ in
            .init(
                inquiry: .makeForTest(id: "inquiry"),
                messages: [.makeForTest(id: "new"), .makeForTest(id: "old")],
                nextCursor: "cursor"
            )
        })

        // Act

        viewModel.send(.appeared)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(detail: .init(
            inquiry: .makeForTest(id: "inquiry"),
            messages: [.makeForTest(id: "old"), .makeForTest(id: "new")],
            olderCursor: "cursor"
        )))
        #expect(updated.value.isEmpty)
    }

    @Test("運営の返信が未読なら、出したときに既読にして一覧へ反映する")
    func appearedWithUnreadReply() async {
        // Arrange

        let viewModel = makeViewModel(
            fetch: { _, _ in
                .init(
                    inquiry: .makeForTest(id: "inquiry", hasUnreadReply: true),
                    messages: [.makeForTest(id: "reply", sender: .admin)],
                    nextCursor: nil
                )
            },
            markRead: { _, _ in .makeForTest(id: "inquiry") }
        )

        // Act

        viewModel.send(.appeared)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(detail: .init(
            inquiry: .makeForTest(id: "inquiry"),
            messages: [.makeForTest(id: "reply", sender: .admin)]
        )))
        // 応答を待たずに既読にした問い合わせを伝え、応答の問い合わせで置き換える
        let readReply = Inquiry(
            id: "inquiry",
            category: .bug,
            status: .open,
            createdAt: Date(timeIntervalSince1970: 0),
            updatedAt: Date(timeIntervalSince1970: 0),
            lastMessageAt: Date(timeIntervalSince1970: 0),
            lastMessageSender: .admin,
            hasUnreadReply: false,
            messageCount: 1
        )
        #expect(updated.value == [readReply, .makeForTest(id: "inquiry")])
    }

    @Test("「さらに読み込む」を押すと、古いメッセージを先頭に足す")
    func loadOlderTapped() async {
        // Arrange

        let viewModel = makeViewModel(fetch: { _, cursor in
            cursor == nil
                ? .init(inquiry: .makeForTest(id: "inquiry"), messages: [.makeForTest(id: "new")], nextCursor: "cursor")
                : .init(inquiry: .makeForTest(id: "inquiry"), messages: [.makeForTest(id: "old")], nextCursor: nil)
        })
        viewModel.send(.appeared)
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.loadOlderTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(detail: .init(
            inquiry: .makeForTest(id: "inquiry"),
            messages: [.makeForTest(id: "old"), .makeForTest(id: "new")]
        )))
    }

    @Test("入力欄を書き換えると、書いた本文にする")
    func messageChanged() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.messageChanged("追加です"))

        // Assert

        #expect(viewModel.state == .init(submission: .init(body: "追加です")))
    }

    @Test("送信すると、送ったメッセージを末尾に足し、入力を空にして一覧へ反映する")
    func submitted() async {
        // Arrange

        let viewModel = makeViewModel(sendMessage: { _, _, _ in
            .init(inquiry: .makeForTest(id: "inquiry"), message: .makeForTest(id: "sent"))
        })
        viewModel.send(.messageChanged("追加です"))

        // Act

        viewModel.send(.submitTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(detail: .init(
            inquiry: .makeForTest(id: "inquiry"),
            messages: [.makeForTest(id: "sent")]
        )))
        #expect(updated.value == [.makeForTest(id: "inquiry")])
    }

    @Test("送れなければ、入力を残して理由を出す")
    func submitFailed() async {
        // Arrange

        let viewModel = makeViewModel(sendMessage: { _, _, _ in throw InquiryError.rateLimited })
        viewModel.send(.messageChanged("追加です"))

        // Act

        viewModel.send(.submitTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(submission: .init(
            body: "追加です",
            failure: .rateLimited,
            requestId: "request-1"
        )))
        #expect(updated.value.isEmpty)
    }

    @Test("送れなかったときのアラートを閉じると、理由を消す")
    func failureDismissed() async {
        // Arrange

        let viewModel = makeViewModel(sendMessage: { _, _, _ in throw InquiryError.rateLimited })
        viewModel.send(.messageChanged("追加です"))
        viewModel.send(.submitTapped)
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.failureDismissed)

        // Assert

        #expect(viewModel.state == .init(submission: .init(body: "追加です", requestId: "request-1")))
    }

}

private extension InquiryDetailViewModelTest {

    func makeViewModel(
        fetch: @Sendable @escaping (String, String?) async throws -> InquiryDetailPage = { _, _ in
            .init(inquiry: .makeForTest(id: "inquiry"), messages: [], nextCursor: nil)
        },
        sendMessage: @Sendable @escaping (String, String, String) async throws -> InquiryPostResult = { _, _, _ in
            .init(inquiry: .makeForTest(id: "inquiry"), message: .makeForTest(id: "sent"))
        },
        markRead: @Sendable @escaping (String, String) async throws -> Inquiry = { _, _ in .makeForTest(id: "inquiry") }
    ) -> InquiryDetailViewModel {
        let updated = updated
        return InquiryDetailViewModel(
            store: InquiryDetailStore(
                inquiryId: "inquiry",
                inquiryClient: .init(fetch: fetch, sendMessage: sendMessage, markRead: markRead),
                makeRequestId: { "request-1" },
                onUpdate: { updated.value.append($0) }
            ),
            tasks: tasks
        )
    }

}
