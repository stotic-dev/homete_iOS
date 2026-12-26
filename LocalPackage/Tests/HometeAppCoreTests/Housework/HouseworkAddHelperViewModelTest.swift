//
//  HouseworkAddHelperViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct HouseworkAddHelperViewModelTest {

    private let account = Account(id: "own", userName: "たいち", cohabitantId: "cohabitant")
    private let members = CohabitantMemberList(
        value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
        ownId: "own"
    )
    /// 自分が1人で完了にした家事
    private let item = HouseworkBoardItem.makeForPreview(
        id: "laundry",
        title: "洗濯",
        point: 10,
        state: .completed,
        executorId: "own"
    )

    @Test("開いた直後は、もともとの担当者を外せない状態で選び、担当者が変わっていないので保存できない")
    func initialState() {
        // Act

        let viewModel = makeViewModel()

        // Assert

        let expected = HouseworkAddHelperViewModel.State(allocation: .init(
            memberIds: ["own", "partner"],
            selectedIds: ["own"],
            basePoint: 10,
            lockedIds: ["own"]
        ))
        #expect(viewModel.state == expected)
        #expect(viewModel.canSave == false)
    }

    @Test("もともとの担当者は、選択を切り替えても外せない")
    func originalExecutorIsLocked() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.memberToggled(userId: "own"))

        // Assert

        let expected = HouseworkAddHelperViewModel.State(allocation: .init(
            memberIds: ["own", "partner"],
            selectedIds: ["own"],
            basePoint: 10,
            lockedIds: ["own"]
        ))
        #expect(viewModel.state == expected)
    }

    @Test("手伝った人を選ぶと、担当者を均等割りにし直し、保存できるようになる")
    func memberToggled() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.memberToggled(userId: "partner"))

        // Assert

        let expected = HouseworkAddHelperViewModel.State(allocation: .init(
            memberIds: ["own", "partner"],
            selectedIds: ["own", "partner"],
            basePoint: 10,
            lockedIds: ["own"]
        ))
        #expect(viewModel.state == expected)
        #expect(viewModel.canSave == true)
    }

    @Test("保存すると、選んだ担当者の割合で手伝った人を書き込み、保存できたことを返す")
    func saveWritesHelpers() async {
        // Arrange

        let written = TestBox<[[HouseworkExecutorShare]]>(value: [])
        var outcomes: [HouseworkAddHelperViewModel.Outcome] = []
        let viewModel = makeViewModel(
            commandClient: .init(addHelpers: { _, shares, _ in
                written.value.append(shares)
                return []
            }),
            onFinish: { outcomes.append($0) }
        )
        viewModel.send(.memberToggled(userId: "partner"))

        // Act

        viewModel.send(.saveTapped)
        await tasks.waitUntilIdle()

        // Assert

        let expectedWritten: [[HouseworkExecutorShare]] = [[
            .init(userId: "own", percentage: 50),
            .init(userId: "partner", percentage: 50),
        ]]
        #expect(written.value == expectedWritten)
        #expect(outcomes == [.saved])
    }

    @Test("保存している途中にもう一度保存を押しても、書き込みは1回だけにする")
    func saveTappedTwiceWritesOnce() async {
        // Arrange

        let written = TestBox<[[HouseworkExecutorShare]]>(value: [])
        let viewModel = makeViewModel(commandClient: .init(addHelpers: { _, shares, _ in
            written.value.append(shares)
            return []
        }))
        viewModel.send(.memberToggled(userId: "partner"))
        viewModel.send(.saveTapped)

        // Act

        viewModel.send(.saveTapped)
        await tasks.waitUntilIdle()

        // Assert

        let expected: [[HouseworkExecutorShare]] = [[
            .init(userId: "own", percentage: 50),
            .init(userId: "partner", percentage: 50),
        ]]
        #expect(written.value == expected)
    }

    @Test("担当者が変わっていなければ、保存を押しても書き込まない")
    func saveTappedWithoutChangeDoesNotWrite() async {
        // Arrange

        let written = TestBox<[[HouseworkExecutorShare]]>(value: [])
        let viewModel = makeViewModel(commandClient: .init(addHelpers: { _, shares, _ in
            written.value.append(shares)
            return []
        }))

        // Act

        viewModel.send(.saveTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(written.value == [])
    }

    @Test("保存に失敗したら、選んだ担当者を残してエラーを出し、閉じない")
    func saveFailed() async {
        // Arrange

        var outcomes: [HouseworkAddHelperViewModel.Outcome] = []
        let viewModel = makeViewModel(
            commandClient: .init(addHelpers: { _, _, _ in throw DomainError.houseworkChangedByOther }),
            onFinish: { outcomes.append($0) }
        )
        viewModel.send(.memberToggled(userId: "partner"))

        // Act

        viewModel.send(.saveTapped)
        await tasks.waitUntilIdle()

        // Assert

        let expected = HouseworkAddHelperViewModel.State(
            allocation: .init(
                memberIds: ["own", "partner"],
                selectedIds: ["own", "partner"],
                basePoint: 10,
                lockedIds: ["own"]
            ),
            error: .houseworkChangedByOther
        )
        #expect(viewModel.state == expected)
        #expect(outcomes == [])
    }

    @Test("閉じるボタンを押すと、保存せずに閉じたことを返す")
    func closeTapped() {
        // Arrange

        var outcomes: [HouseworkAddHelperViewModel.Outcome] = []
        let viewModel = makeViewModel(onFinish: { outcomes.append($0) })

        // Act

        viewModel.send(.closeTapped)

        // Assert

        #expect(outcomes == [.cancelled])
    }

    @Test("保存している途中は、閉じるボタンと担当者の変更を受け付けない", arguments: [
        HouseworkAddHelperViewModel.Action.closeTapped,
        .memberToggled(userId: "partner"),
    ])
    func ignoresWhileSaving(action: HouseworkAddHelperViewModel.Action) {
        // Arrange

        var outcomes: [HouseworkAddHelperViewModel.Outcome] = []
        let viewModel = makeViewModel(onFinish: { outcomes.append($0) })
        viewModel.send(.memberToggled(userId: "partner"))
        viewModel.send(.saveTapped)

        // Act

        viewModel.send(action)

        // Assert

        let expected = HouseworkAddHelperViewModel.State(
            allocation: .init(
                memberIds: ["own", "partner"],
                selectedIds: ["own", "partner"],
                basePoint: 10,
                lockedIds: ["own"]
            ),
            isSaving: true
        )
        #expect(viewModel.state == expected)
        #expect(outcomes == [])
    }

    @Test("親が閉じた後に保存が終わっても、結果を返さない")
    func ignoresResultAfterClose() async {
        // Arrange

        var outcomes: [HouseworkAddHelperViewModel.Outcome] = []
        let viewModel = makeViewModel(onFinish: { outcomes.append($0) })
        viewModel.send(.memberToggled(userId: "partner"))
        viewModel.send(.saveTapped)

        // Act

        viewModel.close()
        await tasks.waitUntilIdle()

        // Assert

        #expect(outcomes == [])
    }

    // MARK: - Helper

    private let tasks = TaskTracker()

    private func makeViewModel(
        commandClient: HouseworkCommandClient = .init(),
        onFinish: @escaping @MainActor (HouseworkAddHelperViewModel.Outcome) -> Void = { _ in }
    ) -> HouseworkAddHelperViewModel {
        HouseworkAddHelperViewModel(
            item: item,
            step: .board,
            members: members,
            account: account,
            houseworkListStore: HouseworkListStore(houseworkCommandClient: commandClient),
            tasks: tasks,
            onFinish: onFinish
        )
    }

}
