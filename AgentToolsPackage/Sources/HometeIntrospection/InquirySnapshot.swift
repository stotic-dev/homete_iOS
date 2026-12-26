//
//  InquirySnapshot.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// 問い合わせの一覧
public struct InquiryListSnapshot: Codable, Equatable, Sendable {

    public struct Item: Codable, Equatable, Sendable {

        public var id: String
        public var category: String
        public var status: String
        public var hasUnreadReply: Bool

        public init(id: String, category: String, status: String, hasUnreadReply: Bool = false) {
            self.id = id
            self.category = category
            self.status = status
            self.hasUnreadReply = hasUnreadReply
        }

        init(_ inquiry: Inquiry) {
            self.init(
                id: inquiry.id,
                category: inquiry.category.rawValue,
                status: inquiry.status.rawValue,
                hasUnreadReply: inquiry.hasUnreadReply
            )
        }

    }

    public var inquiries: [Item]
    public var unreadCount: Int
    /// 次のページがあるか
    public var hasMore: Bool
    /// 一度でも取得し終えたか
    public var hasLoaded: Bool
    public var loadFailure: String?
    /// 問い合わせを作るシートを出しているか
    public var isPresentedCreation: Bool

    public init(
        inquiries: [Item],
        unreadCount: Int = 0,
        hasMore: Bool = false,
        hasLoaded: Bool = true,
        loadFailure: String? = nil,
        isPresentedCreation: Bool = false
    ) {
        self.inquiries = inquiries
        self.unreadCount = unreadCount
        self.hasMore = hasMore
        self.hasLoaded = hasLoaded
        self.loadFailure = loadFailure
        self.isPresentedCreation = isPresentedCreation
    }

    @MainActor
    init(_ viewModel: InquiryListViewModel) {
        let state = viewModel.state
        self.init(
            inquiries: state.list.inquiries.map(Item.init),
            unreadCount: state.list.unreadCount,
            hasMore: state.list.nextCursor != nil,
            hasLoaded: state.list.hasLoaded,
            loadFailure: state.list.loadFailure.map(SnapshotName.error),
            isPresentedCreation: state.isPresentedCreation
        )
    }

}

/// 問い合わせを作るシート
public struct InquiryCreationSnapshot: Codable, Equatable, Sendable {

    public var category: String?
    public var body: String
    public var canSubmit: Bool
    public var isSending: Bool
    /// 送れなかった理由（`rateLimited`・`invalidInput`・`notFound`・ほかは`DomainError`の名前）
    public var failure: String?
    public var isPresentedDiscardConfirm: Bool

    public init(
        category: String? = nil,
        body: String = "",
        canSubmit: Bool = false,
        isSending: Bool = false,
        failure: String? = nil,
        isPresentedDiscardConfirm: Bool = false
    ) {
        self.category = category
        self.body = body
        self.canSubmit = canSubmit
        self.isSending = isSending
        self.failure = failure
        self.isPresentedDiscardConfirm = isPresentedDiscardConfirm
    }

    @MainActor
    init(_ viewModel: InquiryCreationViewModel) {
        let state = viewModel.state
        self.init(
            category: state.category?.rawValue,
            body: state.submission.body,
            canSubmit: viewModel.canSubmit,
            isSending: state.submission.isSending,
            failure: state.submission.failure.map(SnapshotName.inquiryFailure),
            isPresentedDiscardConfirm: state.isPresentedDiscardConfirm
        )
    }

}

/// 問い合わせの詳細（一番上に積んだもの）
public struct InquiryDetailSnapshot: Codable, Equatable, Sendable {

    public struct Message: Codable, Equatable, Sendable {

        public var id: String
        /// `user`・`admin`
        public var sender: String
        public var body: String

        public init(id: String, sender: String, body: String) {
            self.id = id
            self.sender = sender
            self.body = body
        }

    }

    public var inquiryId: String
    /// 取得し終えるまでは`nil`
    public var status: String?
    public var hasUnreadReply: Bool
    /// 古い順
    public var messages: [Message]
    /// さらに古いメッセージがあるか
    public var hasOlder: Bool
    public var loadFailure: String?
    /// 入力欄の本文
    public var body: String
    public var canSubmit: Bool
    public var failure: String?
    /// 積んでいる詳細の数
    public var depth: Int

    public init(
        inquiryId: String,
        messages: [Message],
        status: String? = "open",
        hasUnreadReply: Bool = false,
        hasOlder: Bool = false,
        loadFailure: String? = nil,
        body: String = "",
        canSubmit: Bool = false,
        failure: String? = nil,
        depth: Int = 1
    ) {
        self.inquiryId = inquiryId
        self.status = status
        self.hasUnreadReply = hasUnreadReply
        self.messages = messages
        self.hasOlder = hasOlder
        self.loadFailure = loadFailure
        self.body = body
        self.canSubmit = canSubmit
        self.failure = failure
        self.depth = depth
    }

    @MainActor
    init(inquiryId: String, viewModel: InquiryDetailViewModel, depth: Int) {
        let state = viewModel.state
        self.init(
            inquiryId: inquiryId,
            messages: state.detail.messages.map { .init(id: $0.id, sender: $0.sender.rawValue, body: $0.body) },
            status: state.detail.inquiry?.status.rawValue,
            hasUnreadReply: state.detail.inquiry?.hasUnreadReply ?? false,
            hasOlder: state.detail.olderCursor != nil,
            loadFailure: state.detail.loadFailure.map(SnapshotName.inquiryFailure),
            body: state.submission.body,
            canSubmit: state.submission.canSubmit,
            failure: state.submission.failure.map(SnapshotName.inquiryFailure),
            depth: depth
        )
    }

}

extension SnapshotName {

    static func inquiryFailure(_ failure: InquiryFailure) -> String {
        switch failure {
        case let .domain(error):
            SnapshotName.error(error)

        default:
            "\(failure)"
        }
    }

}
