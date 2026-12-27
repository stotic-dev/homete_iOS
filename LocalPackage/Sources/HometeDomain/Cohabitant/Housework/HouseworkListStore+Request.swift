//
//  HouseworkListStore+Request.swift
//  LocalPackage
//

import Foundation

/// 家事を同居人にお願いする・取り下げる（ADR-0087）
///
/// お願いの書き込みと、お願いされた人・お願いした人への通知はサーバーが関数の中で行う。1件ずつでも、まとめてでも
/// 1回の関数の呼び出しで反映し、全件成功か全件失敗のどちらかにする。未完了でない家事が混ざっていればサーバーが弾く。
public extension HouseworkListStore {

    /// 家事をお願いする。お願い中の家事なら、お願いし直す
    ///
    /// まだ登録されていない（テンプレートから出している）家事は、サーバーがドキュメントを作ってからお願いする。
    /// - Parameters:
    ///   - requesteeId: お願いする人。自分自身にはお願いできない
    ///   - operatorId: 操作した人。Analyticsで、お願いとの関係を分けるのに使う
    ///   - justRegistered: 登録したばかりで、まだリスナーで届いていない家事か（家事を追加する画面）。
    ///     `true`なら一覧に無くても登録済みとして送る。サーバーにドキュメントを作り直させないため
    func request(
        targets: [HouseworkItem],
        requesteeId: String,
        operatorId: String,
        cohabitantId: String,
        step: HouseworkRequestAnalyticsStep,
        justRegistered: Bool = false
    ) async throws {
        let commands = justRegistered
            ? targets.map { HouseworkRequestCommand(item: $0, isRegistered: true) }
            : bulkTargets(targets).map { HouseworkRequestCommand(item: $0, isRegistered: $1) }
        guard let first = commands.first else { return }

        // まとめてお願いしたときは、1件でもお願いしていない家事があれば「お願いした」として数える。
        // お願いし直したときの関係は、1件目の家事の、お願いし直す前のお願いで決める
        let previousRequest = commands.allSatisfy { $0.item.request != nil } ? first.item.request : nil
        let analyticsAction = { (isSuccess: Bool) in
            HouseworkRequestAnalyticsAction(
                kind: previousRequest == nil ? .request : .reassign,
                step: step,
                role: previousRequest.map { .init(request: $0, operatorId: operatorId) } ?? .requester,
                isSuccess: isSuccess
            )
        }
        let client = houseworkCommandClient
        try await runRequest(targets, cohabitantId: cohabitantId, analyticsAction: analyticsAction) {
            try await client.request(commands, requesteeId, cohabitantId)
        }
    }

    /// 家事のお願いを取り下げる
    /// - Note: お願いしていない家事（同居人が先に取り下げた家事を含む）は送らない
    /// - Parameter operatorId: 操作した人。Analyticsで、お願いとの関係を分けるのに使う
    func withdrawRequest(
        targets: [HouseworkItem],
        operatorId: String,
        cohabitantId: String,
        step: HouseworkRequestAnalyticsStep
    ) async throws {
        let requested = bulkTargets(targets).compactMap { current, isRegistered -> (HouseworkItem, HouseworkRequest)? in
            guard isRegistered, let request = current.request else { return nil }
            return (current, request)
        }
        guard let first = requested.first else { return }

        let analyticsAction = { (isSuccess: Bool) in
            HouseworkRequestAnalyticsAction(
                kind: .withdraw,
                step: step,
                role: .init(request: first.1, operatorId: operatorId),
                isSuccess: isSuccess
            )
        }
        let client = houseworkCommandClient
        try await runRequest(requested.map(\.0), cohabitantId: cohabitantId, analyticsAction: analyticsAction) {
            try await client.withdrawRequest(requested.map(\.0.id), cohabitantId)
        }
    }

}

private extension HouseworkListStore {

    /// お願いの関数を呼び、Analyticsを1回だけ送る。まとめて操作したときだけ件数を載せる
    func runRequest(
        _ targets: [HouseworkItem],
        cohabitantId: String,
        analyticsAction: (Bool) -> HouseworkRequestAnalyticsAction,
        operation: @escaping @MainActor @Sendable () async throws -> Void
    ) async throws {
        try ensureCanSend(targets)
        let itemCount = targets.count > 1 ? targets.count : nil
        do {
            // 楽観的に出した変更（未完了に戻すなど）より先に届くと、サーバーは前の状態の家事として弾く
            try await runAfterPreviousCommands {
                try await self.reloadingIfChangedByOther(targets, cohabitantId: cohabitantId, operation)
            }
        } catch {
            analyticsClient.log(.houseworkRequest(analyticsAction(false), itemCount: itemCount))
            throw error
        }
        analyticsClient.log(.houseworkRequest(analyticsAction(true), itemCount: itemCount))
        await reloadUnobservedDays(of: targets, cohabitantId: cohabitantId)
    }

}
