//
//  HouseworkDetailImageViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 家事詳細の画像の欄の状態と操作（追加・拡大表示・削除と、無料プランのプレミアムプランへの案内）
///
/// `HouseworkDetailViewModel`が子として持ち、表示している家事とプランを渡す（doc/adr/0078）。
/// 拡大表示の画面（`HouseworkImageViewerScreen`）は、消す前の確認と通信中・エラーの表示をまだ自分で持つため、
/// 消す処理だけを`deleteImage(_:)`で渡す。
@MainActor
@Observable
public final class HouseworkDetailImageViewModel {

    public private(set) var state: State
    public private(set) var context: Context
    /// 親が閉じたか。以降に届いた操作・非同期の結果は捨てる
    public private(set) var isClosed = false

    @ObservationIgnored private let houseworkListStore: HouseworkListStore
    @ObservationIgnored private let makeImageId: @MainActor () -> String
    @ObservationIgnored private let tasks: TaskTracker

    /// - Parameter makeImageId: 上げる画像のID。保存先のファイル名にもなる。iOSではUUID、CLI・テストでは決まった値にする
    public init(
        item: HouseworkBoardItem,
        context: Context,
        houseworkListStore: HouseworkListStore,
        makeImageId: @escaping @MainActor () -> String,
        tasks: TaskTracker = TaskTracker()
    ) {
        state = State(item: item)
        self.context = context
        self.houseworkListStore = houseworkListStore
        self.makeImageId = makeImageId
        self.tasks = tasks
    }

    /// 添えてある画像（並べる順）
    public var images: [HouseworkImage] {
        state.item.originalItem.images ?? []
    }

    /// 追加ボタンの状態
    public var addState: HouseworkImageAddState {
        .make(canAdd: state.item.originalItem.canAddImages, policy: policy, currentCount: images.count)
    }

    /// あと何枚選べるか。フォトライブラリで選べる枚数の上限にする
    public var remainingCount: Int {
        policy.addableCount(currentCount: images.count)
    }

    /// 拡大表示の画面で消せる画像
    public var deletableIds: Set<HouseworkImage.ID> {
        Set(images.filter { policy.canDelete($0, userId: context.account.id) }.map(\.id))
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

    /// 画像を1枚消す。拡大表示の画面が、消す前の確認で了承されたときに呼ぶ
    /// - Throws: 消せない画像なら`HouseworkImageError.notDeletable`。失敗の表示は拡大表示の画面が受け持つ
    public func deleteImage(_ image: HouseworkImage) async throws {
        guard !isClosed, let cohabitantId = context.account.cohabitantId else { return }
        try await houseworkListStore.removeImage(
            image.id,
            target: state.item.originalItem,
            cohabitantId: cohabitantId,
            userId: context.account.id,
            policy: policy,
            step: .detail
        )
    }

    /// 親が閉じたときに呼ぶ
    func close() {
        isClosed = true
    }

}

// MARK: - 型

public extension HouseworkDetailImageViewModel {

    /// 親から決まる値
    struct Context: Equatable, Sendable {

        /// 操作している本人。追加した人として記録し、消せる画像を決める
        public var account: Account
        /// プレミアムプランを購読中か。画像を添えられるのはプレミアムプランだけ
        public var isPremium: Bool

        public init(account: Account, isPremium: Bool) {
            self.account = account
            self.isPremium = isPremium
        }

        init(_ context: HouseworkDetailViewModel.Context) {
            self.init(account: context.account, isPremium: context.isPremium)
        }

    }

    struct State: Equatable, Sendable {

        /// 表示している家事。親が最新の記録に合わせる
        public var item: HouseworkBoardItem
        /// 出している、画像を選ぶ画面（フォトライブラリ・カメラ）
        public var pickSource: HouseworkImagePickSource?
        /// 拡大表示の画面で最初に出す画像。出していなければ`nil`
        public var viewerImageId: HouseworkImage.ID?
        /// プレミアムプランの案内（ペイウォール）を出しているか
        public var isPresentedPaywall: Bool
        /// 選んだ画像を縮小して上げている途中か。途中は詳細画面と同じ全画面の通信中の表示を出す
        public var isUploading: Bool
        /// 画像を添えられなかった理由。閉じる操作（`.imageErrorDismissed`）で消える
        public var imageError: HouseworkImageError?
        /// 通信などで失敗した理由。閉じる操作（`.errorDismissed`）で消える
        public var error: DomainError?

        public init(
            item: HouseworkBoardItem,
            pickSource: HouseworkImagePickSource? = nil,
            viewerImageId: HouseworkImage.ID? = nil,
            isPresentedPaywall: Bool = false,
            isUploading: Bool = false,
            imageError: HouseworkImageError? = nil,
            error: DomainError? = nil
        ) {
            self.item = item
            self.pickSource = pickSource
            self.viewerImageId = viewerImageId
            self.isPresentedPaywall = isPresentedPaywall
            self.isUploading = isUploading
            self.imageError = imageError
            self.error = error
        }

    }

