//
//  Scenario+ProfileSetting.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

public extension Scenario {

    static let profile = Scenario(
        name: "profile",
        summary: "プロフィール設定。ユーザー名は「たいち」、プロフィール画像は未登録",
        root: .profileSetting(profileImageStoragePath: nil, failsWrites: false)
    )

    static let profileWithImage = Scenario(
        name: "profile-with-image",
        summary: "profileと同じ。プロフィール画像を登録してある",
        root: .profileSetting(profileImageStoragePath: registeredProfileImagePath, failsWrites: false)
    )

    static let profileSaveFails = Scenario(
        name: "profile-save-fails",
        summary: "profile-with-imageと同じ。アカウント・画像の書き込みがすべて失敗する",
        root: .profileSetting(profileImageStoragePath: registeredProfileImagePath, failsWrites: true)
    )

    /// プロフィール画像を登録してあるシナリオの、画像の保存先
    static let registeredProfileImagePath = ProfileImage.storagePath(userId: account.id, imageId: "registered")

}

extension Scenario {

    @MainActor
    func makeProfileSettingRoot(
        _ profileImageStoragePath: String?,
        backend profileBackend: FixtureProfileBackend,
        tasks: TaskTracker
    ) -> AgentSession.Root {
        let accountStore = AccountStore(
            accountInfoClient: profileBackend.accountInfoClient,
            account: Self.account.replacingProfileImageStoragePath(profileImageStoragePath)
        )
        return .profileSetting(
            ProfileSettingViewModel(
                accountStore: accountStore,
                useCase: profileBackend.profileImageUseCase,
                cropImage: profileBackend.cropImage,
                tasks: tasks
            ),
            accountStore
        )
    }

}
