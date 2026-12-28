//
//  HouseworkCommandClient.swift
//  LocalPackage
//

import Foundation

/// 家事の状態（状態・担当者・頑張り度・完了日時・ありがとう）を変える操作を、バックエンドの関数で行うClient
///
/// 状態を変えたときの同居人への通知と、ありがとうを促すLive Activityの更新はサーバーが関数の中で送る
/// （homete_backend の ADR-0075）。関数は書いた家事を返さないので、画面には家事のリスナーで反映する。
/// - Note: どの関数も全件成功か全件失敗のどちらかになる。オフラインでは呼べず`DomainError.noNetwork`を投げる。
///         家事の状態が操作の前提と合わなければ`DomainError.houseworkChangedByOther`、
///         同じ日・同じテンプレートの家事を同居人が先に登録していれば`DomainError.houseworkAlreadyRegistered`を投げる
public struct HouseworkCommandClient: Sendable {

    /// 家事を完了にする（`completehouseworks`）
    /// - Returns: サーバーが決めた担当者（`commands`と同じ順）
    public let complete: @Sendable (
        _ commands: [HouseworkCompletionCommand],
        _ cohabitantId: String
    ) async throws -> [HouseworkCompletionResult]
    /// 家事にありがとうを記録する（`sendhouseworkthanks`）
    /// - Parameter comment: 添えるコメント。コメントなしなら`nil`
    /// - Returns: 家事ごとの結果（`houseworkIds`と同じ順）
    public let sendThanks: @Sendable (
        _ houseworkIds: [String],
        _ comment: String?,
        _ cohabitantId: String
    ) async throws -> [HouseworkThanksCommandResult]
    /// 完了した家事を、もう一度やったものとして記録する（`redohousework`）
    public let redo: @Sendable (_ houseworkId: String, _ cohabitantId: String) async throws -> Void
    /// 完了した家事の担当者を入れ替える（`addhouseworkhelpers`）
    /// - Parameter executors: 担当者と割合。ポイントはサーバーが今の合計ポイントを配分する
    /// - Returns: サーバーが決めて書いた担当者
    public let addHelpers: @Sendable (
        _ houseworkId: String,
        _ executors: [HouseworkExecutorShare],
        _ cohabitantId: String
    ) async throws -> [HouseworkExecutor]
    /// 家事を未完了に戻す（`returnhouseworktoincomplete`）
    public let returnToIncomplete: @Sendable (_ houseworkIds: [String], _ cohabitantId: String) async throws -> Void
    /// 家事を「やらない」にする（`skiphousework`）
    public let skip: @Sendable (_ commands: [HouseworkSkipCommand], _ cohabitantId: String) async throws -> Void
    /// 家事を同居人にお願いする。お願い中の家事なら、お願いし直す（`requesthouseworks`。ADR-0087）
    /// - Parameter requesteeId: お願いする人。自分自身・メンバーでない人ならサーバーが弾く
    public let request: @Sendable (
        _ commands: [HouseworkRequestCommand],
        _ requesteeId: String,
        _ cohabitantId: String
    ) async throws -> Void
    /// 家事のお願いを取り下げる（`withdrawhouseworkrequests`）
    public let withdrawRequest: @Sendable (_ houseworkIds: [String], _ cohabitantId: String) async throws -> Void

    public init(
        complete: (@Sendable ([HouseworkCompletionCommand], String) async throws -> [HouseworkCompletionResult])? = nil,
        sendThanks: (@Sendable ([String], String?, String) async throws -> [HouseworkThanksCommandResult])? = nil,
        redo: (@Sendable (String, String) async throws -> Void)? = nil,
        addHelpers: (@Sendable (String, [HouseworkExecutorShare], String) async throws -> [HouseworkExecutor])? = nil,
        returnToIncomplete: (@Sendable ([String], String) async throws -> Void)? = nil,
        skip: (@Sendable ([HouseworkSkipCommand], String) async throws -> Void)? = nil,
        request: (@Sendable ([HouseworkRequestCommand], String, String) async throws -> Void)? = nil,
        withdrawRequest: (@Sendable ([String], String) async throws -> Void)? = nil
    ) {
        // デフォルト引数にクロージャを書くと、Xcode 26系のビルドで並列に呼ばれたときにasyncフレームが壊れて
        // クラッシュするため、nilを既定値にして本体で代入する
        self.complete = complete ?? { commands, _ in commands.map { .init(houseworkId: $0.item.id, executors: []) } }
        self.sendThanks = sendThanks ?? { houseworkIds, _, _ in houseworkIds.map { _ in .recorded } }
        self.redo = redo ?? { _, _ in }
        self.addHelpers = addHelpers ?? { _, _, _ in [] }
        self.returnToIncomplete = returnToIncomplete ?? { _, _ in }
        self.skip = skip ?? { _, _ in }
        self.request = request ?? { _, _, _ in }
        self.withdrawRequest = withdrawRequest ?? { _, _ in }
    }

}

public extension HouseworkCommandClient {

    static let previewValue = HouseworkCommandClient()

}
