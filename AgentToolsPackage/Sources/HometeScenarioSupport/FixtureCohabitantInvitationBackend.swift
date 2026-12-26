//
//  FixtureCohabitantInvitationBackend.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain

/// 招待リンクを受け付けるサーバー（Functions）の代わり
///
/// 招待の概要の取得と参加を、シナリオで決めた結果で返す
public actor FixtureCohabitantInvitationBackend {

    private let summary: Result<CohabitantInvitationSummary, CohabitantInvitationError>
    private let joinResult: Result<CohabitantJoinResult, CohabitantInvitationError>

    init(
        summary: Result<CohabitantInvitationSummary, CohabitantInvitationError>,
        joinResult: Result<CohabitantJoinResult, CohabitantInvitationError>
    ) {
        self.summary = summary
        self.joinResult = joinResult
    }

    nonisolated var client: CohabitantInvitationClient {
        .init(
            fetch: { _ in try await self.fetch() },
            join: { _ in try await self.join() }
        )
    }

}

private extension FixtureCohabitantInvitationBackend {

    func fetch() throws -> CohabitantInvitationSummary {
        try summary.get()
    }

    func join() throws -> CohabitantJoinResult {
        try joinResult.get()
    }

}
