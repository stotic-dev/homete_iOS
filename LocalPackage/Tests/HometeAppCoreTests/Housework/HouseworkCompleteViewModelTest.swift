//
//  HouseworkCompleteViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct HouseworkCompleteViewModelTest {

    private let account = Account(id: "own", userName: "たいち", cohabitantId: "cohabitant")
    private let members = CohabitantMemberList(
        value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
        ownId: "own"
    )
    private let item = HouseworkBoardItem.makeForPreview(id: "laundry", title: "洗濯", point: 10)

    @Test("開いた直後は、自分だけを担当者に選び、頑張り度はふつうにする")
    func initialState() {
        // Act

        let viewModel = makeViewModel()

        // Assert

        let expected = HouseworkCompleteViewModel.State(allocation: .init(
            memberIds: ["own", "partner"],
            selectedIds: ["own"],
            basePoint: 10
        ))
        #expect(viewModel.state == expected)
    }

    @Test("同居人にお願いした家事は、お願いされた人を担当者に選んで開く")
    func initialStateForRequestedItem() {
        // Arrange

        let requested = HouseworkBoardItem.makeForPreview(
            id: "laundry",
            point: 10,
            request: .init(
                requesteeId: "partner",
                requesterId: "own",
                requestedAt: .previewDate(year: 2026, month: 1, day: 1)
            )
        )

        // Act

        let viewModel = makeViewModel(item: requested)

        // Assert

        let expected = HouseworkCompleteViewModel.State(allocation: .init(
            memberIds: ["own", "partner"],
            selectedIds: ["partner"],
            basePoint: 10
        ))
        #expect(viewModel.state == expected)
    }

    @Test("お願いされた人がグループにいなければ、自分を担当者に選んで開く")
    func initialStateForRequestedItemWithLeftMember() {
        // Arrange

        let requested = HouseworkBoardItem.makeForPreview(
            id: "laundry",
            point: 10,
            request: .init(
                requesteeId: "left",
                requesterId: "own",
                requestedAt: .previewDate(year: 2026, month: 1, day: 1)
            )
        )

        // Act

        let viewModel = makeViewModel(item: requested)

        // Assert

        let expected = HouseworkCompleteViewModel.State(allocation: .init(
            memberIds: ["own", "partner"],
            selectedIds: ["own"],
            basePoint: 10
        ))
        #expect(viewModel.state == expected)
    }

    @Test("メンバーの読み込み前に開いたら、自分のアカウントの名前とプロフィール画像で自分だけを選べるようにする")
    func selectableMembers_beforeMembersLoaded() {
        // Arrange

        let account = Account(
            id: "own",
            userName: "たいち",
            cohabitantId: "cohabitant",
            profileImageStoragePath: "Account/own/ProfileImages/own.jpg"
        )

        // Act

        let viewModel = makeViewModel(account: account, members: CohabitantMemberList(value: [], ownId: "own"))

        // Assert

        let expected: [CohabitantMember] = [
            .init(id: "own", userName: "たいち", profileImageStoragePath: "Account/own/ProfileImages/own.jpg"),
        ]
        #expect(viewModel.selectableMembers == expected)
    }

    @Test("完了にできたら、サーバーが担当者に配ったポイントの合計でほめる演出に切り替える")
    func completeSucceeded() async {
        // Arrange

        // 「がんばった」は1.2倍なので、サーバーは10ptを12ptにして配る
        let viewModel = makeViewModel(commandClient: .init(complete: { commands, _ in
            commands.map { .init(houseworkId: $0.item.id, executors: [.solo(userId: "own", point: 12)]) }
        }))
        viewModel.send(.effortSelected(.hard))

        // Act

        viewModel.send(.completeTapped)
        await tasks.waitUntilIdle()

        // Assert

        let expected = HouseworkCompleteViewModel.State(
            allocation: .init(memberIds: ["own", "partner"], selectedIds: ["own"], basePoint: 10, effort: .hard),
            completedPoint: 12
        )
        #expect(viewModel.state == expected)
    }

    @Test("完了を押すと、応答を待たずに、配るポイントの合計でほめる演出に切り替える")
    func completeTappedPraisesBeforeResponse() async {
        // Arrange

        let response = AsyncStream<Void>.makeStream()
        let viewModel = makeViewModel(commandClient: .init(complete: { commands, _ in
            for await _ in response.stream {
                break
            }
            return commands.map { .init(houseworkId: $0.item.id, executors: [.solo(userId: "own", point: 12)]) }
        }))
        viewModel.send(.effortSelected(.hard))

        // Act

        viewModel.send(.completeTapped)

        // Assert

        // 「がんばった」は1.2倍なので、10ptを12ptにして配る
        let expected = HouseworkCompleteViewModel.State(
            allocation: .init(memberIds: ["own", "partner"], selectedIds: ["own"], basePoint: 10, effort: .hard),
            isCompleting: true,
            completedPoint: 12
        )
        #expect(viewModel.state == expected)
        response.continuation.yield()
        await tasks.waitUntilIdle()
    }

    @Test("応答の前にほめる演出を見せ終わったら、閉じずに待ち、成功の応答が来てから完了として親へ伝える")
    func praiseFinishedBeforeResponse_finishesAfterSuccess() async {
        // Arrange

        let response = AsyncStream<Void>.makeStream()
        var outcomes: [HouseworkCompleteViewModel.Outcome] = []
        let viewModel = makeViewModel(
            commandClient: .init(complete: { commands, _ in
                for await _ in response.stream {
                    break
                }
                return commands.map { .init(houseworkId: $0.item.id, executors: [.solo(userId: "own", point: 10)]) }
            }),
            onFinish: { outcomes.append($0) }
        )
        viewModel.send(.completeTapped)
        viewModel.send(.praiseFinished)
        let outcomesBeforeResponse = outcomes

        // Act

        response.continuation.yield()
        await tasks.waitUntilIdle()

        // Assert

        #expect(PraiseResult(outcomesBeforeResponse: outcomesBeforeResponse, outcomes: outcomes, state: viewModel.state)
            == .init(
                outcomesBeforeResponse: [],
                outcomes: [.completed],
                state: .init(
                    allocation: .init(memberIds: ["own", "partner"], selectedIds: ["own"], basePoint: 10),
                    completedPoint: 10,
                    hasFinishedPraise: true
                )
            ))
    }

    @Test("ほめる演出を見せ終わった後に失敗の応答が来たら、閉じずに演出をやめて入力に戻し、失敗を出す")
    func praiseFinishedBeforeResponse_revertsOnFailure() async {
        // Arrange

        let response = AsyncStream<Void>.makeStream()
        var outcomes: [HouseworkCompleteViewModel.Outcome] = []
        let viewModel = makeViewModel(
            commandClient: .init(complete: { _, _ in
                for await _ in response.stream {
                    break
                }
                throw DomainError.noNetwork
            }),
            onFinish: { outcomes.append($0) }
        )
        viewModel.send(.completeTapped)
        viewModel.send(.praiseFinished)

        // Act

        response.continuation.yield()
        await tasks.waitUntilIdle()

        // Assert

        #expect(PraiseResult(outcomesBeforeResponse: [], outcomes: outcomes, state: viewModel.state)
            == .init(
                outcomesBeforeResponse: [],
                outcomes: [],
                state: .init(
                    allocation: .init(memberIds: ["own", "partner"], selectedIds: ["own"], basePoint: 10),
                    error: .noNetwork
                )
            ))
    }

    @Test("完了にすると、選んだ担当者・頑張り度で家事を完了として書き込む")
    func completeWritesItem() async {
        // Arrange

        let written = TestBox<[[HouseworkCompletionCommand]]>(value: [])
        let viewModel = makeViewModel(commandClient: .init(complete: { commands, _ in
            written.value.append(commands)
            return []
        }))
        viewModel.send(.effortSelected(.hard))

        // Act

        viewModel.send(.completeTapped)
        await tasks.waitUntilIdle()

        // Assert

        let expected: [[HouseworkCompletionCommand]] = [[
            .init(
                item: item.originalItem,
                isRegistered: true,
                executors: [.init(userId: "own", percentage: 100)],
                effort: .hard
            ),
        ]]
        #expect(written.value == expected)
    }

    @Test("完了にしている途中にもう一度完了を押しても、書き込みは1回だけにする")
    func completeTappedTwiceWritesOnce() async {
        // Arrange

        let written = TestBox<[[HouseworkCompletionCommand]]>(value: [])
        let viewModel = makeViewModel(commandClient: .init(complete: { commands, _ in
            written.value.append(commands)
            return []
        }))
        viewModel.send(.completeTapped)

        // Act

        viewModel.send(.completeTapped)
        await tasks.waitUntilIdle()

        // Assert

        let expected: [[HouseworkCompletionCommand]] = [[
            .init(
                item: item.originalItem,
                isRegistered: true,
                executors: [.init(userId: "own", percentage: 100)],
                effort: .normal
            ),
        ]]
        #expect(written.value == expected)
    }

    @Test("完了にした後は、頑張り度・担当者の変更を受け付けない", arguments: [
        HouseworkCompleteViewModel.Action.effortSelected(.veryHard),
        .memberToggled(userId: "partner"),
    ])
    func ignoresEditAfterCompletion(action: HouseworkCompleteViewModel.Action) async {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.completeTapped)
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(action)

        // Assert

        let expected = HouseworkCompleteViewModel.State(
            allocation: .init(memberIds: ["own", "partner"], selectedIds: ["own"], basePoint: 10),
            completedPoint: 10
        )
        #expect(viewModel.state == expected)
    }

    @Test("完了にできなかったら、入力を残したまま失敗を出す")
    func completeFailed() async {
        // Arrange

        let viewModel = makeViewModel(commandClient: .init(complete: { _, _ in
            throw DomainError.noNetwork
        }))

        // Act

        viewModel.send(.completeTapped)
        await tasks.waitUntilIdle()

        // Assert

        let expected = HouseworkCompleteViewModel.State(
            allocation: .init(memberIds: ["own", "partner"], selectedIds: ["own"], basePoint: 10),
            error: .noNetwork
        )
        #expect(viewModel.state == expected)
    }

    @Test("グループに入っていないアカウントでは、書き込まずに失敗を出す")
    func completeWithoutCohabitant() async {
        // Arrange

        let viewModel = makeViewModel(
            account: .init(id: "own", userName: "たいち", cohabitantId: nil),
            commandClient: .init(complete: { _, _ in
                Issue.record("書き込んではいけない")
                return []
            })
        )

        // Act

        viewModel.send(.completeTapped)
        await tasks.waitUntilIdle()

        // Assert

        let expected = HouseworkCompleteViewModel.State(
            allocation: .init(memberIds: ["own", "partner"], selectedIds: ["own"], basePoint: 10),
            error: .other
        )
        #expect(viewModel.state == expected)
    }

    @Test("完了にしている途中は、閉じる操作を受け付けない")
    func ignoresCloseWhileCompleting() async {
        // Arrange

        var outcomes: [HouseworkCompleteViewModel.Outcome] = []
        let viewModel = makeViewModel(onFinish: { outcomes.append($0) })
        viewModel.send(.completeTapped)

        // Act

        viewModel.send(.closeTapped)

        // Assert

        let expected = HouseworkCompleteViewModel.State(
            allocation: .init(memberIds: ["own", "partner"], selectedIds: ["own"], basePoint: 10),
            isCompleting: true,
            completedPoint: 10
        )
        #expect(viewModel.state == expected)
        #expect(outcomes.isEmpty)
        await tasks.waitUntilIdle()
    }

    @Test("閉じたあとに届いた完了の結果は反映しない")
    func ignoresResultAfterClose() async {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.completeTapped)

        // Act

        viewModel.close()
        await tasks.waitUntilIdle()

        // Assert

        let expected = HouseworkCompleteViewModel.State(
            allocation: .init(memberIds: ["own", "partner"], selectedIds: ["own"], basePoint: 10),
            isCompleting: true,
            completedPoint: 10
        )
        #expect(viewModel.state == expected)
    }

    @Test(
        "ほめる演出を見せ終わる・完了の後に閉じると完了、完了の前に閉じるとキャンセルとして親へ伝える",
        arguments: [
            (
                completes: true,
                action: HouseworkCompleteViewModel.Action.praiseFinished,
                expected: [HouseworkCompleteViewModel.Outcome.completed]
            ),
            (completes: true, action: .closeTapped, expected: [.completed]),
            (completes: false, action: .closeTapped, expected: [.cancelled]),
            (completes: false, action: .praiseFinished, expected: []),
        ]
    )
    func outcome(
        completes: Bool,
        action: HouseworkCompleteViewModel.Action,
        expected: [HouseworkCompleteViewModel.Outcome]
    ) async {
        // Arrange

        var outcomes: [HouseworkCompleteViewModel.Outcome] = []
        let viewModel = makeViewModel(onFinish: { outcomes.append($0) })
        if completes {
            viewModel.send(.completeTapped)
            await tasks.waitUntilIdle()
        }

        // Act

        viewModel.send(action)

        // Assert

        #expect(outcomes == expected)
    }

    // MARK: - Helper

    private let tasks = TaskTracker()

    private func makeViewModel(
        item: HouseworkBoardItem? = nil,
        account: Account? = nil,
        members: CohabitantMemberList? = nil,
        commandClient: HouseworkCommandClient = .init(complete: { commands, _ in
            // サーバーと同じく、自分だけの担当者に「ふつう」の10ptを配って返す
            commands.map { .init(houseworkId: $0.item.id, executors: [.solo(userId: "own", point: 10)]) }
        }),
        onFinish: @escaping @MainActor (HouseworkCompleteViewModel.Outcome) -> Void = { _ in }
    ) -> HouseworkCompleteViewModel {
        HouseworkCompleteViewModel(
            item: item ?? self.item,
            step: .dashboard,
            members: members ?? self.members,
            account: account ?? self.account,
            houseworkListStore: HouseworkListStore(houseworkCommandClient: commandClient),
            tasks: tasks,
            onFinish: onFinish
        )
    }

}

private struct PraiseResult: Equatable {

    let outcomesBeforeResponse: [HouseworkCompleteViewModel.Outcome]
    let outcomes: [HouseworkCompleteViewModel.Outcome]
    let state: HouseworkCompleteViewModel.State

}
