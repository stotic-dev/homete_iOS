//
//  HouseworkRequestViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct HouseworkRequestViewModelTest {

    private let account = Account(id: "own", userName: "たいち", cohabitantId: "cohabitant")
    private let members = CohabitantMemberList(
        value: [
            .init(id: "own", userName: "たいち"),
            .init(id: "partner", userName: "はなこ"),
            .init(id: "child", userName: "じろう"),
        ],
        ownId: "own"
    )
    /// お願いしていない、未完了の家事
    private let item = HouseworkBoardItem.makeForPreview(id: "laundry", title: "洗濯", state: .incomplete)

    @Test("1件の家事では、自分をのぞくメンバーを選べ、まだ誰も選んでいないのでお願いできない")
    func initialState() {
        // Act

        let viewModel = makeViewModel()

        // Assert

        #expect(viewModel.selectableMembers == [
            .init(id: "child", userName: "じろう"),
            .init(id: "partner", userName: "はなこ"),
        ])
        #expect(viewModel.state == .init())
        #expect(viewModel.canRequest == false)
        #expect(viewModel.isReassigning == false)
    }

    @Test("お願い中の家事では、いまお願いされている人をのぞいた1人を最初から選び、お願いし直す")
    func initialStateWhenReassigning() {
        // Arrange

        let requested = HouseworkBoardItem.makeForPreview(
            id: "laundry",
            state: .incomplete,
            request: .init(
                requesteeId: "partner",
                requesterId: "own",
                requestedAt: .previewDate(year: 2026, month: 1, day: 1)
            )
        )

        // Act

        let viewModel = makeViewModel(items: [requested])

        // Assert

        #expect(viewModel.selectableMembers == [.init(id: "child", userName: "じろう")])
        #expect(viewModel.state == .init(selectedMemberId: "child"))
        #expect(viewModel.isReassigning == true)
    }

    @Test("まとめてお願いするときは、お願い中の家事があっても自分をのぞく全員を選べる")
    func bulkItemsSelectAllOthers() {
        // Arrange

        let requested = HouseworkBoardItem.makeForPreview(
            id: "dishes",
            state: .incomplete,
            request: .init(
                requesteeId: "partner",
                requesterId: "own",
                requestedAt: .previewDate(year: 2026, month: 1, day: 1)
            )
        )

        // Act

        let viewModel = makeViewModel(items: [item, requested])

        // Assert

        #expect(viewModel.selectableMembers == [
            .init(id: "child", userName: "じろう"),
            .init(id: "partner", userName: "はなこ"),
        ])
        #expect(viewModel.isReassigning == false)
    }

    @Test("選べないメンバーを選ぼうとしても、選択は変わらない")
    func memberSelectedIgnoresUnselectable() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.memberSelected(userId: "own"))

        // Assert

        #expect(viewModel.state == .init())
    }

    @Test("お願いすると、選んだ人へのお願いを送り、お願いできたことを返す")
    func requestSendsCommand() async {
        // Arrange

        let sent = TestBox<[Sent]>(value: [])
        var outcomes: [HouseworkRequestViewModel.Outcome] = []
        let viewModel = makeViewModel(
            commandClient: .init(request: { commands, requesteeId, cohabitantId in
                sent.value.append(.init(commands: commands, requesteeId: requesteeId, cohabitantId: cohabitantId))
            }),
            onFinish: { outcomes.append($0) }
        )
        viewModel.send(.memberSelected(userId: "child"))

        // Act

        viewModel.send(.requestTapped)
        await tasks.waitUntilIdle()

        // Assert

        let expected = [Sent(
            commands: [.init(item: item.originalItem, isRegistered: false)],
            requesteeId: "child",
            cohabitantId: "cohabitant"
        )]
        #expect(sent.value == expected)
        #expect(outcomes == [.requested])
    }

    @Test("お願いしている途中にもう一度押しても、送るのは1回だけにする")
    func requestTappedTwiceSendsOnce() async {
        // Arrange

        let count = TestBox<Int>(value: 0)
        let viewModel = makeViewModel(commandClient: .init(request: { _, _, _ in count.value += 1 }))
        viewModel.send(.memberSelected(userId: "child"))
        viewModel.send(.requestTapped)

        // Act

        viewModel.send(.requestTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(count.value == 1)
    }

    @Test("お願いに失敗したら、選んだ人を残してエラーを出し、閉じない")
    func requestFailed() async {
        // Arrange

        var outcomes: [HouseworkRequestViewModel.Outcome] = []
        let viewModel = makeViewModel(
            commandClient: .init(request: { _, _, _ in throw DomainError.noNetwork }),
            onFinish: { outcomes.append($0) }
        )
        viewModel.send(.memberSelected(userId: "child"))

        // Act

        viewModel.send(.requestTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(viewModel.state == .init(selectedMemberId: "child", error: .noNetwork))
        #expect(outcomes == [])
    }

    @Test("閉じるボタンを押すと、お願いせずに閉じたことを返す")
    func closeTapped() {
        // Arrange

        var outcomes: [HouseworkRequestViewModel.Outcome] = []
        let viewModel = makeViewModel(onFinish: { outcomes.append($0) })

        // Act

        viewModel.send(.closeTapped)

        // Assert

        #expect(outcomes == [.cancelled])
    }

    @Test("お願いしている途中は、閉じるボタンとお願いする人の変更を受け付けない", arguments: [
        HouseworkRequestViewModel.Action.closeTapped,
        .memberSelected(userId: "partner"),
    ])
    func ignoresWhileSaving(action: HouseworkRequestViewModel.Action) {
        // Arrange

        var outcomes: [HouseworkRequestViewModel.Outcome] = []
        let viewModel = makeViewModel(onFinish: { outcomes.append($0) })
        viewModel.send(.memberSelected(userId: "child"))
        viewModel.send(.requestTapped)

        // Act

        viewModel.send(action)

        // Assert

        #expect(viewModel.state == .init(selectedMemberId: "child", isSaving: true))
        #expect(outcomes == [])
    }

    @Test("親が閉じた後にお願いが終わっても、結果を返さない")
    func ignoresResultAfterClose() async {
        // Arrange

        var outcomes: [HouseworkRequestViewModel.Outcome] = []
        let viewModel = makeViewModel(onFinish: { outcomes.append($0) })
        viewModel.send(.memberSelected(userId: "child"))
        viewModel.send(.requestTapped)

        // Act

        viewModel.close()
        await tasks.waitUntilIdle()

        // Assert

        #expect(outcomes == [])
    }

    // MARK: - Helper

    private let tasks = TaskTracker()

    private struct Sent: Equatable {

        let commands: [HouseworkRequestCommand]
        let requesteeId: String
        let cohabitantId: String

    }

    private func makeViewModel(
        items: [HouseworkBoardItem]? = nil, // swiftlint:disable:this discouraged_optional_collection
        commandClient: HouseworkCommandClient = .init(),
        onFinish: @escaping @MainActor (HouseworkRequestViewModel.Outcome) -> Void = { _ in }
    ) -> HouseworkRequestViewModel {
        HouseworkRequestViewModel(
            items: items ?? [item],
            step: .detail,
            members: members,
            account: account,
            houseworkListStore: HouseworkListStore(houseworkCommandClient: commandClient),
            tasks: tasks,
            onFinish: onFinish
        )
    }

}
