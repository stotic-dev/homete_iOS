//
//  HouseworkBoardItemTest.swift
//  LocalPackage
//
//  Created by Taichi Sato on 2026/05/20.
//

import Foundation
@testable import HometeModel
import Testing

enum HouseworkBoardItemTest {

    struct CanSendThanksCase {}
    struct CanEditThanksCase {}
    struct CanAddHelperCase {}
    struct RequestCandidatesCase {}
    struct PointCase {}

}

extension HouseworkBoardItemTest.CanSendThanksCase {

    @Test("完了済みで担当者が自分以外の場合、ありがとうを伝えられる")
    func canSendThanks_completedByOtherUser_returnsTrue() {
        // Arrange
        let item = HouseworkBoardItem.makeForPreview(
            id: "1",
            state: .completed,
            executorId: "otherUserId"
        )

        // Act
        let result = item.canSendThanks(ownUserId: "ownUserId")

        // Assert
        #expect(result == true)
    }

    @Test(
        "完了していない家事には、ありがとうを伝えられない",
        arguments: [HouseworkState.incomplete, .notTodo]
    )
    func canSendThanks_notCompletedState_returnsFalse(state: HouseworkState) {
        // Arrange
        let item = HouseworkBoardItem.makeForPreview(
            id: "1",
            state: state,
            executorId: "otherUserId"
        )

        // Act
        let result = item.canSendThanks(ownUserId: "ownUserId")

        // Assert
        #expect(result == false)
    }

    @Test(
        "担当者が自分だけの場合、完了済みでもありがとうを伝えられない",
        arguments: HouseworkState.allCases
    )
    func canSendThanks_ownUser_returnsFalse(state: HouseworkState) {
        // Arrange
        let ownUserId = "ownUserId"
        let item = HouseworkBoardItem.makeForPreview(
            id: "1",
            state: state,
            executorId: ownUserId
        )

        // Act
        let result = item.canSendThanks(ownUserId: ownUserId)

        // Assert
        #expect(result == false)
    }

    @Test("自分を含む複数人で担当した家事は、他の担当者へありがとうを伝えられる")
    func canSendThanks_sharedWithOwnUser_returnsTrue() {
        // Arrange
        let item = HouseworkBoardItem.makeForPreview(
            id: "1",
            point: 10,
            state: .completed,
            executors: [
                .init(userId: "ownUserId", percentage: 50, point: 5),
                .init(userId: "otherUserId", percentage: 50, point: 5),
            ]
        )

        // Act
        let result = item.canSendThanks(ownUserId: "ownUserId")

        // Assert
        #expect(result == true)
    }

    @Test("担当者のいない完了済みの家事には、ありがとうを伝えられない")
    func canSendThanks_noExecutor_returnsFalse() {
        // Arrange
        let item = HouseworkBoardItem.makeForPreview(
            id: "1",
            state: .completed
        )

        // Act
        let result = item.canSendThanks(ownUserId: "ownUserId")

        // Assert
        #expect(result == false)
    }

    @Test("自分以外が実施した家事でも、すでにありがとうを送っていれば、もう一度は伝えられない")
    func canSendThanks_alreadySent_returnsFalse() {
        // Arrange
        let item = HouseworkBoardItem.makeForPreview(
            id: "1",
            state: .completed,
            executorId: "otherUserId",
            thanks: ["ownUserId": .init(comment: nil, sentAt: .distantPast)]
        )

        // Act
        let result = item.canSendThanks(ownUserId: "ownUserId")

        // Assert
        #expect(result == false)
    }

    @Test("ほかの人がありがとうを送っていても、自分がまだ送っていなければ伝えられる")
    func canSendThanks_sentByAnotherUser_returnsTrue() {
        // Arrange
        let item = HouseworkBoardItem.makeForPreview(
            id: "1",
            state: .completed,
            executorId: "otherUserId",
            thanks: ["anotherUserId": .init(comment: nil, sentAt: .distantPast)]
        )

        // Act
        let result = item.canSendThanks(ownUserId: "ownUserId")

        // Assert
        #expect(result == true)
    }

}

extension HouseworkBoardItemTest.CanEditThanksCase {

