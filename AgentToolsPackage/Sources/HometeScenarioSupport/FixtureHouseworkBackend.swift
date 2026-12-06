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
            updateMemoHandler: { houseworkId, memo, _ in
                try await self.updateMemo(houseworkId, memo: memo)
            },
            addImagesHandler: { houseworkId, images, _ in
                try await self.addImages(houseworkId, images: images)
            },
            createItemOrAddImagesHandler: { item, images, _ in
                try await self.createItemOrAddImages(item, images: images)
            },
            removeImageHandler: { houseworkId, image, _ in
                try await self.removeImage(houseworkId, image: image)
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
            try await self.apply(commands.map { command in
                FixtureCommand(item: command.item, isRegistered: command.isRegistered) { item, now in
                    item.updateCompleted(at: now, executors: command.executors, effort: command.effort)
                }
            })
        } redo: { houseworkId, _ in
            try await self.redo(houseworkId)
        } addHelpers: { houseworkId, executors, _ in
            try await self.update([houseworkId]) { item, _ in item.updateExecutors(executors) }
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

    /// メモを書き換える。上限はアプリが確かめるので、ここではプレミアムプランの上限で受け付ける
    func updateMemo(_ houseworkId: String, memo: HouseworkMemo) throws {
        guard let stored = items.first(where: { $0.id == houseworkId }) else { throw DomainError.other }
        try write([stored.updateMemo(memo, limitPolicy: .init(isPremium: true))])
    }

    /// 画像の参照を足す。プラン・枚数はアプリが確かめるので、ここではプレミアムプランの条件で受け付ける
    func addImages(_ houseworkId: String, images: [HouseworkImage]) throws {
        guard let stored = items.first(where: { $0.id == houseworkId }) else { throw DomainError.other }
        try write([stored.addingImages(images, policy: .premium)])
    }

    /// 未登録の家事なら画像を添えた家事を作り、すでにあれば画像の参照を足す
    func createItemOrAddImages(_ item: HouseworkItem, images: [HouseworkImage]) throws {
        if items.contains(where: { $0.id == item.id }) {
            try addImages(item.id, images: images)
        } else {
            try write([item])
        }
    }

    /// 画像の参照を消す。消せるかはアプリが確かめるので、ここではプレミアムプランの条件で受け付ける
    func removeImage(_ houseworkId: String, image: HouseworkImage) throws {
        guard let stored = items.first(where: { $0.id == houseworkId }) else { throw DomainError.other }
        try write([stored.removingImage(image.id, policy: .premium, userId: callerId)])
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
