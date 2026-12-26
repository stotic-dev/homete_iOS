//
//  ThanksTargetListSnapshot.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// ありがとうを伝えられる家事の一覧（今日の家事・過去のありがとう漏れ）の状態
public struct ThanksTargetListSnapshot: Codable, Equatable, Sendable {

    /// 一覧の1行
    public struct Item: Codable, Equatable, Sendable {

        public var id: String
        public var title: String
        /// 家事の日付（`yyyy-MM-dd`）。過去の一覧は日ごとに並べる
        public var date: String
        public var executorIds: [String]
        /// 自分がありがとうを送ったか。まだ送っていない家事だけを、ハートで送れ、選択モードで選べる
        public var isSent: Bool
        /// 自分が送ったコメント。コメントなしで送った・まだ送っていないときは`nil`
        public var sentComment: String?

        public init(
            id: String,
            title: String,
            date: String,
            executorIds: [String],
            isSent: Bool = false,
            sentComment: String? = nil
        ) {
            self.id = id
            self.title = title
            self.date = date
            self.executorIds = executorIds
            self.isSent = isSent
            self.sentComment = sentComment
        }

    }

    /// 並んでいる家事（今日の一覧は、まだ送っていない → 送った、の順。過去の一覧は、日付の新しい順）
    public var items: [Item]
    /// まだありがとうを送っていない件数
    public var notSentCount: Int
    public var isSelecting: Bool
    public var selectedIds: [String]
    /// 一括でありがとうを送る対象（選んだ家事のうち、まだ送っていない家事）
    public var bulkTargetIds: [String]
    /// 初めてありがとうを伝えた回数。増えるたびにiOSでは演出を出す
    public var thanksFeedbackCount: Int
    /// `DomainError`の名前
    public var error: String?

    public init(
        items: [Item],
        notSentCount: Int,
        isSelecting: Bool = false,
        selectedIds: [String] = [],
        bulkTargetIds: [String] = [],
        thanksFeedbackCount: Int = 0,
        error: String? = nil
    ) {
        self.items = items
        self.notSentCount = notSentCount
        self.isSelecting = isSelecting
        self.selectedIds = selectedIds
        self.bulkTargetIds = bulkTargetIds
        self.thanksFeedbackCount = thanksFeedbackCount
        self.error = error
    }

    @MainActor
    init(
        _ viewModel: ThanksTargetListViewModel<some Any>,
        calendar: Calendar
    ) {
        let state = viewModel.state
        let selection = viewModel.selection
        let ownUserId = viewModel.context.account.id
        self.init(
            items: viewModel.summary.thankableItems.map { item in
                let sentThanks = item.sentThanks(ownUserId: ownUserId)
                return .init(
                    id: item.id,
                    title: item.title,
                    date: SnapshotName.day(item.originalItem.indexedDate.value, calendar: calendar),
                    executorIds: item.executors.map(\.userId),
                    isSent: sentThanks != nil,
                    sentComment: sentThanks?.comment
                )
            },
            notSentCount: viewModel.summary.notSentCount,
            isSelecting: state.isSelecting,
            selectedIds: state.selectedIDs.sorted(),
            bulkTargetIds: selection.targets.map(\.id),
            thanksFeedbackCount: state.thanksFeedbackCount,
            error: state.error.map(SnapshotName.error)
        )
    }

}

/// ありがとうを伝えるシートの状態
public struct HouseworkThanksSnapshot: Codable, Equatable, Sendable {

    public var houseworkId: String
    public var title: String
    /// 入力中のメッセージ
    public var message: String
    /// すでに送ったコメント。コメントなしで送った・まだ送っていないときは`nil`
    public var sentComment: String?
    /// 何として開いたか（`send`: 新しく伝える、`addMessage`: コメントなしで送ったありがとうに書き足す、`editMessage`: 送ったコメントを直す）
    public var mode: String
    /// 上限の文字数を超えているか
    public var isOverCommentLimit: Bool
    /// 送れるか（空でない・上限を超えていない・送ったコメントから変わっている）
    public var canSubmit: Bool
    public var isSending: Bool
    /// `DomainError`の名前
    public var error: String?

    public init(
        houseworkId: String,
        title: String,
        message: String,
        mode: String,
        canSubmit: Bool,
        sentComment: String? = nil,
        isOverCommentLimit: Bool = false,
        isSending: Bool = false,
        error: String? = nil
    ) {
        self.houseworkId = houseworkId
        self.title = title
        self.message = message
        self.sentComment = sentComment
        self.mode = mode
        self.isOverCommentLimit = isOverCommentLimit
        self.canSubmit = canSubmit
        self.isSending = isSending
        self.error = error
    }

    @MainActor
    init(_ viewModel: HouseworkThanksViewModel) {
        let state = viewModel.state
        let draft = state.draft
        self.init(
            houseworkId: viewModel.item.id,
            title: viewModel.item.title,
            message: draft.message,
            mode: draft.isEditingMessage ? "editMessage" : draft.sentThanks != nil ? "addMessage" : "send",
            canSubmit: draft.canSubmit,
            sentComment: draft.sentThanks?.comment,
            isOverCommentLimit: draft.isOverCommentLimit,
            isSending: state.isSending,
            error: state.error.map(SnapshotName.error)
        )
    }

}
