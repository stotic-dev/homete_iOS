//
//  Inquiry+Test.swift
//  LocalPackage
//

import Foundation
@testable import HometeDomain

extension Inquiry {

    static func makeForTest(id: String, hasUnreadReply: Bool = false) -> Inquiry {
        .init(
            id: id,
            category: .bug,
            status: .open,
            createdAt: Date(timeIntervalSince1970: 0),
            updatedAt: Date(timeIntervalSince1970: 0),
            lastMessageAt: Date(timeIntervalSince1970: 0),
            lastMessageSender: hasUnreadReply ? .admin : .user,
            hasUnreadReply: hasUnreadReply,
            messageCount: 1
        )
    }

}

extension InquiryMessage {

    static func makeForTest(id: String, sender: InquiryMessageSender = .user) -> InquiryMessage {
        .init(id: id, sender: sender, body: "本文\(id)", createdAt: Date(timeIntervalSince1970: 0))
    }

}
