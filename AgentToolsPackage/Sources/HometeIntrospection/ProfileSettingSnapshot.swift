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
    /// 範囲を決める画面の範囲。画面を出していなければ`nil`
    public var crop: ProfileImageCropSnapshot?
    /// 切り抜いた、まだ保存していない画像をプレビューに出しているか
    public var hasPendingImage: Bool
    /// 選んだ写真の読み込み・切り抜きをしている途中か
    public var isPreparingImage: Bool
    /// 保存している途中か
    public var isSaving: Bool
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
        crop: ProfileImageCropSnapshot? = nil,
        hasPendingImage: Bool = false,
        isPreparingImage: Bool = false,
        isSaving: Bool = false,
        error: String? = nil,
        isPresentedDiscardConfirm: Bool = false,
        finished: Bool = false
    ) {
        self.userName = userName
        self.remainingCharacters = remainingCharacters
        self.savedUserName = savedUserName
        self.accountUserName = accountUserName
        self.profileImageStoragePath = profileImageStoragePath
        self.crop = crop
        self.hasPendingImage = hasPendingImage
        self.isPreparingImage = isPreparingImage
        self.isSaving = isSaving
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
            crop: state.cropping.map { ProfileImageCropSnapshot($0.crop) },
            hasPendingImage: state.pendingImage != nil,
            isPreparingImage: state.isPreparingImage,
            isSaving: state.isSaving,
            error: state.error.map(Self.name),
            isPresentedDiscardConfirm: state.isPresentedDiscardConfirm,
            finished: state.isFinished
        )
    }

}

/// プロフィール画像にする範囲。座標は範囲を決める画像のピクセルで、左上が原点
public struct ProfileImageCropSnapshot: Codable, Equatable, Sendable {

    public var imageWidth: Double
    public var imageHeight: Double
    /// 拡大率。1は枠が画像の短辺いっぱい
    public var zoom: Double
    /// 枠の左上のx座標
    public var originX: Double
    /// 枠の左上のy座標
    public var originY: Double
    /// 枠の一辺
    public var side: Double

    public init(imageWidth: Double, imageHeight: Double, zoom: Double, originX: Double, originY: Double, side: Double) {
        self.imageWidth = imageWidth
        self.imageHeight = imageHeight
        self.zoom = zoom
        self.originX = originX
        self.originY = originY
        self.side = side
    }

    public init(_ crop: ProfileImageCrop) {
        imageWidth = crop.imageWidth
        imageHeight = crop.imageHeight
        zoom = crop.zoom
        originX = crop.originX
        originY = crop.originY
        side = crop.side
    }

}

private extension ProfileSettingSnapshot {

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
