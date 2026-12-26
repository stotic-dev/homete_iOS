//
//  HouseworkImageViewerViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 家事に添えた画像の拡大表示の状態と操作（ページの切り替え・消す前の確認・消す）
///
/// 家事詳細の画像の欄（`HouseworkDetailImageViewModel`）が子として持ち、最新の家事の画像と消せる画像を渡す。
/// 同居人が画像を消したときにも追従し、見ていた画像が無くなったら隣の画像へ移る。画像が無くなったら閉じる。
/// iOSの`HouseworkImageViewerScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。
@MainActor
@Observable
public final class HouseworkImageViewerViewModel {

    public struct State: Equatable, Sendable {

        /// 表示している画像
        public var selectedId: HouseworkImage.ID
        /// 消す前の確認で確かめている画像
        public var deletingImage: HouseworkImage?
        /// 消している途中か
        public var isDeleting: Bool
        /// 画像を消せなかったことを伝えるアラートの内容。閉じる操作（`.imageErrorDismissed`）で消える
        public var imageError: HouseworkImageError?
        /// 直前の操作が失敗した理由。閉じる操作（`.errorDismissed`）で消える
        public var error: DomainError?

        public init(
            selectedId: HouseworkImage.ID,
            deletingImage: HouseworkImage? = nil,
            isDeleting: Bool = false,
            imageError: HouseworkImageError? = nil,
            error: DomainError? = nil
        ) {
            self.selectedId = selectedId
            self.deletingImage = deletingImage
            self.isDeleting = isDeleting
            self.imageError = imageError
            self.error = error
        }

    }

    public enum Action: Equatable, Sendable {

        /// 横にスワイプして、表示する画像を変えた
        case pageChanged(HouseworkImage.ID)
        /// 消すボタンを押した（確認を出す）
        case deleteTapped(HouseworkImage.ID)
        /// 確認で「消す」を押した
        /// - Note: 確認が閉じたこと（`.deleteConfirmationDismissed`）と、どちらが先に届いても消せるよう、確かめた画像を受け取る
        case deleteConfirmed(HouseworkImage)
        /// 確認を閉じた（了承・キャンセルのどちらでも）
        case deleteConfirmationDismissed
        case closeTapped
        /// 画像を消せなかったことを伝えるアラートを閉じた
        case imageErrorDismissed
        /// エラーの表示を閉じた
        case errorDismissed

    }

    enum Message {

        case action(Action)
        /// 親の家事の画像・消せる画像が変わった
        case imagesChanged([HouseworkImage], deletableIds: Set<HouseworkImage.ID>)
        case deleteFinished(Result<Void, any Error>)

    }

    public private(set) var state: State
    /// 家事に添えてある画像（並べる順）
    public private(set) var images: [HouseworkImage]
    /// 消せる画像。自分が追加した画像と、プレミアムプランなら同居人の画像
    public private(set) var deletableIds: Set<HouseworkImage.ID>
    /// 閉じたか、親が提示をやめたか。以降に届いた操作・非同期の結果は捨てる
    public private(set) var isClosed = false

    @ObservationIgnored private let tasks: TaskTracker
    /// 画像を消す。家事・プランから消せるかを確かめる親の処理を受け取る
    @ObservationIgnored private let delete: @MainActor (HouseworkImage) async throws -> Void
    /// 閉じたら手放す
    @ObservationIgnored private var onFinish: (@MainActor () -> Void)?

    /// - Parameters:
    ///   - initialId: 最初に表示する画像
    ///   - delete: 画像を1枚消す。消せない画像なら`HouseworkImageError.notDeletable`を投げる
    ///   - onFinish: 閉じるボタンを押した・画像が無くなったときに呼ぶ。呼んだ後は手放す
    public init(
        images: [HouseworkImage],
        initialId: HouseworkImage.ID,
        deletableIds: Set<HouseworkImage.ID>,
        tasks: TaskTracker = TaskTracker(),
        delete: @escaping @MainActor (HouseworkImage) async throws -> Void,
        onFinish: @escaping @MainActor () -> Void
    ) {
        state = State(selectedId: initialId)
        self.images = images
        self.deletableIds = deletableIds
        self.tasks = tasks
        self.delete = delete
        self.onFinish = onFinish
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

    /// 親が画面を閉じたときに呼ぶ。以降の操作と、消している途中だった処理の結果を反映しない
    public func close() {
        isClosed = true
        onFinish = nil
    }

}

// MARK: - 状態の変更

extension HouseworkImageViewerViewModel {

    /// 状態の変更はここに集める。親からの画像の変化と、副作用の結果もここへ戻す
    func update(_ message: Message) {
        guard !isClosed else { return }
        switch message {
        case let .action(action):
            handle(action)

        case let .imagesChanged(images, deletableIds):
            self.images = images
            self.deletableIds = deletableIds
            imagesChanged()

        case .deleteFinished(.success):
            state.isDeleting = false

        case let .deleteFinished(.failure(error)):
            state.isDeleting = false
            if let error = error as? HouseworkImageError {
                state.imageError = error
            } else {
                state.error = DomainError.make(error)
            }
        }
    }

}

private extension HouseworkImageViewerViewModel {

    func handle(_ action: Action) {
        switch action {
        case let .pageChanged(imageId):
            guard images.contains(where: { $0.id == imageId }) else { return }
            state.selectedId = imageId

        case .deleteTapped, .deleteConfirmed, .deleteConfirmationDismissed:
            handleDelete(action)

        case .closeTapped:
            guard !state.isDeleting else { return }
            finish()

        case .imageErrorDismissed:
            state.imageError = nil

        case .errorDismissed:
            state.error = nil
        }
    }

    /// 消す前の確認と、消す操作
    func handleDelete(_ action: Action) {
        switch action {
        case let .deleteTapped(imageId):
            // 消している途中は全画面の通信中の表示で押せない。消せない画像には消すボタンを出していない
            guard !state.isDeleting, deletableIds.contains(imageId),
                  let image = images.first(where: { $0.id == imageId }) else { return }
            state.deletingImage = image

        case let .deleteConfirmed(image):
            state.deletingImage = nil
            guard !state.isDeleting else { return }
            state.isDeleting = true
            startDelete(image)

        case .deleteConfirmationDismissed:
            state.deletingImage = nil

        default:
            break
        }
    }

    func startDelete(_ image: HouseworkImage) {
        tasks.run { [delete] in
            let result: Result<Void, any Error>
            do {
                try await delete(image)
                result = .success(())
            } catch {
                result = .failure(error)
            }
            self.update(.deleteFinished(result))
        }
    }

    /// 消した画像の隣へ移る。画像が無くなったら閉じる
    func imagesChanged() {
        guard !images.contains(where: { $0.id == state.selectedId }) else { return }
        guard let nextImage = images.first else {
            finish()
            return
        }
        state.selectedId = nextImage.id
    }

    /// 閉じる。続けて届いた非同期の結果で2度呼ばないよう、先に閉じる
    func finish() {
        let onFinish = onFinish
        close()
        onFinish?()
    }

}
