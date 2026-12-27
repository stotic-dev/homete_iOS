//
//  CohabitantJoinSnapshot.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// 参加の画面を開く元の画面
public struct CohabitantJoinHostSnapshot: Codable, Equatable, Sendable {

    /// 本人のアカウントのグループのID。まだどのグループにも入っていなければ`nil`
    public var cohabitantId: String?

    public init(cohabitantId: String? = nil) {
        self.cohabitantId = cohabitantId
    }

    @MainActor
    init(_ host: any CohabitantJoinHosting) {
        self.init(cohabitantId: host.accountStore.account?.cohabitantId)
    }

}

/// 招待リンクからグループに参加する画面
public struct CohabitantJoinSnapshot: Codable, Equatable, Sendable {

    /// `loading`・`confirming`・`processing`・`completed`・`alreadyMember`・`failed`
    public var state: String
    /// 参加の確認で出す、招待した人の名前（`confirming`のときだけ。名前が無ければ`nil`）
    public var inviterName: String?
    /// 参加できなかった理由（`failed`のときだけ）。`invalidLink`・`expired`・`alreadyJoined`・`unknown`
    public var failure: String?

    public init(state: String, inviterName: String? = nil, failure: String? = nil) {
        self.state = state
        self.inviterName = inviterName
        self.failure = failure
    }

    @MainActor
    init(_ viewModel: CohabitantJoinViewModel) {
        switch viewModel.state {
        case .loading:
            self.init(state: "loading")

        case let .confirming(summary):
            self.init(state: "confirming", inviterName: summary.inviterName)

        case .processing:
            self.init(state: "processing")

        case .completed:
            self.init(state: "completed")

        case .alreadyMember:
            self.init(state: "alreadyMember")

        case let .failed(failure):
            self.init(state: "failed", failure: Self.failureName(failure))
        }
    }

    static func failureName(_ failure: CohabitantJoinFailure) -> String {
        switch failure {
        case .invalidLink:
            "invalidLink"

        case .expired:
            "expired"

        case .alreadyJoined:
            "alreadyJoined"

        case .offline:
            "offline"

        case .unknown:
            "unknown"
        }
    }

}
