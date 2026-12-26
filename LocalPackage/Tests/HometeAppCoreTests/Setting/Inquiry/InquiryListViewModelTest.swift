//
//  InquiryListViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

@MainActor
struct InquiryListViewModelTest {

    let tasks = TaskTracker()
    /// 開いた問い合わせの詳細のID
    let openedDetails = TestBox<[String]>(value: [])

    @Test("一覧が出ると、先頭のページを取得する")
    func appeared() async {
        // Arrange

        let viewModel = makeViewModel(list: { _ in
            .init(inquiries: [.makeForTest(id: "a")], nextCursor: "cursor", unreadCount: 1)
        })

        // Act

        viewModel.send(.appeared)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(list: .init(
            inquiries: [.makeForTest(id: "a")],
            unreadCount: 1,
            nextCursor: "cursor",
            hasLoaded: true
        )))
    }

    @Test("末尾まで表示すると、次のページを足す")
    func endReached() async {
        // Arrange

        let viewModel = makeViewModel(list: { cursor in
            cursor == nil
                ? .init(inquiries: [.makeForTest(id: "a")], nextCursor: "cursor", unreadCount: 0)
                : .init(inquiries: [.makeForTest(id: "b")], nextCursor: nil, unreadCount: 0)
        })
        viewModel.send(.appeared)
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.endReached)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(list: .init(
            inquiries: [.makeForTest(id: "a"), .makeForTest(id: "b")],
            hasLoaded: true
        )))
    }

    @Test("取得に失敗したときに「再読み込み」を押すと、取り直す")
    func retryTapped() async {
        // Arrange

        let fails = TestBox(value: true)
        let viewModel = makeViewModel(list: { _ in
            if fails.value {
                throw DomainError.noNetwork
            }
            return .init(inquiries: [.makeForTest(id: "a")], nextCursor: nil, unreadCount: 0)
        })
        viewModel.send(.appeared)
        await tasks.waitUntilIdle()
        fails.value = false

        // Act

        viewModel.send(.retryTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(list: .init(inquiries: [.makeForTest(id: "a")], hasLoaded: true)))
    }

    @Test("問い合わせを押すと、その詳細を開く")
    func inquiryTapped() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.inquiryTapped(id: "a"))

        // Assert

        #expect(viewModel.state == .init())
        #expect(openedDetails.value == ["a"])
    }

    @Test("作成ボタンを押すと、入力の空の、問い合わせを作るシートを出す")
    func createTapped() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.createTapped)

        // Assert

        #expect(viewModel.state == .init(isPresentedCreation: true))
        #expect(viewModel.creation?.state == .init())
    }

    @Test("問い合わせを作るシートを閉じると、シートを消す")
    func creationDismissed() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.createTapped)

        // Act

        viewModel.send(.creationDismissed)

        // Assert

        #expect(viewModel.state == .init())
        #expect(viewModel.creation == nil)
    }

    @Test("問い合わせを作り終えると、シートを閉じて一覧に足し、その詳細を開く")
    func created() async {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.createTapped)
        viewModel.creation?.send(.categorySelected(.bug))
        viewModel.creation?.send(.bodyChanged("動きません"))

        // Act

        viewModel.creation?.send(.submitTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(list: .init(inquiries: [.makeForTest(id: "created")])))
        #expect(openedDetails.value == ["created"])
    }

    @Test("問い合わせを作るシートで入力を破棄すると、シートを閉じ、詳細は開かない")
    func creationDiscarded() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.createTapped)

        // Act

        viewModel.creation?.send(.closeTapped)

        // Assert

        #expect(viewModel.state == .init())
        #expect(openedDetails.value.isEmpty)
    }

}

private extension InquiryListViewModelTest {

    func makeViewModel(
        list: @Sendable @escaping (String?) async throws -> InquiryListPage = { _ in
            .init(inquiries: [], nextCursor: nil, unreadCount: 0)
        }
    ) -> InquiryListViewModel {
        let openedDetails = openedDetails
        let inquiryClient = InquiryClient(
            create: { _ in .init(inquiry: .makeForTest(id: "created"), message: .makeForTest(id: "message")) },
            list: list
        )
        return InquiryListViewModel(
            inquiryListStore: InquiryListStore(inquiryClient: inquiryClient),
            makeCreationStore: { InquiryCreationStore(inquiryClient: inquiryClient, makeRequestId: { "request-1" }) },
            openDetail: { openedDetails.value.append($0) },
            tasks: tasks
        )
    }

}
