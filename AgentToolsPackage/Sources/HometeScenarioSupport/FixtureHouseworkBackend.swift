//
//  FixtureHouseworkBackend.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain

/// シナリオごとに独立した、家事の保存先
///
/// `HouseworkClient`・`HouseworkCommandClient`の境界で、保存した家事を手元に持ち、書き込みの失敗を制御する。
/// 家事の状態を変える関数は、サーバーと同じ規則（`HouseworkItem`の更新）で手元の家事を書き換える。
/// プロセスごと・シナリオごとに作り直すので、起動をまたいで残らない。
public actor FixtureHouseworkBackend {

    /// 保存している家事
    public private(set) var items: [HouseworkItem]
    /// 書き込みを失敗させる残りの回数
    private var remainingWriteFailures: Int
    /// サーバーの時刻として書く日時
    private let now: Date
    /// 関数を呼んだ人（操作している本人）
    private let callerId: String

    public init(items: [HouseworkItem], now: Date, callerId: String, writeFailures: Int = 0) {
        self.items = items
        remainingWriteFailures = writeFailures
        self.now = now
        self.callerId = callerId
    }

    /// この保存先を使う`HouseworkClient`
    public nonisolated var client: HouseworkClient {
        HouseworkClient(
            insertOrUpdateItemHandler: { item, _ in
                try await self.write([item])
            },
            insertOrUpdateItemsHandler: { items, _ in
                try await self.write(items)
            },
            fetchItemsHandler: { _, _, _ in
                await self.items
            }
        )
    }

    /// この保存先を使う`HouseworkCommandClient`
    /// - Note: ありがとうは記録しない（シナリオで使っていないため）
    public nonisolated var commandClient: HouseworkCommandClient {
        HouseworkCommandClient { commands, _ in
            try await self.complete(commands)
        } redo: { houseworkId, _ in
            try await self.redo(houseworkId)
        } addHelpers: { houseworkId, shares, _ in
            try await self.addHelpers(houseworkId, shares: shares)
        } returnToIncomplete: { houseworkIds, _ in
            try await self.update(houseworkIds) { item, _ in item.updateIncomplete() }
        } skip: { commands, _ in
            try await self.apply(commands.map { command in
                FixtureCommand(item: command.item, isRegistered: command.isRegistered) { item, _ in
                    item.updateNotTodo()
                }
            })
        }
    }

}

/// 家事の状態を変える1件分。保存している家事があればそれに、無ければ渡された家事に当てて作る
private struct FixtureCommand {

    let item: HouseworkItem
    let isRegistered: Bool
    let transform: @Sendable (HouseworkItem, Date) -> HouseworkItem

}

private extension FixtureHouseworkBackend {

    func apply(_ commands: [FixtureCommand]) throws {
        try write(commands.map { command in
            if let stored = items.first(where: { $0.id == command.item.id }) {
                return command.transform(stored, now)
            }
            return command.transform(command.item, now).updateCreatedAt(now)
        })
    }

    /// 保存している家事を書き換える。本物の関数と同じく、1件でも見つからなければどれも書かない
    func update(_ houseworkIds: [String], transform: (HouseworkItem, Date) -> HouseworkItem) throws {
        let written = try houseworkIds.map { houseworkId in
            guard let stored = items.first(where: { $0.id == houseworkId }) else { throw DomainError.other }
            return transform(stored, now)
        }
        try write(written)
    }

    /// サーバーと同じく、担当者を省いたら呼んだ人だけに満額を、割合を送ったら上乗せ後のポイントを配分して完了にする
    func complete(_ commands: [HouseworkCompletionCommand]) throws -> [HouseworkCompletionResult] {
        let written = commands.map { command in
            let base = items.first { $0.id == command.item.id } ?? command.item.updateCreatedAt(now)
            let totalPoint = command.effort.boostedPoint(base.point)
            let executors = command.executors.map { FixtureExecutorPoints.allocate(totalPoint, to: $0) }
                ?? [.solo(userId: callerId, point: totalPoint)]
            return base.updateCompleted(at: now, executors: executors, effort: command.effort)
        }
        try write(written)
        return written.map { .init(houseworkId: $0.id, executors: $0.executors) }
    }

    /// サーバーと同じく、今の合計ポイントを割合で配り直す
    func addHelpers(_ houseworkId: String, shares: [HouseworkExecutorShare]) throws -> [HouseworkExecutor] {
        guard let stored = items.first(where: { $0.id == houseworkId }) else { throw DomainError.other }
        let executors = FixtureExecutorPoints.allocate(stored.earnedPoint, to: shares)
        try write([stored.updateExecutors(executors)])
        return executors
    }

    func redo(_ houseworkId: String) throws {
        guard let stored = items.first(where: { $0.id == houseworkId }) else { throw DomainError.other }
        try write([stored.makeRedone(id: UUID().uuidString, at: now, executor: callerId)])
    }

    func write(_ written: [HouseworkItem]) throws {
        if remainingWriteFailures > 0 {
            remainingWriteFailures -= 1
            throw DomainError.noNetwork
        }
        for item in written {
            if let index = items.firstIndex(where: { $0.id == item.id }) {
                items[index] = item
            } else {
                items.append(item)
            }
        }
    }

}

/// サーバー（homete_backendの`docs/api.md`の`HouseworkExecutor`）と同じ規則で、割合をポイントに換算する
///
/// 最大剰余方式。全員分を切り捨て、余りを小数部分の大きい人から1ptずつ配る。小数部分が同じなら配列の前の人を優先する
enum FixtureExecutorPoints {

    static func allocate(_ totalPoint: Int, to shares: [HouseworkExecutorShare]) -> [HouseworkExecutor] {
        let products = shares.map { totalPoint * $0.percentage }
        var points = products.map { $0 / 100 }
        let leftover = totalPoint - points.reduce(0, +)
        let priority = products.indices.sorted { lhs, rhs in
            let lhsRemainder = products[lhs] % 100
            let rhsRemainder = products[rhs] % 100
            return lhsRemainder == rhsRemainder ? lhs < rhs : lhsRemainder > rhsRemainder
        }
        for index in priority.prefix(max(leftover, 0)) {
            points[index] += 1
        }
        return zip(shares, points).map { .init(userId: $0.userId, percentage: $0.percentage, point: $1) }
    }

}