    @Test("自分が送ったありがとうがある場合、コメントを編集できる")
    func canEditThanks_alreadySent_returnsTrue() {
        // Arrange
        let item = HouseworkBoardItem.makeForPreview(
            id: "1",
            state: .completed,
            executorId: "otherUserId",
            thanks: ["ownUserId": .init(comment: nil, sentAt: .distantPast)]
        )

        // Act
        let result = item.canEditThanks(ownUserId: "ownUserId")

        // Assert
        #expect(result == true)
    }

    @Test("自分がまだありがとうを送っていない場合、編集はできない")
    func canEditThanks_notSent_returnsFalse() {
        // Arrange
        let item = HouseworkBoardItem.makeForPreview(
            id: "1",
            state: .completed,
            executorId: "otherUserId",
            thanks: ["anotherUserId": .init(comment: nil, sentAt: .distantPast)]
        )

        // Act
        let result = item.canEditThanks(ownUserId: "ownUserId")

        // Assert
        #expect(result == false)
    }

}

extension HouseworkBoardItemTest.PointCase {

    @Test("表示するポイントは、頑張り度で上乗せした後のポイントになる")
    func earnedPoint_returnsBoostedPoint() {
        // Arrange
        let item = HouseworkBoardItem.makeForPreview(
            id: "1",
            point: 10,
            state: .completed,
            executorId: "ownUserId",
            effort: .veryHard
        )

        // Act
        let result = item.earnedPoint

        // Assert
        #expect(result == 15)
    }

}

// MARK: - CanAddHelperCase

extension HouseworkBoardItemTest.CanAddHelperCase {

    /// 2人の同居人グループ
    static let members = CohabitantMemberList(
        value: [
            .init(id: "ownUserId", userName: "たろう"),
            .init(id: "otherUserId", userName: "はなこ"),
        ],
        ownId: "ownUserId"
    )

    @Test("完了済みで、まだ担当者になっていないメンバーがいれば、手伝った人を足せる")
    func canAddHelper_completedWithUnselectedMember_returnsTrue() {
        // Arrange
        let item = HouseworkBoardItem.makeForPreview(
            id: "1",
            point: 10,
            state: .completed,
            executorId: "ownUserId"
        )

        // Act
        let result = item.canAddHelper(members: Self.members)

        // Assert
        #expect(result == true)
    }

    @Test(
        "完了していない家事には、手伝った人を足せない",
        arguments: [HouseworkState.incomplete, .notTodo]
    )
    func canAddHelper_notCompletedState_returnsFalse(state: HouseworkState) {
        // Arrange
        let item = HouseworkBoardItem.makeForPreview(id: "1", point: 10, state: state)

        // Act
        let result = item.canAddHelper(members: Self.members)

        // Assert
        #expect(result == false)
    }

    @Test("メンバー全員がすでに担当者なら、手伝った人を足せない")
    func canAddHelper_allMembersAreExecutors_returnsFalse() {
        // Arrange
        let item = HouseworkBoardItem.makeForPreview(
            id: "1",
            point: 10,
            state: .completed,
            executors: [
                .init(userId: "ownUserId", percentage: 50, point: 5),
                .init(userId: "otherUserId", percentage: 50, point: 5),
            ]
        )

        // Act
        let result = item.canAddHelper(members: Self.members)

        // Assert
        #expect(result == false)
    }

    @Test("家事のポイントが1ptで人数の上限に達している場合、手伝った人を足せない")
    func canAddHelper_reachedMaxExecutorCount_returnsFalse() {
        // Arrange
        let item = HouseworkBoardItem.makeForPreview(
            id: "1",
            point: 1,
            state: .completed,
            executorId: "ownUserId"
        )

        // Act
        let result = item.canAddHelper(members: Self.members)

        // Assert
        #expect(result == false)
    }

    @Test("メンバー一覧に居ない担当者（アカウントを削除した同居人）がいる家事には、手伝った人を足せない")
    func canAddHelper_executorIsNotMember_returnsFalse() {
        // Arrange
        let item = HouseworkBoardItem.makeForPreview(
            id: "1",
            point: 10,
            state: .completed,
            executorId: "deletedUserId"
        )

        // Act
        let result = item.canAddHelper(members: Self.members)

        // Assert
        #expect(result == false)
    }

}

// MARK: - RequestCandidatesCase

