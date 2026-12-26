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
/// 設定画面からシートで開く。写真を選ぶと、丸く切り抜く範囲を決める画面を出し、「完了」で切り抜いた画像をプレビューに出す。
/// 保存ボタンで、変えたユーザー名と画像をまとめて保存し、保存できたらシートを閉じる。写真の選択をキャンセルしたときは何も送られない。
/// 保存に失敗したときは、前のユーザー名・画像が残る。
/// 変更があるまま閉じようとしたら（閉じるボタン・下へのスワイプ）、変更を破棄して閉じるかを確かめる。
@MainActor
@Observable
public final class ProfileSettingViewModel: Identifiable {

    public struct State: Equatable, Sendable {

        /// 入力中のユーザー名
        public var userName: UserName
        /// 保存済みのユーザー名。入力が変わったかを決めるのに使う
        public var savedUserName: String
        /// 切り抜く範囲を決めている写真。範囲を決める画面を出していなければ`nil`
        public var cropping: ProfileImageCropping?
        /// 切り抜いた、まだ保存していない画像。プレビューに出す。新しい画像を選んでいなければ`nil`
        public var pendingImage: PendingProfileImage?
        /// 選んだ写真の読み込み・切り抜きをしている途中か
        public var isPreparingImage: Bool
        /// 保存している途中か
        public var isSaving: Bool
        /// 直前の操作が失敗した理由。閉じる操作（`.errorDismissed`）か次の保存で消える
        public var error: ProfileSettingError?
        /// 変更を破棄して閉じるかの確認を出しているか
        public var isPresentedDiscardConfirm: Bool
        /// シートを閉じるか。保存できたとき・閉じる操作で閉じたときに`true`になる
        public var isFinished: Bool

        public init(
            userName: UserName,
            savedUserName: String,
            cropping: ProfileImageCropping? = nil,
            pendingImage: PendingProfileImage? = nil,
            isPreparingImage: Bool = false,
            isSaving: Bool = false,
            error: ProfileSettingError? = nil,
            isPresentedDiscardConfirm: Bool = false,
            isFinished: Bool = false
        ) {
            self.userName = userName
            self.savedUserName = savedUserName
            self.cropping = cropping
            self.pendingImage = pendingImage
            self.isPreparingImage = isPreparingImage
            self.isSaving = isSaving
            self.error = error
            self.isPresentedDiscardConfirm = isPresentedDiscardConfirm
            self.isFinished = isFinished
        }

        /// ユーザー名を変えたか
        public var hasUserNameChanges: Bool {
            userName.value != savedUserName
        }

        /// 保存していない変更（ユーザー名・画像）があるか
        public var hasChanges: Bool {
            hasUserNameChanges || pendingImage != nil
        }

        /// 保存できるか。変更があり、ユーザー名がアカウント登録と同じ規則（`UserName`）を満たし、
        /// 写真の準備・保存をしていないときだけ
        public var canSave: Bool {
            !isSaving && !isPreparingImage && hasChanges && userName.canRegistration
        }

        /// 写真を選べるか。写真の準備・保存をしている途中は選ばせない
        public var canPickImage: Bool {
            !isSaving && !isPreparingImage
        }

        /// シートを閉じられるか。保存している途中に閉じると結果を伝えられないので、閉じさせない
        public var canClose: Bool {
            !isSaving
        }

        /// ユーザー名を入力できるか。保存できたらシートを閉じるので、保存している間に入れた名前は保存されずに消えてしまう
        public var canEditUserName: Bool {
            !isSaving
        }

        /// 下へのスワイプで、確かめずにそのまま閉じられるか。変更があるときは、スワイプで閉じずに破棄の確認を出す
        public var canDismissInteractively: Bool {
            canClose && !hasChanges
        }

    }

    public enum Action: Equatable, Sendable {

        /// ユーザー名の入力欄の内容が変わった
        case userNameChanged(String)
        /// 写真を選んだ
        case imagePicked(PickedProfileImage)
        /// 切り抜く範囲を変えた（ピンチ・ドラッグを終えた）
        case cropChanged(ProfileImageCrop)
        /// 範囲を決める画面で「完了」を押した
        case cropConfirmed
        /// 範囲を決める画面で「キャンセル」を押した
        case cropCancelled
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
        /// エラーの表示を閉じた
        case errorDismissed

    }

