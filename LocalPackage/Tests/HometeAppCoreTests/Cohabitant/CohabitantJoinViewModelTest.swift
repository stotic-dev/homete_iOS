//
//  CohabitantJoinViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct CohabitantJoinViewModelTest {

    private let tasks = TaskTracker()

    // MARK: - appear

    @Test("招待の概要を取得できた場合、招待者名を持った確認状態になる")
    func appear_success() async {
        // Arrange
        let expectedSummary = CohabitantInvitationSummary(
            inviterName: "たろう",
            expiresAt: Date(timeIntervalSince1970: 100)
        )
        let sut = makeViewModel(
            token: "test-token",
            cohabitantInvitationClient: .init(fetch: { token in
                #expect(token == "test-token")
                return expectedSummary
            })
        )

        // Act
        await sut.appear()

        // Assert
        #expect(sut.state == .confirming(expectedSummary))
    }

    @Test(
        "招待の概要の取得に失敗した場合、参加ボタンを押す前にエラーに応じた失敗状態になる",
        arguments: [
            (CohabitantInvitationError.notFound, CohabitantJoinFailure.invalidLink),
            (CohabitantInvitationError.expired, CohabitantJoinFailure.expired),
        ]
    )
    func appear_failure(error: CohabitantInvitationError, expected: CohabitantJoinFailure) async {
        // Arrange
        let sut = makeViewModel(
            token: "test-token",
            cohabitantInvitationClient: .init(fetch: { _ in throw error })
        )

        // Act
        await sut.appear()

        // Assert
        #expect(sut.state == .failed(expected))
    }

    @Test("招待以外のエラーで取得に失敗した場合、原因不明の失敗状態になる")
    func appear_unknownError() async {
        // Arrange
        let sut = makeViewModel(
            token: "test-token",
            cohabitantInvitationClient: .init(fetch: { _ in throw DomainError.noNetwork })
        )

        // Act
        await sut.appear()

        // Assert
        #expect(sut.state == .failed(.unknown))
    }

    @Test("取得済みの場合は再度取得しない")
    func appear_onlyOnce() async {
        // Arrange
        let fetchCount = TestBox(value: 0)
        let sut = makeViewModel(
            token: "test-token",
            cohabitantInvitationClient: .init(fetch: { _ in
                fetchCount.value += 1
                return .preview
            })
        )
        await sut.appear()

        // Act
        await sut.appear()

        // Assert
        #expect(fetchCount.value == 1)
        #expect(sut.state == .confirming(.preview))
    }

    // MARK: - join

    @Test("参加に成功した場合、完了状態になりアカウントのグループIDが同期される")
    func joinTapped_success() async {
        // Arrange
        let initialAccount = Account(id: "testId", userName: "testUser", cohabitantId: nil)
        let expectedAccount = Account(
            id: "testId",
            userName: "testUser",
            cohabitantId: "joinedCohabitantId"
        )
        let accountStore = AccountStore(account: initialAccount)
        let sut = makeViewModel(
            token: "test-token",
            cohabitantInvitationClient: .init(join: { token in
                #expect(token == "test-token")
                return .init(cohabitantId: "joinedCohabitantId", isNewMember: true)
            }),
            accountStore: accountStore
        )
        await sut.appear()

        // Act
        sut.send(.joinTapped)
        await tasks.waitUntilIdle()

        // Assert
        #expect(sut.state == .completed)
        #expect(accountStore.account == expectedAccount)
    }

    @Test("すでに参加済みのグループだった場合、参加済み状態になりアカウントのグループIDが同期される")
    func joinTapped_alreadyMember() async {
        // Arrange
        let initialAccount = Account(id: "testId", userName: "testUser", cohabitantId: nil)
        let expectedAccount = Account(
            id: "testId",
            userName: "testUser",
            cohabitantId: "joinedCohabitantId"
        )
        let accountStore = AccountStore(account: initialAccount)
        let sut = makeViewModel(
            token: "test-token",
            cohabitantInvitationClient: .init(join: { _ in
                .init(cohabitantId: "joinedCohabitantId", isNewMember: false)
            }),
            accountStore: accountStore
        )
        await sut.appear()

        // Act
        sut.send(.joinTapped)
        await tasks.waitUntilIdle()

        // Assert
        #expect(sut.state == .alreadyMember)
        #expect(accountStore.account == expectedAccount)
    }

    @Test(
        "参加に失敗した場合、エラーに応じた失敗状態になる",
        arguments: [
            (CohabitantInvitationError.notFound, CohabitantJoinFailure.invalidLink),
            (CohabitantInvitationError.expired, CohabitantJoinFailure.expired),
            (CohabitantInvitationError.alreadyJoined, CohabitantJoinFailure.alreadyJoined),
        ]
    )
    func joinTapped_failure(error: CohabitantInvitationError, expected: CohabitantJoinFailure) async {
        // Arrange
        let sut = makeViewModel(
            token: "test-token",
            cohabitantInvitationClient: .init(join: { _ in throw error })
        )
        await sut.appear()

        // Act
        sut.send(.joinTapped)
        await tasks.waitUntilIdle()

        // Assert
        #expect(sut.state == .failed(expected))
    }

    @Test("招待以外のエラーで失敗した場合、原因不明の失敗状態になる")
    func joinTapped_unknownError() async {
        // Arrange
        let sut = makeViewModel(
            token: "test-token",
            cohabitantInvitationClient: .init(join: { _ in throw DomainError.noNetwork })
        )
        await sut.appear()

        // Act
        sut.send(.joinTapped)
        await tasks.waitUntilIdle()

        // Assert
        #expect(sut.state == .failed(.unknown))
    }

    @Test("オフラインと分かって参加の関数を呼ばなかった場合、オフラインの失敗状態になる")
    func joinTapped_offline() async {
        // Arrange
        let sut = makeViewModel(
            token: "test-token",
            cohabitantInvitationClient: .init(join: { _ in throw DomainError.offline })
        )
        await sut.appear()

        // Act
        sut.send(.joinTapped)
        await tasks.waitUntilIdle()

        // Assert
        #expect(sut.state == .failed(.offline))
    }

    @Test("参加に失敗した場合、アカウントのグループIDは更新されない")
    func joinTapped_failure_doesNotUpdateAccount() async {
        // Arrange
        let initialAccount = Account(id: "testId", userName: "testUser", cohabitantId: nil)
        let accountStore = AccountStore(account: initialAccount)
        let sut = makeViewModel(
            token: "test-token",
            cohabitantInvitationClient: .init(join: { _ in throw CohabitantInvitationError.expired }),
            accountStore: accountStore
        )
        await sut.appear()

        // Act
        sut.send(.joinTapped)
        await tasks.waitUntilIdle()

        // Assert
        #expect(accountStore.account == initialAccount)
    }

    @Test("招待の概要を取得できていない場合は参加しない")
    func joinTapped_beforeLoaded() async {
        // Arrange
        let sut = makeViewModel(
            token: "test-token",
            cohabitantInvitationClient: .init(join: { _ in
                Issue.record("取得前に参加処理が呼ばれた")
                return .init(cohabitantId: "joinedCohabitantId", isNewMember: true)
            })
        )

        // Act
        sut.send(.joinTapped)
        await tasks.waitUntilIdle()

        // Assert
        #expect(sut.state == .loading)
    }

    // MARK: - closeTapped

    @Test("閉じるボタンを押すと、画面を出している親へ1回だけ伝える")
    func closeTapped_notifiesOnce() {
        // Arrange
        let closeCount = TestBox(value: 0)
        let sut = makeViewModel(token: "test-token", onClose: { closeCount.value += 1 })
        sut.send(.closeTapped)

        // Act
        sut.send(.closeTapped)

        // Assert
        #expect(closeCount.value == 1)
        #expect(sut.isClosed)
    }

}

private extension CohabitantJoinViewModelTest {

    func makeViewModel(
        token: String,
        cohabitantInvitationClient: CohabitantInvitationClient = .previewValue,
        accountStore: AccountStore = .init(),
        onClose: @escaping @MainActor () -> Void = {}
    ) -> CohabitantJoinViewModel {
        CohabitantJoinViewModel(
            token: token,
            cohabitantInvitationClient: cohabitantInvitationClient,
            analyticsClient: .previewValue,
            accountStore: accountStore,
            tasks: tasks,
            onClose: onClose
        )
    }

}
