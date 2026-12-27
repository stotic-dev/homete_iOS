//
//  HouseworkCommandUseCase.swift
//  LocalPackage
//

import Foundation

/// 家事の登録・完了・ありがとうの書き込みと、それに伴うAnalytics
///
/// アプリの画面（`HouseworkListStore`）と、アプリを開かずに実行するApp Intentの両方から呼ぶ。
/// 最新の家事を探すのは呼び出し側の責務にする。Storeはリスナーで受け取った家事を、Intentはサーバーから取り直した家事を渡す
/// （[ADR-0044](doc/adr/0044-app-intents-headless-usecase-and-title-keyed-entity.md)）。
/// 完了・ありがとうはバックエンドの関数で書き、同居人への通知もサーバーが送る（homete_backend の ADR-0075）。
public struct HouseworkCommandUseCase: Sendable {

    private let houseworkClient: HouseworkClient
    private let commandClient: HouseworkCommandClient
    private let analyticsClient: AnalyticsClient

    public init(
        houseworkClient: HouseworkClient,
        commandClient: HouseworkCommandClient,
        analyticsClient: AnalyticsClient
    ) {
        self.houseworkClient = houseworkClient
        self.commandClient = commandClient
        self.analyticsClient = analyticsClient
    }

    /// 家事をまとめて登録する
    /// - Note: 一括書き込みのため、全件成功か全件失敗かのどちらかになる。
    ///         登録を同居人へは通知しない。家事のステータスに関わる通知は、ふりかえり通知だけにしている。
    ///         Analyticsは既存の指標の意味を保つため、家事1件につき1イベント送る
    /// - Parameters:
    ///   - createdAt: 作成日時。まとめて登録した家事は同時に作られたものとして扱い、作成日時を揃える
    ///   - memoLimitPolicy: 入力したメモの上限の判定に使う、操作している本人のプラン
    ///   - onWritten: 書き込みがサーバーに届いたときに呼ぶ
    /// - Throws: 入力したメモが上限を超えている場合は`HouseworkMemoError.limitExceeded`（1件も書き込まない）
    public func register(
        newItems: [NewHouseworkEntry],
        createdAt: Date,
        cohabitantId: String,
        step: HouseworkAnalyticsStep,
        memoLimitPolicy: HouseworkMemoLimitPolicy,
        onWritten: @Sendable () -> Void = {}
    ) async throws {
        guard !newItems.isEmpty else { return }
        do {
            for entry in newItems {
                try entry.validateMemo(limitPolicy: memoLimitPolicy)
            }
            // 新しく作る家事なので、画像の参照も書く
            try await houseworkClient.createItems(
                newItems.map { $0.item.updateCreatedAt(createdAt) },
                cohabitantId
            )
        } catch {
            logRegistered(newItems, step: step, isSuccess: false)
            throw error
        }
        onWritten()
        logRegistered(newItems, step: step, isSuccess: true)
    }

    /// 家事を完了にする
    ///
    /// 同居人への完了通知（今日の家事なら1日1回。コメントを添えたときは毎回）はサーバーが送る。
    /// - Parameters:
    ///   - current: 完了にする家事。登録済みの家事なら、呼び出し側が見つけた最新の記録を渡す
    ///   - reporterId: 完了にした人。Analyticsで、代わりに記録したかを分けるのに使う
    ///   - executors: 担当者と割合。`nil`ならサーバーが、呼び出した人だけを担当者にして満額を配分する
    ///   - effort: 頑張り度
    ///   - comment: 完了通知に添えるコメント。空なら添えない
    /// - Returns: サーバーが決めた担当者（ポイントを含む）
    @discardableResult
    public func complete( // swiftlint:disable:this function_parameter_count
        current: HouseworkItem,
        reporterId: String,
        executors: [HouseworkExecutorShare]?,
        effort: HouseworkEffort,
        comment: String,
        cohabitantId: String,
        isRegistered: Bool,
        step: HouseworkAnalyticsStep
    ) async throws -> [HouseworkExecutor] {
        let executorType = HouseworkAnalyticsExecutorType(
            executorIds: executors?.map(\.userId) ?? [],
            reporterId: reporterId
        )
        // お願いされていた家事を、お願いされた人が済ませたか（ADR-0087）
        let requestRole = current.request.map { request -> HouseworkRequestAnalyticsRole in
            request.requesteeId == reporterId ? .requestee : .other
        }
        let analyticsAction = { (isSuccess: Bool) -> HouseworkAnalyticsAction in
            .complete(
                step: step,
                executorType: executorType,
                effort: effort,
                isSuccess: isSuccess,
                requestRole: requestRole
            )
        }
        let results: [HouseworkCompletionResult]
        do {
            results = try await commandClient.complete(
                [.init(
                    item: current,
                    isRegistered: isRegistered,
                    executors: executors,
                    effort: effort,
                    comment: comment
                )],
                cohabitantId
            )
        } catch {
            analyticsClient.log(.housework(analyticsAction(false)))
            throw error
        }
        analyticsClient.log(.housework(analyticsAction(true)))
        return results.first?.executors ?? []
    }

