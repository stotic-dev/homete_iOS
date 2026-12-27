//
//  FixtureHouseworkBackend.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain

/// シナリオごとに独立した、家事の保存先
///
/// `HouseworkClient`・`HouseworkCommandClient`の境界で、保存した家事を手元に持ち、書き込みの失敗を制御する。
/// 家事の状態を変える関数は、サーバー（homete_backendの`docs/api.md`の「家事の状態を変える操作」）と同じ規則で
/// 検査し、手元の家事を書き換える。本物なら失敗する操作をシナリオで通さないため、サーバーの規則を変えたらここもそろえる。
/// `failed-precondition`は、サーバーと同じ理由のコード（`HouseworkErrorCode`）から、本物のClientと同じく
/// `DomainError.houseworkPreconditionFailed`でエラーにする。
/// - 完了・やらない: `expectedState`が今の状態と違えば`housework-state-mismatch`（`DomainError.houseworkChangedByOther`）。
///   同じ日・同じテンプレートの家事を新しく作ろうとしたら`template-housework-already-exists`（`DomainError.houseworkAlreadyRegistered`）
/// - 担当者の割合: 合計が100でない・0ptになる担当者がいれば`DomainError.other`（サーバーの`invalid-argument`）。
///   ポイントはサーバーと同じ最大剰余方式で計算する。担当者を省いたら呼んだ人だけに満額を配る
/// - 手伝った人の追加: 完了済みでなければ`housework-not-completed`、もとの担当者を外したら`DomainError.other`
/// - ありがとう: 完了済みで担当者に自分以外がいる家事だけに記録し、送り直しはコメント付きのときだけ書き直す
/// プロセスごと・シナリオごとに作り直すので、起動をまたいで残らない。
public actor FixtureHouseworkBackend {

    /// 保存している家事
    public private(set) var items: [HouseworkItem]
    /// 書き込んだ回数。CLI・行動テストが、書き込みがあったときだけ一覧を取り直すために使う
    public private(set) var writeCount = 0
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
            insertOrUpdateItemsHandler: { items, _, _ in
                try await self.write(items)
            },
            updateMemoHandler: { houseworkId, memo, _ in
                try await self.updateMemo(houseworkId, memo: memo)
            },
            createItemsHandler: { items, _ in
                try await self.write(items)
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
            fetchItemsHandler: { _, from, to in
                await self.items(from: from, to: to)
            }
        )
    }

    /// この保存先を使う`HouseworkCommandClient`
    public nonisolated var commandClient: HouseworkCommandClient {
        HouseworkCommandClient { commands, _ in
            try await self.complete(commands)
        } sendThanks: { houseworkIds, comment, _ in
            try await self.sendThanks(houseworkIds, comment: comment)
        } redo: { houseworkId, _ in
            try await self.redo(houseworkId)
        } addHelpers: { houseworkId, shares, _ in
            try await self.addHelpers(houseworkId, shares: shares)
        } returnToIncomplete: { houseworkIds, _ in
            try await self.update(houseworkIds) { $0.updateIncomplete() }
        } skip: { commands, _ in
            try await self.skip(commands)
        } request: { commands, requesteeId, _ in
            try await self.request(commands, requesteeId: requesteeId)
        } withdrawRequest: { houseworkIds, _ in
            try await self.withdrawRequest(houseworkIds)
        }
    }

}

private extension FixtureHouseworkBackend {

    /// 指定した期間の日付の家事。Firestoreと同じく、期間の外の家事は返さない
    func items(from: Date, to: Date) -> [HouseworkItem] {
        items.filter { (from ... to).contains($0.indexedDate.value) }
    }

    /// 完了にする。担当者を省いたら呼んだ人だけに満額を、割合を送ったら上乗せ後のポイントを配分する
    func complete(_ commands: [HouseworkCompletionCommand]) throws -> [HouseworkCompletionResult] {
        let bases = try prepare(commands.map { ($0.item, $0.expectedState) })
        let written = try zip(commands, bases).map { command, base in
            let totalPoint = command.effort.boostedPoint(base.point)
            let executors = try command.executors.map { try FixtureExecutorPoints.allocate(totalPoint, to: $0) }
                ?? [.solo(userId: callerId, point: totalPoint)]
            return base.updateCompleted(at: now, executors: executors, effort: command.effort)
        }
        try write(written)
        return written.map { .init(houseworkId: $0.id, executors: $0.executors) }
    }

