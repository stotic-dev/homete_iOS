//
//  ProfileImageViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct ProfileImageViewModelTest {

    private let previousPath = "Account/own/ProfileImages/previous.jpg"
    private let newPath = "Account/own/ProfileImages/new.jpg"
    private let tasks = TaskTracker()

    @Test("写真を選ぶと、保存している間は保存中にし、保存できたら自分のプロフィール画像を新しい画像に差し替える")
    func saveSucceeded() async {
        // Arrange

        let accountStore = makeAccountStore()
        let viewModel = makeViewModel(accountStore: accountStore)

        // Act

        viewModel.send(.imagePicked(.init { Data([0xFF]) }))
        let savingState = viewModel.state
        await tasks.waitUntilIdle()

        // Assert

        let actual = Outcome(
            savingState: savingState,
            state: viewModel.state,
            profileImageStoragePath: accountStore.account?.profileImageStoragePath
        )
        #expect(actual == Outcome(
            savingState: .init(isSaving: true),
            state: .init(),
            profileImageStoragePath: newPath
        ))
    }

    @Test("選んだ写真を読み込めなかったら、読めない失敗を出し、前の画像を残す")
    func loadFailed() async {
        // Arrange

        let accountStore = makeAccountStore()
        let viewModel = makeViewModel(accountStore: accountStore)

        // Act

        viewModel.send(.imagePicked(.init { throw CancellationError() }))
        await tasks.waitUntilIdle()

        // Assert

        let actual = Outcome(
            savingState: nil,
            state: viewModel.state,
            profileImageStoragePath: accountStore.account?.profileImageStoragePath
        )
        #expect(actual == Outcome(
            savingState: nil,
            state: .init(error: .unreadable),
            profileImageStoragePath: previousPath
        ))
    }

    @Test("保存に失敗したら、保存できない失敗を出し、前の画像を残す")
    func saveFailed() async {
        // Arrange

        let accountStore = makeAccountStore()
        let viewModel = makeViewModel(
            accountStore: accountStore,
            imageClient: .init(upload: { _, _ in throw DomainError.noNetwork })
        )

        // Act

        viewModel.send(.imagePicked(.init { Data([0xFF]) }))
        await tasks.waitUntilIdle()

        // Assert

        let actual = Outcome(
            savingState: nil,
            state: viewModel.state,
            profileImageStoragePath: accountStore.account?.profileImageStoragePath
        )
        #expect(actual == Outcome(
            savingState: nil,
            state: .init(error: .saveFailed),
            profileImageStoragePath: previousPath
        ))
    }

    @Test("保存している間に選んだ写真は受け付けない")
    func ignorePickWhileSaving() async {
        // Arrange

        let uploadCount = TestBox(value: 0)
        let viewModel = makeViewModel(
            accountStore: makeAccountStore(),
            imageClient: .init(upload: { _, _ in uploadCount.value += 1 })
        )
        viewModel.send(.imagePicked(.init { Data([0xFF]) }))

        // Act

        viewModel.send(.imagePicked(.init { Data([0xFF]) }))
        await tasks.waitUntilIdle()

        // Assert

        #expect(uploadCount.value == 1)
    }

    @Test("エラーの表示を閉じると、エラーを消す")
    func dismissError() async {
        // Arrange

        let viewModel = makeViewModel(accountStore: makeAccountStore())
        viewModel.send(.imagePicked(.init { throw CancellationError() }))
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.errorDismissed)

        // Assert

        #expect(viewModel.state == .init())
    }

}

private extension ProfileImageViewModelTest {

    struct Outcome: Equatable {

        let savingState: ProfileImageViewModel.State?
        let state: ProfileImageViewModel.State
        let profileImageStoragePath: String?

    }

    func makeAccountStore() -> AccountStore {
        AccountStore(account: .init(
            id: "own",
            userName: "たいち",
            cohabitantId: nil,
            profileImageStoragePath: previousPath
        ))
    }

    func makeViewModel(
        accountStore: AccountStore,
        imageClient: HouseworkImageClient = .init()
    ) -> ProfileImageViewModel {
        ProfileImageViewModel(
            accountStore: accountStore,
            useCase: .init(
                accountInfoClient: .init(),
                imageClient: imageClient,
                imageIdGenerator: { "new" }
            ),
            tasks: tasks
        )
    }

}
