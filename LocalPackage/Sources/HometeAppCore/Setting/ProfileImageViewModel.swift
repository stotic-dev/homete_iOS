//
//  ProfileImageViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 設定画面で、自分のプロフィール画像を登録・差し替える操作の状態
///
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集め、非同期の結果も`Message`で戻す（doc/adr/0072）。
/// 写真の選択をキャンセルしたときは何も送られないので、画像もアカウントも変わらない。
/// 保存に失敗したときも、前の画像とアカウントは`ProfileImageUseCase`が残す。
@MainActor
@Observable
public final class ProfileImageViewModel {

    public struct State: Equatable, Sendable {

        /// 保存している途中か
        public var isSaving: Bool
        /// 直前の保存が失敗した理由。閉じる操作（`.errorDismissed`）か次の保存で消える
        public var error: ProfileImageError?

        public init(isSaving: Bool = false, error: ProfileImageError? = nil) {
            self.isSaving = isSaving
            self.error = error
        }

        /// 写真を選べるか。保存している途中は選ばせない
        public var canPick: Bool {
            !isSaving
        }

    }

    public enum Action: Equatable, Sendable {

        /// 写真を選んだ
        case imagePicked(PickedProfileImage)
        /// エラーの表示を閉じた
        case errorDismissed

    }

    enum Message {

        case action(Action)
        case saveFinished(Result<String, ProfileImageError>)

    }

    public private(set) var state = State()

    @ObservationIgnored private let accountStore: AccountStore
    @ObservationIgnored private let useCase: ProfileImageUseCase
    @ObservationIgnored private let tasks: TaskTracker

    public init(accountStore: AccountStore, useCase: ProfileImageUseCase, tasks: TaskTracker = TaskTracker()) {
        self.accountStore = accountStore
        self.useCase = useCase
        self.tasks = tasks
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}

/// 選んだ写真。読み込むと、上げられる大きさに縮小・圧縮したJPEGになる
public struct PickedProfileImage: Equatable, Sendable {

    /// 同じ写真を続けて選んでも、別の操作として扱うためのID
    public let id: UUID
    /// 写真を読み込み、縮小・圧縮したJPEGを返す。読めなければ`ProfileImageError.unreadable`を投げる
    public let load: @Sendable () async throws -> Data

    public init(id: UUID = UUID(), load: @escaping @Sendable () async throws -> Data) {
        self.id = id
        self.load = load
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id
    }

}

/// プロフィール画像を保存できなかった理由
public enum ProfileImageError: Error, Equatable, Sendable {

    /// 選んだ写真を読み込めない・画像として読めない
    case unreadable
    /// 画像の保存か、アカウントへの紐づけに失敗した
    case saveFailed

}

private extension ProfileImageViewModel {

    func update(_ message: Message) {
        switch message {
        case let .action(.imagePicked(picked)):
            // ボタンの非活性だけに頼らず、保存している途中の再要求はここで捨てる
            guard state.canPick, let account = accountStore.account else { return }
            state.isSaving = true
            state.error = nil
            save(picked, for: account)

        case .action(.errorDismissed):
            state.error = nil

        case let .saveFinished(.success(storagePath)):
            state.isSaving = false
            accountStore.applyProfileImageStoragePath(storagePath)

        case let .saveFinished(.failure(error)):
            state.isSaving = false
            state.error = error
        }
    }

    func save(_ picked: PickedProfileImage, for account: Account) {
        tasks.run { [useCase] in
            let result: Result<String, ProfileImageError>
            do {
                let jpeg: Data
                do {
                    jpeg = try await picked.load()
                } catch {
                    throw ProfileImageError.unreadable
                }
                result = try await .success(useCase.register(jpeg, for: account))
            } catch let error as ProfileImageError {
                result = .failure(error)
            } catch {
                print("Failed saving profile image: \(error)")
                result = .failure(.saveFailed)
            }
            self.update(.saveFinished(result))
        }
    }

}