    func skip(_ commands: [HouseworkSkipCommand]) throws {
        let bases = try prepare(commands.map { ($0.item, $0.expectedState) })
        try write(bases.map { $0.updateNotTodo() })
    }

    /// お願いする。未完了でない家事が1件でもあれば、どれもお願いしない（本物の関数と同じく全件成功か全件失敗）
    ///
    /// お願いし直すときは、最初にお願いした人を引き継ぐ
    func request(_ commands: [HouseworkRequestCommand], requesteeId: String) throws {
        guard requesteeId != callerId else { throw DomainError.other }
        try throwIfNotIncomplete(commands.map(\.item.id))
        let bases = try prepare(commands.map { ($0.item, .incomplete) })
        try write(bases.map { base in
            base.replacingRequest(HouseworkRequest(
                requesteeId: requesteeId,
                requesterId: callerId,
                requestedAt: now,
                originalRequesterId: base.request?.originalRequesterId
            ))
        })
    }

    /// お願いを取り下げる。お願いしていない家事はそのままにする
    func withdrawRequest(_ houseworkIds: [String]) throws {
        let stored = try houseworkIds.map { houseworkId in
            guard let stored = items.first(where: { $0.id == houseworkId }) else { throw DomainError.other }
            return stored
        }
        try throwIfNotIncomplete(houseworkIds)
        try write(stored.map { $0.replacingRequest(nil) })
    }

    /// 保存している家事に未完了でないものがあれば、本物の関数と同じ理由のコードで弾く
    func throwIfNotIncomplete(_ houseworkIds: [String]) throws {
        let stored = items.filter { houseworkIds.contains($0.id) }
        guard stored.allSatisfy({ $0.state == .incomplete }) else { throw preconditionFailed(.houseworkNotIncomplete) }
    }

    /// 書き換える前の家事をそろえ、前提の状態と、テンプレートの家事の重複を確かめる
    ///
    /// 保存している家事があればそれを、無ければ渡された家事から作る（今の状態は未完了とみなす）
    func prepare(_ targets: [(item: HouseworkItem, expectedState: HouseworkState)]) throws -> [HouseworkItem] {
        var created: [HouseworkItem] = []
        return try targets.map { target in
            if let stored = items.first(where: { $0.id == target.item.id }) {
                guard stored.state == target.expectedState else { throw preconditionFailed(.houseworkStateMismatch) }
                return stored
            }
            guard target.expectedState == .incomplete else { throw preconditionFailed(.houseworkStateMismatch) }
            if let templateId = target.item.templateHouseworkItemId,
               (items + created).contains(where: {
                   $0.templateHouseworkItemId == templateId && $0.indexedDate == target.item.indexedDate
               }) {
                throw preconditionFailed(.templateHouseworkAlreadyExists)
            }
            let item = target.item.updateCreatedAt(now)
            created.append(item)
            return item
        }
    }

    /// 今の合計ポイントを割合で配り直す
    func addHelpers(_ houseworkId: String, shares: [HouseworkExecutorShare]) throws -> [HouseworkExecutor] {
        guard let stored = items.first(where: { $0.id == houseworkId }) else { throw DomainError.other }
        guard stored.state == .completed else { throw preconditionFailed(.houseworkNotCompleted) }
        // もとの担当者は外せない
        let sharedIds = Set(shares.map(\.userId))
        guard stored.executors.allSatisfy({ sharedIds.contains($0.userId) }) else { throw DomainError.other }

        let executors = try FixtureExecutorPoints.allocate(stored.earnedPoint, to: shares)
        try write([stored.updateExecutors(executors)])
        return executors
    }