    enum Message {

        case action(Action)
        case imageLoaded(Result<ProfileImageSource, ProfileSettingError>)
        case imageCropped(Result<Data, ProfileSettingError>)
        case saveFinished(ProfileSaveResult)

    }

    public nonisolated let id = UUID()
    public private(set) var state: State

    @ObservationIgnored private let accountStore: AccountStore
    @ObservationIgnored private let useCase: ProfileImageUseCase
    @ObservationIgnored private let cropImage: ProfileImageCropper
    @ObservationIgnored private let tasks: TaskTracker

    /// - Parameters:
    ///   - cropImage: 決めた範囲で写真を切り抜き、上げる画像（JPEG）にする。iOSでは`ProfileImageProcessor`、CLI・テストでは決まったデータを返す
    public init(
        accountStore: AccountStore,
        useCase: ProfileImageUseCase,
        cropImage: @escaping ProfileImageCropper,
        tasks: TaskTracker = TaskTracker()
    ) {
        self.accountStore = accountStore
        self.useCase = useCase
        self.cropImage = cropImage
        self.tasks = tasks
        let userName = accountStore.account?.userName ?? ""
        state = State(userName: .init(value: userName), savedUserName: userName)
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}

/// 決めた範囲で写真を切り抜き、上げる画像（JPEG）にする
public typealias ProfileImageCropper = @Sendable (ProfileImageSource, ProfileImageCrop) async throws -> Data

/// 切り抜く範囲を決めている写真
public struct ProfileImageCropping: Identifiable, Equatable, Sendable {

    public let source: ProfileImageSource
    public var crop: ProfileImageCrop

    /// 範囲を変えても、同じ写真なら同じ画面として扱う
    public var id: UUID {
        source.id
    }

    public init(source: ProfileImageSource, crop: ProfileImageCrop) {
        self.source = source
        self.crop = crop
    }

}

/// 切り抜いた、まだ保存していないプロフィール画像
public struct PendingProfileImage: Equatable, Sendable {

    /// 上げるJPEG
    public let data: Data

    public init(data: Data) {
        self.data = data
    }

}

/// 選んだ写真。読み込むと、範囲を決められる画像になる
public struct PickedProfileImage: Equatable, Sendable {

    /// 同じ写真を続けて選んでも、別の操作として扱うためのID
    public let id: UUID
    /// 写真を読み込む。読めなければ投げる（`ProfileSettingError.imageUnreadable`になる）
    public let load: @Sendable () async throws -> ProfileImageSource

    public init(id: UUID = UUID(), load: @escaping @Sendable () async throws -> ProfileImageSource) {
        self.id = id
        self.load = load
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id
    }

}

/// プロフィールを保存できなかった理由
public enum ProfileSettingError: Error, Equatable, Sendable {

    /// 選んだ写真を読み込めない・画像として読めない・切り抜けない
    case imageUnreadable
    /// 画像の保存か、アカウントへの紐づけに失敗した
    case imageSaveFailed
    /// ユーザー名を保存できなかった
    case userNameSaveFailed

}

/// 保存ボタンで保存した結果。ユーザー名を書いてから画像を上げ、失敗したらそこで止める
struct ProfileSaveResult {

    /// 保存できたユーザー名。変えていない・保存できなかったら`nil`
    var savedUserName: String?
    /// 保存できた画像の保存先。選んでいない・保存できなかったら`nil`
    var savedImageStoragePath: String?
    /// 失敗した理由。すべて保存できたら`nil`
    var error: ProfileSettingError?

}

private extension ProfileSettingViewModel {

    func update(_ message: Message) {
        switch message {
        case let .action(action):
            handle(action)

        case let .imageLoaded(.success(source)):
            state.isPreparingImage = false
            state.cropping = .init(
                source: source,
                crop: .init(imageWidth: source.width, imageHeight: source.height)
            )

        case let .imageCropped(.success(data)):
            state.isPreparingImage = false
            state.pendingImage = .init(data: data)

        case let .imageLoaded(.failure(error)),
             let .imageCropped(.failure(error)):
            state.isPreparingImage = false
            state.error = error

        case let .saveFinished(result):
            applySaveResult(result)
        }
    }

