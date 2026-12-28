//
//  HouseworkDetailSnapshot.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// 詳細に出す家事
public struct HouseworkDetailItemSnapshot: Codable, Equatable, Sendable {

    public var id: String
    public var title: String
    public var point: Int
    /// `HouseworkState`の名前（`incomplete`・`completed`・`notTodo`）
    public var state: String
    /// 担当者のユーザーID
    public var executorIds: [String]
    /// メモが無ければ`nil`
    public var memo: HouseworkMemoSnapshot?
    /// お願いされた人のユーザーID。お願いしていなければ`nil`（ADR-0087）
    public var requesteeId: String?
    /// お願いした人のユーザーID。お願いしていなければ`nil`
    public var requesterId: String?

    public init(
        id: String,
        title: String,
        point: Int,
        state: String,
        executorIds: [String] = [],
        memo: HouseworkMemoSnapshot? = nil,
        requesteeId: String? = nil,
        requesterId: String? = nil
    ) {
        self.id = id
        self.title = title
        self.point = point
        self.state = state
        self.executorIds = executorIds
        self.memo = memo
        self.requesteeId = requesteeId
        self.requesterId = requesterId
    }

    init(_ item: HouseworkItem) {
        self.init(
            id: item.id,
            title: item.title,
            point: item.point,
            state: SnapshotName.houseworkState(item.state),
            executorIds: item.executors.map(\.userId),
            memo: item.memo.map(HouseworkMemoSnapshot.init),
            requesteeId: item.request?.requesteeId,
            requesterId: item.request?.requesterId
        )
    }

}

/// 家事詳細を開く元の画面（代役）。詳細を閉じた後に出る
public struct HouseworkDetailHostSnapshot: Codable, Equatable, Sendable {

    /// 家事の一覧にある、開く家事の最新の記録。一覧に無ければ`nil`
    public var housework: HouseworkDetailItemSnapshot?
    /// 詳細が最後に返した結果（`removed`・`postponed`）。返していなければ`nil`
    public var outcome: String?

    public init(housework: HouseworkDetailItemSnapshot?, outcome: String? = nil) {
        self.housework = housework
        self.outcome = outcome
    }

    @MainActor
    init(_ host: any HouseworkDetailHosting) {
        self.init(
            housework: host.storedItem.map(HouseworkDetailItemSnapshot.init),
            outcome: host.lastOutcome.map(SnapshotName.detailOutcome)
        )
    }

}

/// 家事詳細の画面
public struct HouseworkDetailSnapshot: Codable, Equatable, Sendable {

    /// 別の日へまわす前の確認のアラートの内容
    public struct PostponeConfirmation: Codable, Equatable, Sendable {

        /// まわす先の日（`yyyy-MM-dd`）
        public var destination: String
        /// `merge`・`sameTitle`・`leavesImages`
        public var reason: String

        public init(destination: String, reason: String) {
            self.destination = destination
            self.reason = reason
        }

    }

    /// まわす日を選ぶカレンダーで選べる日
    public struct PostponeDateRange: Codable, Equatable, Sendable {

        /// 選べる最初の日・最後の日（`yyyy-MM-dd`）
        public var from: String
        public var to: String
        /// 家事の今の日。範囲の中でも選べない
        public var current: String

        public init(from: String, to: String, current: String) {
            self.from = from
            self.to = to
            self.current = current
        }

    }

    public var housework: HouseworkDetailItemSnapshot
    /// 画像の欄
    public var image: HouseworkDetailImageSnapshot
    /// ナビゲーションバーに単独のボタンとして出すアクション（`HouseworkDetailAction`の名前）
    public var primaryAction: String?
    /// 「その他」のメニューに入れるアクション
    public var menuActions: [String]
    /// やり直し・「やらない」などの処理の途中か。途中は全画面の通信中の表示で操作できない
    public var isProcessing: Bool
    public var isSavingMemoCheck: Bool
    /// まわす日を選ぶカレンダーを出していれば、選べる日
    public var postponeDateRange: PostponeDateRange?
    public var postponeConfirmation: PostponeConfirmation?
    public var isPresentedMemoNotEditableAlert: Bool
    /// `DomainError`の名前
    public var error: String?
    /// 初めてありがとうを伝えた演出を出した回数
    public var thanksFeedbackCount: Int
    /// 家事に届いたありがとう（送られた順）。送った人の名前とプロフィール画像を添えて出す
    public var thanksMessages: [HouseworkThanksMessageSnapshot]