    enum Action: Sendable {

        /// 追加ボタンから、フォトライブラリ・カメラを選んだ
        case addTapped(HouseworkImagePickSource)
        /// 画像を選ぶ画面を閉じた（選んだ・キャンセルのどちらでも）
        case pickerDismissed
        /// 画像を選んだ。それぞれ選んだ順に、読み込む処理を受け取る。読み込めなかった画像は`nil`を返す
        case imagesPicked([@Sendable () async -> Data?])
        /// 無料プランで追加ボタンを押した
        case premiumTapped
        /// プレミアムプランの案内を閉じた
        case paywallDismissed
        /// サムネイルを押した
        case imageTapped(HouseworkImage.ID)
        /// 拡大表示の画面を閉じた
        case viewerDismissed
        /// 画像を添えられなかったことを伝えるアラートを閉じた
        case imageErrorDismissed
        /// エラーの表示を閉じた
        case errorDismissed

    }

}

extension HouseworkDetailImageViewModel {

    enum Message {

        case action(Action)
        /// 親が表示している家事が変わった
        case itemChanged(HouseworkBoardItem)
        /// 親のアカウント・プランが変わった
        case contextChanged(Context)
        case uploadFinished(Result<Void, any Error>)

    }

}

// MARK: - 状態の変更

extension HouseworkDetailImageViewModel {

    /// 状態の変更はここに集める。副作用の結果もここへ戻す
    func update(_ message: Message) {
        guard !isClosed else { return }
        switch message {
        case let .action(action):
            handle(action)

        case let .itemChanged(item):
            state.item = item

        case let .contextChanged(context):
            self.context = context

        case let .uploadFinished(result):
            state.isUploading = false
            if case let .failure(error) = result {
                handleError(error)
            }
        }
    }

}

private extension HouseworkDetailImageViewModel {

    var policy: HouseworkImagePolicy {
        .init(isPremium: context.isPremium)
    }

    func handle(_ action: Action) {
        switch action {
        case .addTapped, .pickerDismissed, .imagesPicked:
            handlePick(action)

        case .premiumTapped:
            guard addState == .premiumRequired else { return }
            state.isPresentedPaywall = true

        case .paywallDismissed:
            state.isPresentedPaywall = false

        case let .imageTapped(imageId):
            guard images.contains(where: { $0.id == imageId }) else { return }
            state.viewerImageId = imageId

        case .viewerDismissed:
            state.viewerImageId = nil

        case .imageErrorDismissed:
            state.imageError = nil

        case .errorDismissed:
            state.error = nil
        }
    }

    /// 画像を選ぶ画面の出し入れと、選んだ画像を添える操作
    func handlePick(_ action: Action) {
        switch action {
        case let .addTapped(source):
            guard case .available = addState, !state.isUploading else { return }
            state.pickSource = source

        case .pickerDismissed:
            state.pickSource = nil

        case let .imagesPicked(originals):
            state.pickSource = nil
            picked(originals)

        default:
            break
        }
    }

    func picked(_ originals: [@Sendable () async -> Data?]) {
        guard !originals.isEmpty, !state.isUploading,
              let cohabitantId = context.account.cohabitantId else { return }

        state.isUploading = true
        // 縮小は呼び出し元のアクターの外で行うため、IDは先にここで作っておき、読み込めた画像に順に振る
        let imageIds = originals.map { _ in makeImageId() }
        let target = state.item
        let uploaderId = context.account.id
        let policy = policy
        tasks.run { [weak self, houseworkListStore] in
            let result: Result<Void, any Error>
            do {
                let uploads = try await Self.makeUploads(loading: originals)
                if !uploads.isEmpty {
                    try await houseworkListStore.addImages(
                        zip(imageIds, uploads).map { HouseworkImageUpload(id: $0, data: $1.data) },
                        target: target.originalItem,
                        cohabitantId: cohabitantId,
                        isRegistered: target.isRegistered,
                        uploaderId: uploaderId,
                        policy: policy,
                        step: .detail
                    )
                }
                result = .success(())
            } catch {
                result = .failure(error)
            }
            self?.update(.uploadFinished(result))
        }
    }

    /// 選んだ画像を読み込み、上げられる大きさに縮小・圧縮する
    nonisolated static func makeUploads(
        loading originals: [@Sendable () async -> Data?]
    ) async throws -> [HouseworkImageUpload] {
        #if canImport(CoreGraphics)
        try await HouseworkImageUpload.make(loading: originals)
        #else
        // LinuxにはCoreGraphics・ImageIOが無く縮小できないので、CLI・行動テストでは読み込んだデータをそのまま上げる（doc/adr/0080）
        var uploads: [HouseworkImageUpload] = []
        for load in originals {
            guard let original = await load() else { continue }
            uploads.append(.init(id: "", data: original))
        }
        return uploads
        #endif
    }

    func handleError(_ error: any Error) {
        if let error = error as? HouseworkImageError {
            state.imageError = error
        } else {
            state.error = DomainError.make(error)
        }
    }

}
