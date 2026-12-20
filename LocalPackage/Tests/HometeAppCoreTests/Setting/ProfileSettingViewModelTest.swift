//
//  ProfileSettingViewModelTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeAppCore
import HometeDomain
import Testing

@MainActor
struct ProfileSettingViewModelTest {

    private let previousPath = "Account/own/ProfileImages/previous.jpg"
    private let newPath = "Account/own/ProfileImages/new.jpg"
    private let tasks = TaskTracker()

    // MARK: - ユーザー名

    @Test("開いた時点では、保存済みのユーザー名を入力欄に出し、変わっていないので保存できない")
    func initialState() {
        // Arrange

        let viewModel = makeViewModel(accountStore: makeAccountStore())

        // Act

        let actual = Availability(viewModel.state)

        // Assert

        #expect(actual == Availability(
            state: .init(userName: .init(value: "たいち"), savedUserName: "たいち"),
            canSaveUserName: false,
            canPickImage: true
        ))
    }

    @Test(
        "ユーザー名は、アカウント登録と同じ規則を満たし、保存済みの名前から変わっているときだけ保存できる",
        arguments: [
            ("はなこ", true),
            ("たいち", false),
            ("", false),
            // アカウント登録と同じく10文字まで
            ("あいうえおかきくけこ", true),
            ("あいうえおかきくけこさ", false),
        ]
    )
    func canSaveUserName(input: String, expected: Bool) {
        // Arrange

        let viewModel = makeViewModel(accountStore: makeAccountStore())

        // Act

        viewModel.send(.userNameChanged(input))

        // Assert

        #expect(viewModel.state.canSaveUserName == expected)
    }

    @Test("ユーザー名を保存すると、保存している間は何も保存させず、保存できたら自分のアカウントの名前を変える")
    func saveUserNameSucceeded() async {
        // Arrange

        let accountStore = makeAccountStore()
        let viewModel = makeViewModel(accountStore: accountStore)
        viewModel.send(.userNameChanged("はなこ"))

        // Act

        viewModel.send(.saveUserNameTapped)
        let savingAvailability = Availability(viewModel.state)
        await tasks.waitUntilIdle()

        // Assert

        let actual = Outcome(
            savingAvailability: savingAvailability,
            state: viewModel.state,
            account: accountStore.account
        )
        #expect(actual == Outcome(
            savingAvailability: .init(
                state: .init(userName: .init(value: "はなこ"), savedUserName: "たいち", saving: .userName),
                canSaveUserName: false,
                canPickImage: false
            ),
            state: .init(userName: .init(value: "はなこ"), savedUserName: "はなこ"),
            account: makeAccount(userName: "はなこ")
        ))
    }

    @Test("ユーザー名を保存できなかったら、保存できない失敗を出し、前の名前を残す。入力はそのまま残し、もう一度保存できる")
    func saveUserNameFailed() async {
        // Arrange

        let accountStore = makeAccountStore(
            accountInfoClient: .init(updateUserName: { _, _ in throw DomainError.noNetwork })
        )
        let viewModel = makeViewModel(accountStore: accountStore)
        viewModel.send(.userNameChanged("はなこ"))

        // Act

        viewModel.send(.saveUserNameTapped)
        await tasks.waitUntilIdle()

        // Assert

        let actual = Outcome(savingAvailability: nil, state: viewModel.state, account: accountStore.account)
        #expect(actual == Outcome(
            savingAvailability: nil,
            state: .init(userName: .init(value: "はなこ"), savedUserName: "たいち", error: .userNameSaveFailed),
            account: makeAccount()
        ))
        #expect(viewModel.state.canSaveUserName)
    }

    @Test("保存できないユーザー名で保存を送っても、書き込まない")
    func ignoreSaveUserNameWhenInvalid() async {
        // Arrange

        let writeCount = TestBox(value: 0)
        let viewModel = makeViewModel(accountStore: makeAccountStore(
            accountInfoClient: .init(updateUserName: { _, _ in writeCount.value += 1 })
        ))
        viewModel.send(.userNameChanged(""))

        // Act

        viewModel.send(.saveUserNameTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect(writeCount.value == 0)
    }

    // MARK: - プロフィール画像

    @Test("写真を選ぶと、保存している間は何も保存させず、保存できたら自分のプロフィール画像を新しい画像に差し替える")
    func saveImageSucceeded() async {
        // Arrange

        let accountStore = makeAccountStore()
        let viewModel = makeViewModel(accountStore: accountStore)
        viewModel.send(.userNameChanged("はなこ"))

        // Act

        viewModel.send(.imagePicked(.init { Data([0xFF]) }))
        let savingAvailability = Availability(viewModel.state)
        await tasks.waitUntilIdle()

        // Assert

        let actual = Outcome(
            savingAvailability: savingAvailability,
            state: viewModel.state,
            account: accountStore.account
        )
        #expect(actual == Outcome(
            savingAvailability: .init(
                state: .init(userName: .init(value: "はなこ"), savedUserName: "たいち", saving: .image),
                canSaveUserName: false,
                canPickImage: false
            ),
            state: .init(userName: .init(value: "はなこ"), savedUserName: "たいち"),
            account: makeAccount(profileImageStoragePath: newPath)
        ))
    }

    @Test("選んだ写真を読み込めなかったら、読めない失敗を出し、前の画像を残す")
    func loadImageFailed() async {
        // Arrange

        let accountStore = makeAccountStore()
        let viewModel = makeViewModel(accountStore: accountStore)

        // Act

        viewModel.send(.imagePicked(.init { throw CancellationError() }))
        await tasks.waitUntilIdle()

        // Assert

        let actual = Outcome(savingAvailability: nil, state: viewModel.state, account: accountStore.account)
        #expect(actual == Outcome(
            savingAvailability: nil,
            state: .init(userName: .init(value: "たいち"), savedUserName: "たいち", error: .imageUnreadable),
            account: makeAccount()
        ))
    }

    @Test("画像の保存に失敗したら、保存できない失敗を出し、前の画像を残す")
    func saveImageFailed() async {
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

        let actual = Outcome(savingAvailability: nil, state: viewModel.state, account: accountStore.account)
        #expect(actual == Outcome(
            savingAvailability: nil,
            state: .init(userName: .init(value: "たいち"), savedUserName: "たいち", error: .imageSaveFailed),
            account: makeAccount()
        ))
    }

    @Test("画像を保存している間に選んだ写真・押した保存は受け付けない")
    func ignoreWhileSavingImage() async {
        // Arrange

        let uploadCount = TestBox(value: 0)
        let writeCount = TestBox(value: 0)
        let viewModel = makeViewModel(
            accountStore: makeAccountStore(
                accountInfoClient: .init(updateUserName: { _, _ in writeCount.value += 1 })
            ),
            imageClient: .init(upload: { _, _ in uploadCount.value += 1 })
        )
        viewModel.send(.userNameChanged("はなこ"))
        viewModel.send(.imagePicked(.init { Data([0xFF]) }))

        // Act

        viewModel.send(.imagePicked(.init { Data([0xFF]) }))
        viewModel.send(.saveUserNameTapped)
        await tasks.waitUntilIdle()

        // Assert

        #expect((uploadCount.value, writeCount.value) == (1, 0))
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

        #expect(viewModel.state == .init(userName: .init(value: "たいち"), savedUserName: "たいち"))
    }

}

