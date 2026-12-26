//
//  InquiryCreationViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
@testable import HometeDomain
import Testing

@MainActor
struct InquiryCreationViewModelTest {

    let tasks = TaskTracker()
    /// 親へ伝えた結果（作った問い合わせ・破棄した`nil`）
    let finished = TestBox<[Inquiry?]>(value: [])

    @Test("種類を選ぶと、選んだ種類にする")
    func categorySelected() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.categorySelected(.bug))

        // Assert

        #expect(viewModel.state == .init(category: .bug))
    }

    @Test("本文を書き換えると、書いた本文にする")
    func bodyChanged() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.bodyChanged("動きません"))

        // Assert

        #expect(viewModel.state == .init(submission: .init(body: "動きません")))
    }

    @Test("何も入力していなければ、閉じるボタンでそのまま閉じる")
    func closeWithoutInput() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.closeTapped)

        // Assert

        #expect(viewModel.state == .init())
        #expect(finished.value == [nil])
    }

    @Test("入力していれば、閉じるボタンで破棄の確認を出す")
    func closeWithInput() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.categorySelected(.bug))

        // Act

        viewModel.send(.closeTapped)

        // Assert

        #expect(viewModel.state == .init(category: .bug, isPresentedDiscardConfirm: true))
        #expect(finished.value.isEmpty)
    }

    @Test("破棄の確認で「破棄する」を押すと、閉じる")
    func discardConfirmed() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.categorySelected(.bug))
        viewModel.send(.closeTapped)

        // Act

        viewModel.send(.discardConfirmed)

        // Assert

        #expect(viewModel.state == .init(category: .bug))
        #expect(finished.value == [nil])
    }

    @Test("破棄の確認を閉じると、入力を残して確認を消す")
    func discardConfirmDismissed() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.categorySelected(.bug))
        viewModel.send(.closeTapped)

        // Act

        viewModel.send(.discardConfirmDismissed)

        // Assert

        #expect(viewModel.state == .init(category: .bug))
        #expect(finished.value.isEmpty)
    }

    @Test("送信すると問い合わせを作り、作った問い合わせを親へ伝える")
    func submitted() async {
        // Arrange

        let viewModel = makeViewModel(create: { _ in
            .init(inquiry: .makeForTest(id: "created"), message: .makeForTest(id: "message"))
        })
        viewModel.send(.categorySelected(.bug))
        viewModel.send(.bodyChanged("動きません"))

        // Act

        viewModel.send(.submitTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(category: .bug))
        #expect(finished.value == [.makeForTest(id: "created")])
    }

    @Test("送れなければ、入力を残して理由を出し、親へは伝えない")
    func submitFailed() async {
        // Arrange

        let viewModel = makeViewModel(create: { _ in throw InquiryError.rateLimited })
        viewModel.send(.categorySelected(.bug))
        viewModel.send(.bodyChanged("動きません"))

        // Act

        viewModel.send(.submitTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(
            category: .bug,
            submission: .init(body: "動きません", failure: .rateLimited, requestId: "request-1")
        ))
        #expect(finished.value.isEmpty)
    }

    @Test("送れなかったときのアラートを閉じると、理由を消す")
    func failureDismissed() async {
        // Arrange

        let viewModel = makeViewModel(create: { _ in throw InquiryError.rateLimited })
        viewModel.send(.categorySelected(.bug))
        viewModel.send(.bodyChanged("動きません"))
        viewModel.send(.submitTapped)
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.failureDismissed)

        // Assert

        #expect(viewModel.state == .init(
            category: .bug,
            submission: .init(body: "動きません", requestId: "request-1")
        ))
    }

    @Test("閉じた後にもう一度閉じても、親へ伝えるのは1回だけ")
    func finishOnce() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.closeTapped)

        // Act

        viewModel.send(.closeTapped)

        // Assert

        #expect(finished.value == [nil])
    }

}

private extension InquiryCreationViewModelTest {

    func makeViewModel(
        create: @Sendable @escaping (InquiryCreationRequest) async throws -> InquiryPostResult = { _ in
            .init(inquiry: .makeForTest(id: "created"), message: .makeForTest(id: "message"))
        }
    ) -> InquiryCreationViewModel {
        let finished = finished
        return InquiryCreationViewModel(
            store: InquiryCreationStore(inquiryClient: .init(create: create), makeRequestId: { "request-1" }),
            tasks: tasks,
            onFinish: { finished.value.append($0) }
        )
    }

}
