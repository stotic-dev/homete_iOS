//
//  FixtureCohabitantBackend.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain

/// ダッシュボードのシナリオの、グループの購読先
///
/// 購読するたびにグループを1回だけ届けて購読を終える。iOSの購読は届き続けるが、シナリオではグループが変わらないので、
/// 最初の1回で足りる。終わらない購読を残さないので、シナリオを終えるときに止めるものも無い。
/// 失敗の注入（`loadFailures`）は、購読のたびに1回ずつ減らし、残っていれば届ける代わりに失敗させる。
public actor FixtureCohabitantBackend {

    private let cohabitant: CohabitantData
    private var remainingLoadFailures: Int

    /// - Parameter loadFailures: 最初から何回の購読を失敗させるか
    public init(cohabitant: CohabitantData, loadFailures: Int = 0) {
        self.cohabitant = cohabitant
        remainingLoadFailures = loadFailures
    }

    /// この購読先を使う`CohabitantClient`
    public nonisolated var client: CohabitantClient {
        CohabitantClient { _, _ in
            await self.makeStream()
        }
    }

}

private extension FixtureCohabitantBackend {

    func makeStream() -> AsyncThrowingStream<CohabitantData?, Error> {
        let cohabitant = cohabitant
        guard remainingLoadFailures > 0 else {
            return AsyncThrowingStream { continuation in
                continuation.yield(cohabitant)
                continuation.finish()
            }
        }
        remainingLoadFailures -= 1
        return AsyncThrowingStream { $0.finish(throwing: DomainError.noNetwork) }
    }

}
