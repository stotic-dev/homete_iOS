//
//  FixtureProfileBackend.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// シナリオごとに独立した、自分のアカウントとプロフィール画像の保存先
///
/// `AccountInfoClient`・`HouseworkImageClient`の境界で、書いたアカウントと上げた画像を手元に持ち、書き込みの失敗を制御する。
/// 画像は中身を持たず、保存先だけを持つ。画像のIDは`image-1`から順に振る。
/// プロセスごと・シナリオごとに作り直すので、起動をまたいで残らない。
public actor FixtureProfileBackend {

    /// サーバーに保存している自分のアカウント
    public private(set) var account: Account
    /// Storageに上げてある画像の保存先
    public private(set) var imagePaths: Set<String>
    /// 書き込み（アカウント・画像）を失敗させるか
    private let failsWrites: Bool
    private let imageIds = ImageIdSequence()

    public init(account: Account, failsWrites: Bool = false) {
        self.account = account
        imagePaths = Set([account.profileImageStoragePath].compactMap(\.self))
        self.failsWrites = failsWrites
    }

    /// この保存先を使う`ProfileImageUseCase`
    public nonisolated var profileImageUseCase: ProfileImageUseCase {
        ProfileImageUseCase(
            accountInfoClient: accountInfoClient,
            imageClient: HouseworkImageClient(
                upload: { _, storagePath in
                    try await self.upload(storagePath)
                },
                delete: { storagePath in
                    await self.delete(storagePath)
                }
            ),
            imageIdGenerator: { [imageIds] in
                imageIds.next()
            }
        )
    }

    /// 写真を切り抜く。切り抜いた画像の中身は確かめないので、JPEGの先頭の印だけを返す
    public nonisolated var cropImage: ProfileImageCropper {
        { _, _ in Data([0xFF, 0xD8, 0xFF, 0xD9]) }
    }

    /// この保存先を使う`AccountInfoClient`
    public nonisolated var accountInfoClient: AccountInfoClient {
        AccountInfoClient(
            updateProfileImageStoragePath: { _, storagePath in
                try await self.writeProfileImageStoragePath(storagePath)
            },
            updateUserName: { _, userName in
                try await self.writeUserName(userName)
            }
        )
    }

}

private extension FixtureProfileBackend {

    func writeUserName(_ userName: String) throws {
        guard !failsWrites else { throw DomainError.noNetwork }
        account = account.replacingUserName(userName)
    }

    func writeProfileImageStoragePath(_ storagePath: String) throws {
        guard !failsWrites else { throw DomainError.noNetwork }
        account = account.replacingProfileImageStoragePath(storagePath)
    }

    func upload(_ storagePath: String) throws {
        guard !failsWrites else { throw DomainError.noNetwork }
        imagePaths.insert(storagePath)
    }

    func delete(_ storagePath: String) {
        imagePaths.remove(storagePath)
    }

}

/// 画像のIDを`image-1`から順に振る。`ProfileImageUseCase`は同期的にIDを求めるため、actorの外で数える
private final class ImageIdSequence: @unchecked Sendable {

    private let lock = NSLock()
    private var count = 0

    func next() -> String {
        lock.lock()
        defer { lock.unlock() }
        count += 1
        return "image-\(count)"
    }

}