extension HouseworkBoardItemTest.RequestCandidatesCase {

    static let members = CohabitantMemberList(
        value: [
            .init(id: "ownUserId", userName: "たろう"),
            .init(id: "partnerId", userName: "はなこ"),
            .init(id: "childId", userName: "じろう"),
        ],
        ownId: "ownUserId"
    )

    @Test("お願いしていない未完了の家事では、自分以外のメンバーにお願いできる")
    func requestCandidates_incompleteWithoutRequest_returnsOthers() {
        // Arrange
        let item = HouseworkBoardItem.makeForPreview(id: "1", state: .incomplete)

        // Act
        let actual = item.requestCandidates(members: Self.members)

        // Assert
        #expect(actual == [.init(id: "childId", userName: "じろう"), .init(id: "partnerId", userName: "はなこ")])
    }

    @Test("お願い中の家事では、いまお願いされている人をのぞいてお願いし直せる")
    func requestCandidates_requested_excludesCurrentRequestee() {
        // Arrange
        let item = HouseworkBoardItem.makeForPreview(
            id: "1",
            state: .incomplete,
            request: .init(
                requesteeId: "partnerId",
                requesterId: "ownUserId",
                requestedAt: .previewDate(year: 2026, month: 1, day: 1)
            )
        )

        // Act
        let actual = item.requestCandidates(members: Self.members)

        // Assert
        #expect(actual == [.init(id: "childId", userName: "じろう")])
    }

    @Test(
        "未完了でない家事は、お願いできない",
        arguments: [HouseworkState.completed, .notTodo]
    )
    func requestCandidates_notIncomplete_returnsEmpty(state: HouseworkState) {
        // Arrange
        let item = HouseworkBoardItem.makeForPreview(id: "1", state: state)

        // Act
        let actual = item.requestCandidates(members: Self.members)

        // Assert
        #expect(actual.isEmpty)
    }

    @Test("1件だけまとめてお願いするときは、その家事にお願いし直せる人から選ぶ")
    func requestCandidatesForItems_single_excludesCurrentRequestee() {
        // Arrange
        let item = HouseworkBoardItem.makeForPreview(
            id: "1",
            state: .incomplete,
            request: .init(
                requesteeId: "partnerId",
                requesterId: "ownUserId",
                requestedAt: .previewDate(year: 2026, month: 1, day: 1)
            )
        )

        // Act
        let actual = HouseworkBoardItem.requestCandidates(for: [item], members: Self.members)

        // Assert
        #expect(actual == [.init(id: "childId", userName: "じろう")])
    }

    @Test("2人暮らしで、相手にお願い中の家事を1件だけまとめてお願いするときは、選べる人がいない")
    func requestCandidatesForItems_singleInTwoPersonHousehold_returnsEmpty() {
        // Arrange
        let members = CohabitantMemberList(
            value: [.init(id: "ownUserId", userName: "たろう"), .init(id: "partnerId", userName: "はなこ")],
            ownId: "ownUserId"
        )
        let item = HouseworkBoardItem.makeForPreview(
            id: "1",
            state: .incomplete,
            request: .init(
                requesteeId: "partnerId",
                requesterId: "ownUserId",
                requestedAt: .previewDate(year: 2026, month: 1, day: 1)
            )
        )

        // Act
        let actual = HouseworkBoardItem.requestCandidates(for: [item], members: members)

        // Assert
        #expect(actual.isEmpty)
    }

    @Test("複数件をまとめてお願いするときは、お願い中の家事があっても自分以外のメンバー全員から選ぶ")
    func requestCandidatesForItems_multiple_returnsOthers() {
        // Arrange
        let requested = HouseworkBoardItem.makeForPreview(
            id: "1",
            state: .incomplete,
            request: .init(
                requesteeId: "partnerId",
                requesterId: "ownUserId",
                requestedAt: .previewDate(year: 2026, month: 1, day: 1)
            )
        )
        let notRequested = HouseworkBoardItem.makeForPreview(id: "2", state: .incomplete)

        // Act
        let actual = HouseworkBoardItem.requestCandidates(for: [requested, notRequested], members: Self.members)

        // Assert
        #expect(actual == [.init(id: "childId", userName: "じろう"), .init(id: "partnerId", userName: "はなこ")])
    }

}