    public init(
        housework: HouseworkDetailItemSnapshot,
        image: HouseworkDetailImageSnapshot,
        primaryAction: String?,
        menuActions: [String],
        isProcessing: Bool = false,
        isSavingMemoCheck: Bool = false,
        postponeDateRange: PostponeDateRange? = nil,
        postponeConfirmation: PostponeConfirmation? = nil,
        isPresentedMemoNotEditableAlert: Bool = false,
        error: String? = nil,
        thanksFeedbackCount: Int = 0,
        thanksMessages: [HouseworkThanksMessageSnapshot] = []
    ) {
        self.housework = housework
        self.image = image
        self.primaryAction = primaryAction
        self.menuActions = menuActions
        self.isProcessing = isProcessing
        self.isSavingMemoCheck = isSavingMemoCheck
        self.postponeDateRange = postponeDateRange
        self.postponeConfirmation = postponeConfirmation
        self.isPresentedMemoNotEditableAlert = isPresentedMemoNotEditableAlert
        self.error = error
        self.thanksFeedbackCount = thanksFeedbackCount
        self.thanksMessages = thanksMessages
    }

    @MainActor
    init(_ viewModel: HouseworkDetailViewModel, host: any HouseworkDetailHosting) {
        let state = viewModel.state
        let calendar = host.calendar
        self.init(
            housework: .init(state.item.originalItem),
            image: .init(viewModel.image),
            primaryAction: viewModel.primaryAction.map(SnapshotName.detailAction),
            menuActions: viewModel.menuActions.map(SnapshotName.detailAction),
            isProcessing: state.isProcessing,
            isSavingMemoCheck: state.isSavingMemoCheck,
            postponeDateRange: state.presentedSheet == .postponeDatePicker
                ? host.postponeDateRange.map { range in
                    .init(
                        from: SnapshotName.day(range.selectableRange.lowerBound, calendar: calendar),
                        to: SnapshotName.day(range.selectableRange.upperBound, calendar: calendar),
                        current: SnapshotName.day(range.currentDate, calendar: calendar)
                    )
                }
                : nil,
            postponeConfirmation: state.postponeConfirmation.map { confirmation in
                .init(
                    destination: SnapshotName.day(confirmation.destination, calendar: calendar),
                    reason: SnapshotName.postponeReason(confirmation.reason)
                )
            },
            isPresentedMemoNotEditableAlert: state.isPresentedMemoNotEditableAlert,
            error: state.error.map(SnapshotName.error),
            thanksFeedbackCount: state.thanksFeedbackCount,
            // iOSの家事詳細（HouseworkDetailView）と同じく、家事とメンバー一覧から作る
            thanksMessages: HouseworkThanksMessage.make(item: state.item, memberList: viewModel.context.members)
                .map { .init(sender: .init($0.sender), comment: $0.comment) }
        )
    }

}

/// 家事詳細に出す、誰から届いたありがとうか
public struct HouseworkThanksMessageSnapshot: Codable, Equatable, Sendable {

    public var sender: MemberSnapshot
    /// 添えられたコメント。メッセージを書かずに伝えたありがとうは`nil`
    public var comment: String?

    public init(sender: MemberSnapshot, comment: String? = nil) {
        self.sender = sender
        self.comment = comment
    }

}

/// 家事詳細の画像の欄
public struct HouseworkDetailImageSnapshot: Codable, Equatable, Sendable {

    /// 添えてある画像（並べる順）
    public struct Image: Codable, Equatable, Sendable {

        public var id: String
        /// 追加した人のユーザーID
        public var uploaderId: String

        public init(id: String, uploaderId: String) {
            self.id = id
            self.uploaderId = uploaderId
        }

    }

    public var images: [Image]
    /// 追加ボタンの状態（`available`・`limitReached`・`premiumRequired`・`hidden`）
    public var addState: String
    /// あと何枚選べるか
    public var remainingCount: Int
    /// 拡大表示の画面で消せる画像のID（ID順）
    public var deletableImageIds: [String]
    /// 出している、画像を選ぶ画面（`library`・`camera`）
    public var pickSource: String?
    /// 拡大表示の画面で表示している画像のID
    public var viewerImageId: String?
    /// 拡大表示で、消す前の確認を出している画像のID
    public var deletingImageId: String?
    /// 拡大表示で、画像を消している途中か
    public var isDeletingImage: Bool
    public var isPresentedPaywall: Bool
    /// 選んだ画像を上げている途中か。途中は全画面の通信中の表示で操作できない
    public var isUploading: Bool
    /// 画像を添えられなかった理由（`HouseworkImageError`の名前）
    public var imageError: String?
    /// `DomainError`の名前
    public var error: String?