    func sendThanks(_ houseworkIds: [String], comment: String?) throws -> [HouseworkThanksCommandResult] {
        let comment = comment.flatMap { $0.isEmpty ? nil : $0 }
        var written: [HouseworkItem] = []
        let results = try houseworkIds.map { houseworkId -> HouseworkThanksCommandResult in
            guard let stored = items.first(where: { $0.id == houseworkId }) else { throw DomainError.other }
            guard stored.state == .completed,
                  stored.executors.contains(where: { $0.userId != callerId }) else { return .skipped }

            if let sent = stored.thanks[callerId] {
                // 送り直しは、書いたコメントを消さないよう、コメント付きのときだけ書き直す
                guard let comment else { return .skipped }
                written.append(stored.replacingThanks(.init(comment: comment, sentAt: sent.sentAt), of: callerId))
                return .updated
            }
            written.append(stored.replacingThanks(.init(comment: comment, sentAt: now), of: callerId))
            return .recorded
        }
        try write(written)
        return results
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
        guard stored.state == .completed else { throw preconditionFailed(.houseworkNotCompleted) }
        try write([stored.makeRedone(id: UUID().uuidString, at: now, executor: callerId)])
    }

    /// 保存している家事を書き換える。本物の関数と同じく、1件でも見つからなければどれも書かない
    func update(_ houseworkIds: [String], transform: (HouseworkItem) -> HouseworkItem) throws {
        let written = try houseworkIds.map { houseworkId in
            guard let stored = items.first(where: { $0.id == houseworkId }) else { throw DomainError.other }
            return transform(stored)
        }
        try write(written)
    }

    /// サーバーが`failed-precondition`で返す理由のコードを、本物のClientと同じくエラーにする
    func preconditionFailed(_ code: HouseworkErrorCode) -> DomainError {
        .houseworkPreconditionFailed(serverCode: code.rawValue, message: "")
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
        writeCount += 1
    }

}

private extension HouseworkItem {

    func replacingThanks(_ newThanks: HouseworkThanks, of senderId: String) -> Self {
        var thanks = thanks
        thanks[senderId] = newThanks
        return .init(
            id: id,
            indexedDate: indexedDate,
            title: title,
            point: point,
            state: state,
            executors: executors,
            effort: effort,
            executedAt: executedAt,
            templateHouseworkItemId: templateHouseworkItemId,
            thanks: thanks,
            createdAt: createdAt,
            memo: memo,
            postponedFrom: postponedFrom,
            postponedTo: postponedTo,
            images: images,
            request: request
        )
    }

    /// お願いを書き換える。書くのはサーバーだけなので、アプリの型には無い操作をここで持つ
    func replacingRequest(_ request: HouseworkRequest?) -> Self {
        .init(
            id: id,
            indexedDate: indexedDate,
            title: title,
            point: point,
            state: state,
            executors: executors,
            effort: effort,
            executedAt: executedAt,
            templateHouseworkItemId: templateHouseworkItemId,
            thanks: thanks,
            createdAt: createdAt,
            memo: memo,
            postponedFrom: postponedFrom,
            postponedTo: postponedTo,
            images: images,
            request: request
        )
    }

}

/// サーバー（homete_backendの`docs/api.md`の`HouseworkExecutor`）と同じ規則で、割合をポイントに換算する
///
/// 最大剰余方式。全員分を切り捨て、余りを小数部分の大きい人から1ptずつ配る。小数部分が同じなら配列の前の人を優先する。
/// 割合の合計が100でない、または0ptになる担当者がいれば`DomainError.other`（サーバーの`invalid-argument`）。
/// 配るポイントが0の家事だけ、1人で0ptを許す
enum FixtureExecutorPoints {

    static func allocate(_ totalPoint: Int, to shares: [HouseworkExecutorShare]) throws -> [HouseworkExecutor] {
        guard !shares.isEmpty,
              Set(shares.map(\.userId)).count == shares.count,
              shares.reduce(0, { $0 + $1.percentage }) == 100 else { throw DomainError.other }

        let products = shares.map { totalPoint * $0.percentage }
        var points = products.map { $0 / 100 }
        let leftover = totalPoint - points.reduce(0, +)
        let priority = products.indices.sorted { lhs, rhs in
            let lhsRemainder = products[lhs] % 100
            let rhsRemainder = products[rhs] % 100
            return lhsRemainder == rhsRemainder ? lhs < rhs : lhsRemainder > rhsRemainder
        }
        for index in priority.prefix(leftover) {
            points[index] += 1
        }
        let allowsZeroPoint = totalPoint == 0 && shares.count == 1
        guard allowsZeroPoint || points.allSatisfy({ $0 >= 1 }) else { throw DomainError.other }

        return zip(shares, points).map { .init(userId: $0.userId, percentage: $0.percentage, point: $1) }
    }

}