private extension ProfileSettingViewModelTest {

    /// 状態と、そこから決まる押せる操作
    struct Availability: Equatable {

        let state: ProfileSettingViewModel.State
        let canSaveUserName: Bool
        let canPickImage: Bool

        init(state: ProfileSettingViewModel.State, canSaveUserName: Bool, canPickImage: Bool) {
            self.state = state
            self.canSaveUserName = canSaveUserName
            self.canPickImage = canPickImage
        }

        init(_ state: ProfileSettingViewModel.State) {
            self.init(state: state, canSaveUserName: state.canSaveUserName, canPickImage: state.canPickImage)
        }

    }

    struct Outcome: Equatable {

        let savingAvailability: Availability?
        let state: ProfileSettingViewModel.State
        let account: Account?

    }

    func makeAccount(userName: String = "たいち", profileImageStoragePath: String? = nil) -> Account {
        .init(
            id: "own",
            userName: userName,
            cohabitantId: nil,
            profileImageStoragePath: profileImageStoragePath ?? previousPath
        )
    }

    func makeAccountStore(accountInfoClient: AccountInfoClient = .init()) -> AccountStore {
        AccountStore(accountInfoClient: accountInfoClient, account: makeAccount())
    }

    func makeViewModel(
        accountStore: AccountStore,
        imageClient: HouseworkImageClient = .init()
    ) -> ProfileSettingViewModel {
        ProfileSettingViewModel(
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