    func handle(_ action: Action) {
        switch action {
        case let .userNameChanged(value):
            guard state.canEditUserName else { return }
            state.userName.value = value

        case .imagePicked, .cropChanged, .cropConfirmed, .cropCancelled:
            handleImage(action)

        case .saveTapped:
            // ボタンの非活性だけに頼らず、保存できない状態の要求はここで捨てる
            guard state.canSave else { return }
            state.isSaving = true
            state.error = nil
            save(
                userName: state.hasUserNameChanges ? state.userName : nil,
                image: state.pendingImage
            )

        case .closeTapped, .dismissAttempted, .discardConfirmed, .discardConfirmDismissed:
            handleClose(action)

        case .errorDismissed:
            state.error = nil
        }
    }

    /// 写真を選んで、範囲を決めて切り抜く操作
    func handleImage(_ action: Action) {
        switch action {
        case let .imagePicked(picked):
            guard state.canPickImage else { return }
            state.isPreparingImage = true
            state.error = nil
            loadImage(picked)

        case let .cropChanged(crop):
            state.cropping?.crop = crop

        case .cropConfirmed:
            guard let cropping = state.cropping else { return }
            state.cropping = nil
            state.isPreparingImage = true
            crop(cropping)

        case .cropCancelled:
            state.cropping = nil

        default:
            assertionFailure("写真の操作ではない: \(action)")
        }
    }

    /// シートを閉じる操作と、破棄の確認
    func handleClose(_ action: Action) {
        switch action {
        case .closeTapped, .dismissAttempted:
            guard state.canClose else { return }
            if state.hasChanges {
                state.isPresentedDiscardConfirm = true
            } else {
                state.isFinished = true
            }

        case .discardConfirmed:
            state.isPresentedDiscardConfirm = false
            state.isFinished = true

        case .discardConfirmDismissed:
            state.isPresentedDiscardConfirm = false

        default:
            assertionFailure("閉じる操作ではない: \(action)")
        }
    }

    /// 保存できた分を反映し、すべて保存できたらシートを閉じる
    func applySaveResult(_ result: ProfileSaveResult) {
        state.isSaving = false
        if let userName = result.savedUserName {
            state.savedUserName = userName
        }
        if result.savedImageStoragePath != nil {
            state.pendingImage = nil
        }
        if let error = result.error {
            state.error = error
        } else {
            state.isFinished = true
        }
    }

    func loadImage(_ picked: PickedProfileImage) {
        tasks.run {
            let result: Result<ProfileImageSource, ProfileSettingError>
            do {
                result = try await .success(picked.load())
            } catch {
                print("Failed loading picked image: \(error)")
                result = .failure(.imageUnreadable)
            }
            self.update(.imageLoaded(result))
        }
    }

    func crop(_ cropping: ProfileImageCropping) {
        tasks.run { [cropImage] in
            let result: Result<Data, ProfileSettingError>
            do {
                result = try await .success(cropImage(cropping.source, cropping.crop))
            } catch {
                print("Failed cropping profile image: \(error)")
                result = .failure(.imageUnreadable)
            }
            self.update(.imageCropped(result))
        }
    }

    func save(userName: UserName?, image: PendingProfileImage?) {
        tasks.run { [accountStore, useCase] in
            let accountId = accountStore.account?.id
            var result = ProfileSaveResult()
            if let userName {
                do {
                    try await accountStore.updateUserName(userName)
                    result.savedUserName = userName.value
                } catch {
                    print("Failed saving user name: \(error)")
                    result.error = .userNameSaveFailed
                    self.update(.saveFinished(result))
                    return
                }
            }
            // ユーザー名を書いた後のアカウント（前の画像の保存先を含む）で上げる。
            // 書いている間に別のアカウントへ切り替わっていたら、そのアカウントの画像を差し替えない
            if let image, let account = accountStore.account, account.id == accountId {
                do {
                    let storagePath = try await useCase.register(image.data, for: account)
                    accountStore.applyProfileImageStoragePath(storagePath, accountId: account.id)
                    result.savedImageStoragePath = storagePath
                } catch {
                    print("Failed saving profile image: \(error)")
                    result.error = .imageSaveFailed
                }
            }
            self.update(.saveFinished(result))
        }
    }

}
