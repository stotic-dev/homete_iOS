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
    private let networkStatusClient: NetworkStatusClient

    /// - Parameter networkStatusClient: 参加を受け付ける前に見る、端末のネットワークの判定。
    ///   オフラインなら、本物の`FunctionsService`と同じく関数を呼ばずに`DomainError.offline`を投げる
    init(
        summary: Result<CohabitantInvitationSummary, CohabitantInvitationError>,
        joinResult: Result<CohabitantJoinResult, CohabitantInvitationError>,
        networkStatusClient: NetworkStatusClient = .previewValue
    ) {
        self.summary = summary
        self.joinResult = joinResult
        self.networkStatusClient = networkStatusClient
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
        guard networkStatusClient.isOnline() else { throw DomainError.offline }
        return try joinResult.get()
    }

}
