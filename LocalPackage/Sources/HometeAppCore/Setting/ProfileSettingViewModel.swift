//
//  ProfileSettingViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// プロフィール設定の画面で、自分のユーザー名とプロフィール画像を変える操作の状態
///
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集め、非同期の結果も`Message`で戻す（doc/adr/0072）。
/// 設定画面からシートで開く。ユーザー名は保存ボタンで保存し、保存できたらシートを閉じる。
/// 画像は写真を選んだその場で保存する。写真の選択をキャンセルしたときは何も送られない。
/// 変更があるまま閉じようとしたら（閉じるボタン・下へのスワイプ）、変更を破棄して閉じるかを確かめる。
/// 保存に失敗したときは、前のユーザー名・画像が残る。
@MainActor
@Observable
public final class ProfileSettingViewModel: Identifiable {

    public struct State: Equatable, Sendable {

        /// 入力中のユーザー名
        public var userName: UserName
        /// 保存済みのユーザー名。入力が変わったかを決めるのに使う
        public var savedUserName: String
        /// 保存している途中のもの。保存していなければ`nil`
        public var saving: ProfileSettingSaving?
        /// 直前の保存が失敗した理由。閉じる操作（`.errorDismissed`）か次の保存で消える
        public var error: ProfileSettingError?
        /// 変更を破棄して閉じるかの確認を出しているか
        public var isPresentedDiscardConfirm: Bool
        /// シートを閉じるか。保存できたとき・閉じる操作で閉じたときに`true`になる
        public var isFinished: Bool

        public init(
            userName: UserName,
            savedUserName: String,
            saving: ProfileSettingSaving? = nil,
            error: ProfileSettingError? = nil,
            isPresentedDiscardConfirm: Bool = false,
            isFinished: Bool = false
        ) {
            self.userName = userName
            self.savedUserName = savedUserName
            self.saving = saving
            self.error = error
            self.isPresentedDiscardConfirm = isPresentedDiscardConfirm
            self.isFinished = isFinished
        }

        /// ユーザー名を保存できるか。アカウント登録と同じ規則（`UserName`）を満たし、
        /// 保存済みの名前から変わっていて、何も保存していないときだけ
        public var canSaveUserName: Bool {
            saving == nil && userName.canRegistration && userName.value != savedUserName
        }

        /// 写真を選べるか。何かを保存している途中は選ばせない
        public var canPickImage: Bool {
            saving == nil
        }

        /// シートを閉じられるか。保存している途中に閉じると結果を伝えられないので、閉じさせない
        public var canClose: Bool {
            saving == nil
        }

        /// 保存していない変更があるか
        public var hasChanges: Bool {
            userName.value != savedUserName
        }

        /// 下へのスワイプで、確かめずにそのまま閉じられるか。変更があるときは、スワイプで閉じずに破棄の確認を出す
        public var canDismissInteractively: Bool {
            canClose && !hasChanges
        }

    }

    public enum Action: Equatable, Sendable {

        /// ユーザー名の入力欄の内容が変わった
        case userNameChanged(String)
        /// ナビゲーションバーの保存ボタンを押した
        case saveTapped
        /// 閉じるボタンを押した
        case closeTapped
        /// シートを下へスワイプして閉じようとした（変更があり、閉じずに止めたとき）
        case dismissAttempted
        /// 破棄の確認で「破棄して閉じる」を押した
        case discardConfirmed
        /// 破棄の確認で「編集を続ける」を押した
        case discardConfirmDismissed
        /// 写真を選んだ
        case imagePicked(PickedProfileImage)
        /// エラーの表示を閉じた
        case errorDismissed

    }

    enum Message {

        case action(Action)
        case userNameSaveFinished(Result<String, ProfileSettingError>)
        case imageSaveFinished(Result<String, ProfileSettingError>)

    }

    public nonisolated let id = UUID()
    public private(set) var state: State

    @ObservationIgnored private let accountStore: AccountStore
    @ObservationIgnored private let useCase: ProfileImageUseCase
    @ObservationIgnored private let tasks: TaskTracker