    /// 完了した家事に「ありがとう」を記録する
    ///
    /// 1人が1つの家事に送れるありがとうは1件で、送信済みの家事に対して呼ぶとコメントの編集になる（最初に送った日時は変えない）。
    /// 同居人への通知（コメントが初めて付いたときだけ）はサーバーが送る。
    /// - Parameters:
    ///   - current: ありがとうを送る家事。呼び出し側が見つけた最新の記録を渡す
    ///   - comment: 添えるコメント。コメントなしで送る場合は`nil`
    /// - Returns: この家事に初めてありがとうを記録したかどうか。コメントの書き足し・編集だった場合や、
    ///   未完了に戻されていたなどで何も記録しなかった場合は`false`
    @discardableResult
    public func sendThanks(
        current: HouseworkItem,
        senderId: String,
        comment: String?,
        cohabitantId: String,
        step: HouseworkAnalyticsStep
    ) async throws -> Bool {
        try await sendThanksResult(
            current: current,
            senderId: senderId,
            comment: comment,
            cohabitantId: cohabitantId,
            step: step
        ) == .recorded
    }

    /// `sendThanks(current:senderId:comment:cohabitantId:step:)`と同じく記録し、サーバーが何をしたかを返す
    ///
    /// 応答を待たずに画面へ出したありがとうを、サーバーが記録しなかった（`skipped`）ときに取り消すのに使う
    public func sendThanksResult(
        current: HouseworkItem,
        senderId: String,
        comment: String?,
        cohabitantId: String,
        step: HouseworkAnalyticsStep
    ) async throws -> HouseworkThanksCommandResult {
        // 記録できるか（完了済みか・送り直しか）はサーバーが判断し、記録しなければ`skipped`を返す。
        // 手元の記録は、失敗したときのAnalyticsで送信か編集かを分けるのにだけ使う
        let currentThanks = current.thanks[senderId]

        let result: HouseworkThanksCommandResult
        do {
            result = try await commandClient.sendThanks([current.id], comment, cohabitantId).first ?? .skipped
        } catch {
            let isEditing = currentThanks != nil
            analyticsClient.log(.housework(thanksAnalyticsAction(isEditing: isEditing, step: step, isSuccess: false)))
            throw error
        }
        switch result {
        case .recorded:
            analyticsClient.log(.housework(thanksAnalyticsAction(isEditing: false, step: step, isSuccess: true)))

        case .updated:
            analyticsClient.log(.housework(thanksAnalyticsAction(isEditing: true, step: step, isSuccess: true)))

        case .skipped:
            break
        }
        return result
    }

}

private extension HouseworkCommandUseCase {

    func logRegistered(_ entries: [NewHouseworkEntry], step: HouseworkAnalyticsStep, isSuccess: Bool) {
        for entry in entries {
            analyticsClient.log(.housework(.register(step: step, source: entry.source, isSuccess: isSuccess)))
        }
    }

    func thanksAnalyticsAction(
        isEditing: Bool,
        step: HouseworkAnalyticsStep,
        isSuccess: Bool
    ) -> HouseworkAnalyticsAction {
        isEditing
            ? .editThanks(step: step, isSuccess: isSuccess)
            : .sendThanks(step: step, isSuccess: isSuccess)
    }

}
