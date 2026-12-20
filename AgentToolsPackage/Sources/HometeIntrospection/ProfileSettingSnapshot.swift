//
//  ProfileSettingSnapshot.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// プロフィール設定の画面
public struct ProfileSettingSnapshot: Codable, Equatable, Sendable {

    /// 入力欄のユーザー名
    public var userName: String
    /// 入力欄の下に出す、上限までの残りの文字数。超えたら負の数
    public var remainingCharacters: Int
    /// 保存済みのユーザー名
    public var savedUserName: String
    /// 自分のアカウント（ほかの画面が読む`AccountStore`）のユーザー名
    public var accountUserName: String?
    /// 自分のアカウントのプロフィール画像の保存先。未登録なら`nil`
    public var profileImageStoragePath: String?
    /// 保存している途中のもの（`userName`・`image`）。保存していなければ`nil`
    public var saving: String?
    /// `ProfileSettingError`の名前
    public var error: String?
    /// 変更を破棄して閉じるかの確認を出しているか
    public var isPresentedDiscardConfirm: Bool
    /// シートを閉じたか
    public var finished: Bool

    public init(
        userName: String,
        remainingCharacters: Int,
        savedUserName: String,
        accountUserName: String?,
        profileImageStoragePath: String? = nil,
        saving: String? = nil,
        error: String? = nil,
        isPresentedDiscardConfirm: Bool = false,
        finished: Bool = false
    ) {
        self.userName = userName
        self.remainingCharacters = remainingCharacters
        self.savedUserName = savedUserName
        self.accountUserName = accountUserName
        self.profileImageStoragePath = profileImageStoragePath
        self.saving = saving
        self.error = error
        self.isPresentedDiscardConfirm = isPresentedDiscardConfirm
        self.finished = finished
    }

    @MainActor
    init(_ viewModel: ProfileSettingViewModel, accountStore: AccountStore) {
        let state = viewModel.state
        self.init(
            userName: state.userName.value,
            remainingCharacters: state.userName.remainingCharacters,
            savedUserName: state.savedUserName,
            accountUserName: accountStore.account?.userName,
            profileImageStoragePath: accountStore.account?.profileImageStoragePath,
            saving: state.saving.map(Self.name),
            error: state.error.map(Self.name),
            isPresentedDiscardConfirm: state.isPresentedDiscardConfirm,
            finished: state.isFinished
        )
    }

}

private extension ProfileSettingSnapshot {

    static func name(_ saving: ProfileSettingSaving) -> String {
        switch saving {
        case .userName:
            "userName"

        case .image:
            "image"
        }
    }

    static func name(_ error: ProfileSettingError) -> String {
        switch error {
        case .imageUnreadable:
            "imageUnreadable"

        case .imageSaveFailed:
            "imageSaveFailed"

        case .userNameSaveFailed:
            "userNameSaveFailed"
        }
    }

}
