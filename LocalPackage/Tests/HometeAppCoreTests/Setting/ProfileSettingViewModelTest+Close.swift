//
//  ProfileSettingViewModelTest+Close.swift
//  LocalPackage
//

@testable import HometeAppCore
import HometeDomain
import Testing

/// シートを閉じる操作と、破棄の確認
extension ProfileSettingViewModelTest {

    @Test("変更が無ければ、閉じるボタンで何も保存せずにシートを閉じる")
    func close() {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.closeTapped)

        // Assert

        #expect(viewModel.state == .init(userName: .init(value: "たいち"), savedUserName: "たいち", isFinished: true))
    }

    @Test(
        "ユーザー名を変えたまま閉じようとすると、閉じずに破棄の確認を出す",
        arguments: [ProfileSettingViewModel.Action.closeTapped, .dismissAttempted]
    )
    func closeWithUserNameChanges(action: ProfileSettingViewModel.Action) {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.userNameChanged("はなこ"))

        // Act

        viewModel.send(action)

        // Assert

        #expect(viewModel.state == .init(
            userName: .init(value: "はなこ"),
            savedUserName: "たいち",
            isPresentedDiscardConfirm: true
        ))
    }

    @Test("切り抜いた画像を保存しないまま閉じようとすると、閉じずに破棄の確認を出す")
    func closeWithImageChanges() async {
        // Arrange

        let viewModel = makeViewModel()
        await pickAndCropImage(into: viewModel)

        // Act

        viewModel.send(.closeTapped)

        // Assert

        #expect(viewModel.state == .init(
            userName: .init(value: "たいち"),
            savedUserName: "たいち",
            pendingImage: .init(data: croppedJPEG),
            isPresentedDiscardConfirm: true
        ))
    }

    @Test("変更があるときだけ、下へのスワイプでそのまま閉じられない", arguments: [("たいち", true), ("はなこ", false)])
    func canDismissInteractively(input: String, expected: Bool) {
        // Arrange

        let viewModel = makeViewModel()

        // Act

        viewModel.send(.userNameChanged(input))

        // Assert

        #expect(DismissOutcome(viewModel.state) == DismissOutcome(
            state: .init(userName: .init(value: input), savedUserName: "たいち"),
            canDismissInteractively: expected
        ))
    }

    @Test("破棄の確認で「破棄して閉じる」を押すと、何も保存せずにシートを閉じる")
    func confirmDiscard() {
        // Arrange

        let accountStore = makeAccountStore()
        let viewModel = makeViewModel(accountStore: accountStore)
        viewModel.send(.userNameChanged("はなこ"))
        viewModel.send(.closeTapped)

        // Act

        viewModel.send(.discardConfirmed)

        // Assert

        #expect(viewModel.state == .init(userName: .init(value: "はなこ"), savedUserName: "たいち", isFinished: true))
        #expect(accountStore.account == makeAccount())
    }

    @Test("破棄の確認で「編集を続ける」を押すと、確認を閉じて入力を残す")
    func cancelDiscard() {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.userNameChanged("はなこ"))
        viewModel.send(.closeTapped)

        // Act

        viewModel.send(.discardConfirmDismissed)

        // Assert

        #expect(viewModel.state == .init(userName: .init(value: "はなこ"), savedUserName: "たいち"))
    }

    @Test("エラーの表示を閉じると、エラーを消す")
    func dismissError() async {
        // Arrange

        let viewModel = makeViewModel()
        viewModel.send(.imagePicked(.init { throw CancellationError() }))
        await tasks.waitUntilIdle()

        // Act

        viewModel.send(.errorDismissed)

        // Assert

        #expect(viewModel.state == .init(userName: .init(value: "たいち"), savedUserName: "たいち"))
    }

}

private extension ProfileSettingViewModelTest {

    /// 入力した後の状態と、下へのスワイプでそのまま閉じられるか
    struct DismissOutcome: Equatable {

        let state: ProfileSettingViewModel.State
        let canDismissInteractively: Bool

        init(state: ProfileSettingViewModel.State, canDismissInteractively: Bool) {
            self.state = state
            self.canDismissInteractively = canDismissInteractively
        }

        init(_ state: ProfileSettingViewModel.State) {
            self.init(state: state, canDismissInteractively: state.canDismissInteractively)
        }

    }

}
