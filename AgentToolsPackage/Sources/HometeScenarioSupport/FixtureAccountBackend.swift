//
//  FixtureAccountBackend.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain

/// アカウントの保存先の代役。iOSのFirestoreと同じく、保存したアカウントを取得でも返す
final class FixtureAccountBackend: @unchecked Sendable {

    private let lock = NSLock()
    private var accounts: [String: Account]
    private var remainingFetchFailures: Int

    /// - Parameter fetchFailures: 最初から何回の取得を失敗させるか
    init(accounts: [Account], fetchFailures: Int = 0) {
        self.accounts = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, $0) })
        remainingFetchFailures = fetchFailures
    }

    var client: AccountInfoClient {
        AccountInfoClient(
            insertOrUpdate: { self.save($0) },
            fetch: { try self.fetch($0) },
            updateUserName: { accountId, userName in
                self.update(accountId) { $0.with(userName: userName) }
            }
        )
    }

    /// グループに入ったことを保存する
    /// - Note: iOSでは、P2Pでの登録・招待への参加のFunctionsがサーバー側でアカウントに書く
    func applyCohabitantId(_ cohabitantId: String, accountId: String) {
        update(accountId) { $0.with(cohabitantId: cohabitantId) }
    }

}

private extension FixtureAccountBackend {

    func save(_ account: Account) {
        lock.withLock { accounts[account.id] = account }
    }

    func fetch(_ accountId: String) throws -> Account? {
        try lock.withLock {
            if remainingFetchFailures > 0 {
                remainingFetchFailures -= 1
                throw DomainError.noNetwork
            }
            return accounts[accountId]
        }
    }

    func update(_ accountId: String, _ transform: (Account) -> Account) {
        lock.withLock {
            guard let account = accounts[accountId] else { return }
            accounts[accountId] = transform(account)
        }
    }

}

private extension Account {

    func with(userName: String? = nil, cohabitantId: String? = nil) -> Account {
        Account(
            id: id,
            userName: userName ?? self.userName,
            cohabitantId: cohabitantId ?? self.cohabitantId,
            isPremium: isPremium,
            profileImageStoragePath: profileImageStoragePath
        )
    }

}