    public init(accountStore: AccountStore, useCase: ProfileImageUseCase, tasks: TaskTracker = TaskTracker()) {
        self.accountStore = accountStore
        self.useCase = useCase
        self.tasks = tasks
        let userName = accountStore.account?.userName ?? ""
        state = State(userName: .init(value: userName), savedUserName: userName)
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}

/// 保存している途中のもの
///
/// ユーザー名と画像は同時に保存しない。保存中の表示と失敗のアラートを1つずつに保つため
public enum ProfileSettingSaving: Equatable, Sendable {

    case userName
    case image

}

/// 選んだ写真。読み込むと、上げられる大きさに縮小・圧縮したJPEGになる
public struct PickedProfileImage: Equatable, Sendable {

    /// 同じ写真を続けて選んでも、別の操作として扱うためのID
    public let id: UUID
    /// 写真を読み込み、縮小・圧縮したJPEGを返す。読めなければ`ProfileSettingError.imageUnreadable`を投げる
    public let load: @Sendable () async throws -> Data

    public init(id: UUID = UUID(), load: @escaping @Sendable () async throws -> Data) {
        self.id = id
        self.load = load
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id
    }

}

/// プロフィールを保存できなかった理由
public enum ProfileSettingError: Error, Equatable, Sendable {

    /// 選んだ写真を読み込めない・画像として読めない
    case imageUnreadable
    /// 画像の保存か、アカウントへの紐づけに失敗した
    case imageSaveFailed
    /// ユーザー名を保存できなかった
    case userNameSaveFailed

}

private extension ProfileSettingViewModel {

    func update(_ message: Message) {
        switch message {
        case let .action(.userNameChanged(value)):
            state.userName.value = value

        case .action(.saveTapped):
            // ボタンの非活性だけに頼らず、保存できない状態の要求はここで捨てる
            guard state.canSaveUserName else { return }
            state.saving = .userName
            state.error = nil
            saveUserName(state.userName)

        case let .action(.imagePicked(picked)):
            guard state.canPickImage, let account = accountStore.account else { return }
            state.saving = .image
            state.error = nil
            saveImage(picked, for: account)

        case .action(.closeTapped), .action(.dismissAttempted):
            guard state.canClose else { return }
            if state.hasChanges {
                state.isPresentedDiscardConfirm = true
            } else {
                state.isFinished = true
            }

        case .action(.discardConfirmed):
            state.isPresentedDiscardConfirm = false
            state.isFinished = true

        case .action(.discardConfirmDismissed):
            state.isPresentedDiscardConfirm = false

        case .action(.errorDismissed):
            state.error = nil

        case let .userNameSaveFinished(.success(userName)):
            state.saving = nil
            state.savedUserName = userName
            state.isFinished = true

        case let .imageSaveFinished(.success(storagePath)):
            state.saving = nil
            accountStore.applyProfileImageStoragePath(storagePath)

        case let .userNameSaveFinished(.failure(error)),
             let .imageSaveFinished(.failure(error)):
            state.saving = nil
            state.error = error
        }
    }

    func saveUserName(_ userName: UserName) {
        tasks.run { [accountStore] in
            let result: Result<String, ProfileSettingError>
            do {
                try await accountStore.updateUserName(userName)
                result = .success(userName.value)
            } catch {
                print("Failed saving user name: \(error)")
                result = .failure(.userNameSaveFailed)
            }
            self.update(.userNameSaveFinished(result))
        }
    }

    func saveImage(_ picked: PickedProfileImage, for account: Account) {
        tasks.run { [useCase] in
            let result: Result<String, ProfileSettingError>
            do {
                let jpeg: Data
                do {
                    jpeg = try await picked.load()
                } catch {
                    throw ProfileSettingError.imageUnreadable
                }
                result = try await .success(useCase.register(jpeg, for: account))
            } catch let error as ProfileSettingError {
                result = .failure(error)
            } catch {
                print("Failed saving profile image: \(error)")
                result = .failure(.imageSaveFailed)
            }
            self.update(.imageSaveFinished(result))
        }
    }

}