    public init(
        addState: String,
        images: [Image] = [],
        remainingCount: Int = 0,
        deletableImageIds: [String] = [],
        pickSource: String? = nil,
        viewerImageId: String? = nil,
        deletingImageId: String? = nil,
        isDeletingImage: Bool = false,
        isPresentedPaywall: Bool = false,
        isUploading: Bool = false,
        imageError: String? = nil,
        error: String? = nil
    ) {
        self.images = images
        self.addState = addState
        self.remainingCount = remainingCount
        self.deletableImageIds = deletableImageIds
        self.pickSource = pickSource
        self.viewerImageId = viewerImageId
        self.deletingImageId = deletingImageId
        self.isDeletingImage = isDeletingImage
        self.isPresentedPaywall = isPresentedPaywall
        self.isUploading = isUploading
        self.imageError = imageError
        self.error = error
    }

    @MainActor
    init(_ viewModel: HouseworkDetailImageViewModel) {
        let state = viewModel.state
        self.init(
            addState: SnapshotName.imageAddState(viewModel.addState),
            images: viewModel.images.map { .init(id: $0.id, uploaderId: $0.uploaderId) },
            remainingCount: viewModel.remainingCount,
            deletableImageIds: viewModel.deletableIds.sorted(),
            pickSource: state.pickSource.map(SnapshotName.imagePickSource),
            viewerImageId: viewModel.viewer?.state.selectedId,
            deletingImageId: viewModel.viewer?.state.deletingImage?.id,
            isDeletingImage: viewModel.viewer?.state.isDeleting ?? false,
            isPresentedPaywall: state.isPresentedPaywall,
            isUploading: state.isUploading,
            imageError: (viewModel.viewer?.state.imageError ?? state.imageError).map(SnapshotName.imageError),
            error: (viewModel.viewer?.state.error ?? state.error).map(SnapshotName.error)
        )
    }

}

extension SnapshotName {

    static let imagePickSources: [(name: String, source: HouseworkImagePickSource)] = [
        ("library", .library),
        ("camera", .camera),
    ]

    static func imagePickSource(_ source: HouseworkImagePickSource) -> String {
        imagePickSources.first { $0.source == source }?.name ?? "unknown"
    }

    static func imageAddState(_ state: HouseworkImageAddState) -> String {
        switch state {
        case .available:
            "available"

        case .limitReached:
            "limitReached"

        case .premiumRequired:
            "premiumRequired"

        case .hidden:
            "hidden"
        }
    }

    static func imageError(_ error: HouseworkImageError) -> String {
        switch error {
        case .notEditable:
            "notEditable"

        case .premiumRequired:
            "premiumRequired"

        case .limitExceeded:
            "limitExceeded"

        case .notDeletable:
            "notDeletable"

        case .unreadable:
            "unreadable"
        }
    }

}

extension SnapshotName {

    static let detailActions: [(name: String, action: HouseworkDetailAction)] = [
        ("complete", .complete),
        ("sendThanks", .sendThanks),
        ("addThanksMessage", .addThanksMessage),
        ("editThanksMessage", .editThanksMessage),
        ("addHelper", .addHelper),
        ("request", .request),
        ("reassignRequest", .reassignRequest),
        ("withdrawRequest", .withdrawRequest),
        ("redo", .redo),
        ("returnToIncomplete", .returnToIncomplete),
        ("postpone", .postpone),
        ("remove", .remove),
    ]

    static func detailAction(_ action: HouseworkDetailAction) -> String {
        detailActions.first { $0.action == action }?.name ?? "unknown"
    }

    static func houseworkState(_ state: HouseworkState) -> String {
        switch state {
        case .incomplete:
            "incomplete"

        case .completed:
            "completed"

        case .notTodo:
            "notTodo"
        }
    }

    static func postponeReason(_ reason: HouseworkPostponeConfirmation.Reason) -> String {
        switch reason {
        case .merge:
            "merge"

        case .sameTitle:
            "sameTitle"

        case .leavesImages:
            "leavesImages"
        }
    }

    static func detailOutcome(_ outcome: HouseworkDetailViewModel.Outcome) -> String {
        switch outcome {
        case .removed:
            "removed"

        case .postponed:
            "postponed"
        }
    }

    /// 日付を`yyyy-MM-dd`にする。`calendar`のタイムゾーンで数える
    static func day(_ date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }

    /// `yyyy-MM-dd`をその日の始まりの日時にする。形が違う・実在しない日（`2025-13-02`など）なら`nil`
    static func day(named name: String, calendar: Calendar) -> Date? {
        let parts = name.split(separator: "-", omittingEmptySubsequences: false).map { Int($0) }
        guard parts.count == 3, let year = parts[0], let month = parts[1], let day = parts[2],
              let date = calendar.date(from: DateComponents(year: year, month: month, day: day)),
              // 範囲外の月日は`Calendar`が別の日へ繰り上げるので、書き戻して元と同じかで確かめる
              self.day(date, calendar: calendar) == name else { return nil }
        return date
    }

}
