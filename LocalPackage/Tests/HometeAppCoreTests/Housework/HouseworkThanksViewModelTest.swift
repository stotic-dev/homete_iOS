//
//  HouseworkThanksViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct HouseworkThanksViewModelTest {

    private let account = Account(id: "own", userName: "たいち", cohabitantId: "cohabitant")
    /// パートナーが完了にした家事
    private let item = HouseworkBoardItem.makeForPreview(
        id: "cooking",
        title: "料理",
        point: 30,
        state: .completed,
        executorId: "partner"
    )
    private let sentAt = Date(timeIntervalSince1970: 1_767_236_400)

    @Test("まだ送っていない家事では、空の入力から始め、送れない")
    func initialState() {
        // Act

        let viewModel = makeViewModel()

        // Assert

        #expect(viewModel.state == .init(draft: .init(message: "", sentThanks: nil)))
    }

    @Test("コメントを送った家事では、送ったコメントを入力に入れて始める")
    func initialStateWithSentComment() {
        // Arrange

        let sentThanks = HouseworkThanks(comment: "助かったよ", sentAt: sentAt)

        // Act

        let viewModel = makeViewModel(sentThanks: sentThanks)

        // Assert

        #expect(viewModel.state == .init(draft: .init(message: "助かったよ", sentThanks: sentThanks)))
    }

    @Test("メッセージを入力すると、入力中の内容を変える")
    func messageChanged() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.messageChanged(" ありがとう\n"))

        // Assert

        #expect(viewModel.state == .init(draft: .init(message: " ありがとう\n", sentThanks: nil)))
    }

    @Test("送ると、前後の空白を除いたコメントで書き込み、初めて伝えたことを返す")
    func sendTappedRecordsThanks() async {
        // Arrange

        let written = TestBox<[ThanksWrite]>(value: [])
        var outcomes: [HouseworkThanksViewModel.Outcome] = []
        let viewModel = makeViewModel(
            commandClient: .init(sendThanks: { ids, comment, cohabitantId in
                written.value.append(.init(houseworkIds: ids, comment: comment, cohabitantId: cohabitantId))
                return [.recorded]
            }),
            onFinish: { outcomes.append($0) }
        )
        viewModel.send(.messageChanged(" ありがとう\n"))

        // Act

        viewModel.send(.sendTapped)
        await tasks.waitUntilIdle()

        // Assert

        let expected = [ThanksWrite(houseworkIds: ["cooking"], comment: "ありがとう", cohabitantId: "cohabitant")]
        #expect(written.value == expected)
        #expect(outcomes == [.sent(isFirstThanks: true)])
    }

    @Test("送ったコメントを直したときは、初めて伝えたのではないことを返す")
    func sendTappedUpdatesComment() async {
        // Arrange

        var outcomes: [HouseworkThanksViewModel.Outcome] = []
        let viewModel = makeViewModel(
            sentThanks: .init(comment: "助かったよ", sentAt: sentAt),
            commandClient: .init(sendThanks: { _, _, _ in [.updated] }),
            onFinish: { outcomes.append($0) }
        )
        viewModel.send(.messageChanged("いつも助かってるよ"))

        // Act

        viewModel.send(.sendTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(outcomes == [.sent(isFirstThanks: false)])
    }

    @Test("送れない入力（空白だけ・送ったコメントのまま）では、書き込まない", arguments: [
        (message: "  \n", sentComment: nil),
        (message: "助かったよ", sentComment: "助かったよ"),
    ] as [(message: String, sentComment: String?)])
    func sendTappedIgnoresUnsubmittable(message: String, sentComment: String?) async {
        // Arrange

        let written = TestBox<[ThanksWrite]>(value: [])
        let viewModel = makeViewModel(
            sentThanks: sentComment.map { .init(comment: $0, sentAt: sentAt) },
            commandClient: .init(sendThanks: { ids, comment, cohabitantId in
                written.value.append(.init(houseworkIds: ids, comment: comment, cohabitantId: cohabitantId))
                return [.recorded]
            })
        )
        viewModel.send(.messageChanged(message))

        // Act

        viewModel.send(.sendTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(written.value == [])
    }

    @Test("送れなかったときは、入力を残してエラーを出し、結果を返さない")
    func sendFailed() async {
        // Arrange

        var outcomes: [HouseworkThanksViewModel.Outcome] = []
        let viewModel = makeViewModel(
            commandClient: .init(sendThanks: { _, _, _ in throw DomainError.houseworkChangedByOther }),
            onFinish: { outcomes.append($0) }
        )
        viewModel.send(.messageChanged("ありがとう"))

        // Act

        viewModel.send(.sendTapped)
        await tasks.waitUntilIdle()

        // Assert

        let expected = HouseworkThanksViewModel.State(
            draft: .init(message: "ありがとう", sentThanks: nil),
            error: .houseworkChangedByOther
        )
        #expect(viewModel.state == expected)
        #expect(outcomes == [])
    }

    @Test("下へのスワイプで閉じると、送らずに閉じたことを返す")
    func dismissed() {
        // Arrange

        var outcomes: [HouseworkThanksViewModel.Outcome] = []
        let viewModel = makeViewModel(onFinish: { outcomes.append($0) })

        // Act

        viewModel.send(.dismissed)

        // Assert

        #expect(outcomes == [.cancelled])
    }

    @Test("送っている途中は、閉じる操作とメッセージの変更を受け付けない", arguments: [
        HouseworkThanksViewModel.Action.dismissed,
        .messageChanged("別のメッセージ"),
    ])
    func ignoresWhileSending(action: HouseworkThanksViewModel.Action) {
        // Arrange

        var outcomes: [HouseworkThanksViewModel.Outcome] = []
        let viewModel = makeViewModel(onFinish: { outcomes.append($0) })
        viewModel.send(.messageChanged("ありがとう"))
        viewModel.send(.sendTapped)

        // Act

        viewModel.send(action)

        // Assert

        let expected = HouseworkThanksViewModel.State(
            draft: .init(message: "ありがとう", sentThanks: nil),
            isSending: true
        )
        #expect(viewModel.state == expected)
        #expect(outcomes == [])
    }

    @Test("親が閉じた後に送り終わっても、結果を返さない")
    func ignoresResultAfterClose() async {
        // Arrange

        var outcomes: [HouseworkThanksViewModel.Outcome] = []
        let viewModel = makeViewModel(onFinish: { outcomes.append($0) })
        viewModel.send(.messageChanged("ありがとう"))
        viewModel.send(.sendTapped)

        // Act

        viewModel.close()
        await tasks.waitUntilIdle()

        // Assert

        #expect(outcomes == [])
    }

    // MARK: - Helper

    private let tasks = TaskTracker()

    private func makeViewModel(
        sentThanks: HouseworkThanks? = nil,
        commandClient: HouseworkCommandClient = .init(),
        onFinish: @escaping @MainActor (HouseworkThanksViewModel.Outcome) -> Void = { _ in }
    ) -> HouseworkThanksViewModel {
        HouseworkThanksViewModel(
            item: item,
            sentThanks: sentThanks,
            step: .detail,
            account: account,
            houseworkListStore: HouseworkListStore(houseworkCommandClient: commandClient),
            tasks: tasks,
            onFinish: onFinish
        )
    }

}
