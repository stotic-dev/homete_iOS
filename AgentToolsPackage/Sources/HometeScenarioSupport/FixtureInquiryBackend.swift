//
//  FixtureInquiryBackend.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain

/// 問い合わせのFunctionsの代わり。作った問い合わせ・送ったメッセージを覚え、一覧・詳細はそこから返す
///
/// 一覧・メッセージとも1ページ2件で、新しい順に返す（画面で古い順に並べ替えるのはStore）
final class FixtureInquiryBackend: @unchecked Sendable {

    static let pageSize = 2

    private let lock = NSLock()
    private var inquiries: [Inquiry]
    /// 問い合わせごとのメッセージ（古い順）
    private var messages: [String: [InquiryMessage]]
    private var remainingListFailures: Int
    private var createdCount = 0
    private var sentCount = 0
    private let sendFails: Bool

    init(setup: InquirySetup) {
        inquiries = setup.isEmpty ? [] : [Self.bugReport, Self.usage]
        messages = setup.isEmpty ? [:] : [
            Self.bugReport.id: [
                Self.message("bug-1", .user, "アプリが落ちます"),
                Self.message("bug-2", .admin, "端末とOSのバージョンを教えてください"),
                Self.message("bug-3", .user, "iPhone 16、iOS 27です"),
                Self.message("bug-4", .admin, "次のアップデートで直します"),
            ],
            Self.usage.id: [Self.message("usage-1", .user, "テンプレートの使い方を教えてください")],
        ]
        remainingListFailures = setup.listFailures
        sendFails = setup.sendFails
    }

    var client: InquiryClient {
        InquiryClient(
            create: { [self] request in try create(request) },
            list: { [self] cursor in try list(cursor) },
            fetch: { [self] inquiryId, cursor in try fetch(inquiryId, cursor) },
            sendMessage: { [self] inquiryId, _, body in try sendMessage(inquiryId, body) },
            markRead: { [self] inquiryId, _ in try markRead(inquiryId) }
        )
    }

}

private extension FixtureInquiryBackend {

    static let date = Date(timeIntervalSince1970: 1_767_236_400)

    /// 一覧は更新の新しい順に並ぶので、不具合の報告を新しくしておく
    static let bugReport = makeInquiry(id: "bug-report", category: .bug, sender: .admin, count: 4, minutes: 1)
    static let usage = makeInquiry(id: "usage", category: .usage, sender: .user, count: 1, minutes: 0)

    static func makeInquiry(
        id: String,
        category: InquiryCategory,
        sender: InquiryMessageSender,
        count: Int,
        minutes: Int
    ) -> Inquiry {
        let date = date.addingTimeInterval(TimeInterval(minutes * 60))
        return Inquiry(
            id: id,
            category: category,
            status: .open,
            createdAt: date,
            updatedAt: date,
            lastMessageAt: date,
            lastMessageSender: sender,
            hasUnreadReply: sender == .admin,
            messageCount: count
        )
    }

    static func message(_ id: String, _ sender: InquiryMessageSender, _ body: String) -> InquiryMessage {
        InquiryMessage(id: id, sender: sender, body: body, createdAt: date)
    }

    /// 新しい順に並べた`items`の、カーソル（先頭からの件数）から1ページ分
    static func page<Item>(_ items: [Item], cursor: String?) -> (items: [Item], nextCursor: String?) {
        let start = cursor.flatMap { Int($0) } ?? 0
        let end = min(start + pageSize, items.count)
        let nextCursor = end < items.count ? String(end) : nil
        return (Array(items[start ..< end]), nextCursor)
    }

    func list(_ cursor: String?) throws -> InquiryListPage {
        try lock.withLock {
            if remainingListFailures > 0 {
                remainingListFailures -= 1
                throw DomainError.noNetwork
            }
            // 本番のサーバーと同じく、更新の新しい順に並べてから切り出す
            let page = Self.page(inquiries.sorted { $0.updatedAt > $1.updatedAt }, cursor: cursor)
            return InquiryListPage(
                inquiries: page.items,
                nextCursor: page.nextCursor,
                unreadCount: inquiries.filter(\.hasUnreadReply).count
            )
        }
    }

    func fetch(_ inquiryId: String, _ cursor: String?) throws -> InquiryDetailPage {
        try lock.withLock {
            guard let inquiry = inquiries.first(where: { $0.id == inquiryId }) else {
                throw InquiryError.notFound
            }
            let page = Self.page(Array((messages[inquiryId] ?? []).reversed()), cursor: cursor)
            return InquiryDetailPage(inquiry: inquiry, messages: page.items, nextCursor: page.nextCursor)
        }
    }

    func create(_ request: InquiryCreationRequest) throws -> InquiryPostResult {
        try lock.withLock {
            if sendFails {
                throw InquiryError.rateLimited
            }
            createdCount += 1
            // 作った・送った問い合わせは、どれよりも新しくする
            let inquiry = Self.makeInquiry(
                id: "created-\(createdCount)",
                category: request.category,
                sender: .user,
                count: 1,
                minutes: 10 + createdCount + sentCount
            )
            let message = Self.message("created-\(createdCount)-1", .user, request.body)
            inquiries.insert(inquiry, at: 0)
            messages[inquiry.id] = [message]
            return InquiryPostResult(inquiry: inquiry, message: message)
        }
    }

    func sendMessage(_ inquiryId: String, _ body: String) throws -> InquiryPostResult {
        try lock.withLock {
            if sendFails {
                throw InquiryError.rateLimited
            }
            guard let index = inquiries.firstIndex(where: { $0.id == inquiryId }) else {
                throw InquiryError.notFound
            }
            sentCount += 1
            let message = Self.message("sent-\(sentCount)", .user, body)
            messages[inquiryId, default: []].append(message)
            let previous = inquiries[index]
            let inquiry = Self.makeInquiry(
                id: inquiryId,
                category: previous.category,
                sender: .user,
                count: previous.messageCount + 1,
                minutes: 10 + createdCount + sentCount
            )
            inquiries[index] = inquiry
            return InquiryPostResult(inquiry: inquiry, message: message)
        }
    }

    func markRead(_ inquiryId: String) throws -> Inquiry {
        try lock.withLock {
            guard let index = inquiries.firstIndex(where: { $0.id == inquiryId }) else {
                throw InquiryError.notFound
            }
            let previous = inquiries[index]
            let inquiry = Inquiry(
                id: previous.id,
                category: previous.category,
                status: previous.status,
                createdAt: previous.createdAt,
                updatedAt: previous.updatedAt,
                lastMessageAt: previous.lastMessageAt,
                lastMessageSender: previous.lastMessageSender,
                hasUnreadReply: false,
                messageCount: previous.messageCount
            )
            inquiries[index] = inquiry
            return inquiry
        }
    }

}
