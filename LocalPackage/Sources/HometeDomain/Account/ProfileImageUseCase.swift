//
//  ProfileImageUseCase.swift
//  LocalPackage
//

import Foundation

/// 自分のプロフィール画像の登録・差し替え
///
/// 画像の実体（Storage）とアカウントの参照（Firestore）は1つのトランザクションで書けないため、
/// 家事の画像と同じく書く順番で食い違いを防ぐ（doc/adr/0067）。
/// 1. 新しい画像を新しい保存先へ上げる
/// 2. `Account.profileImageStoragePath`を書き換える。失敗したら上げた画像を消し、前の画像と参照はそのまま残す
/// 3. 前の画像を消す。消せなくても、参照はもう新しい画像を指しているので失敗にしない
public struct ProfileImageUseCase: Sendable {

    private let accountInfoClient: AccountInfoClient
    private let imageClient: HouseworkImageClient
    private let imageIdGenerator: @Sendable () -> String

    public init(
        accountInfoClient: AccountInfoClient,
        imageClient: HouseworkImageClient,
        imageIdGenerator: (@Sendable () -> String)? = nil
    ) {
        self.accountInfoClient = accountInfoClient
        self.imageClient = imageClient
        // デフォルト引数にクロージャを書くと、Xcode 26系のビルドでクラッシュすることがあるため、本体で既定値を決める
        self.imageIdGenerator = imageIdGenerator ?? { UUID().uuidString }
    }

    /// プロフィール画像を登録する。登録済みなら差し替える
    /// - Parameters:
    ///   - jpeg: 縮小・圧縮したJPEG（`HouseworkImageProcessor.makeUploadData`）
    ///   - account: 登録する本人のアカウント。前の画像の保存先を読む
    /// - Returns: 新しい画像の保存先
    public func register(_ jpeg: Data, for account: Account) async throws -> String {
        let storagePath = ProfileImage.storagePath(userId: account.id, imageId: imageIdGenerator())
        try await imageClient.upload(jpeg, storagePath)
        do {
            try await accountInfoClient.updateProfileImageStoragePath(account.id, storagePath)
        } catch {
            await discard(storagePath)
            throw error
        }
        if let previous = account.profileImageStoragePath {
            await discard(previous)
        }
        return storagePath
    }

}

private extension ProfileImageUseCase {

    /// 参照の無くなった画像を消す。消せなくても、表示には使われないので失敗にしない
    func discard(_ storagePath: String) async {
        do {
            try await imageClient.delete(storagePath)
        } catch {
            print("Failed deleting profile image(\(storagePath)): \(error)")
        }
    }

}
