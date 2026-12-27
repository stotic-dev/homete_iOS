//
//  HouseworkListStore.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/09/27.
//

import Foundation
import Observation

@MainActor
@Observable
public final class HouseworkListStore {

    /// 画面に出す家事。リスナーで受け取ったサーバーの家事に、応答を待っている操作の変更を重ねたもの
    public private(set) var items: StoredAllHouseworkList
    /// リスナーで受け取ったサーバーの家事
    private var serverItems: StoredAllHouseworkList
    /// 応答を待たずに画面に出している変更（`HouseworkPendingChanges`）
    private var pendingChanges = HouseworkPendingChanges()
    private var nextOperationId: HouseworkPendingChanges.OperationID = 0
    /// 最後に積んだ関数の呼び出し。関数は1つずつ、操作した順に呼ぶ
    private var lastCommand: Task<Void, Never>?
    /// 家事のスナップショットリスナーの購読状態
    public private(set) var loadState: ListenerLoadState = .loading
    private let calendar: Calendar
    private let now: @MainActor @Sendable () -> Date
    private let idGenerator: @MainActor @Sendable () -> String
    /// 最後にふりかえり通知へ反映した「日付と、その日に完了した家事の件数」
    /// - Note: スナップショットは家事が1件変わるたびに届くため、結果が変わったときだけ予約し直す。
    ///         件数で見るのは、1日1回の制限を外している間（デバッグ用）に完了のたびに予約を積むため
    private var lastReminderSyncState: DailyCompletionReminderSyncState?
    /// 最後にOSへ読み直してもらった「日付と、その日の家事の名前ごとの状態」
    /// - Note: 曜日でテンプレートの家事が変わるため、名前が同じでも日付が変わったら読み直してもらう
    private var lastHouseworkTitlesState: HouseworkTitlesState?

    private let houseworkClient: HouseworkClient
    private let houseworkCommandClient: HouseworkCommandClient
    private let networkStatusClient: NetworkStatusClient
    private let houseworkManager: HouseworkManager
    private let analyticsClient: AnalyticsClient
    private let dailyCompletionReminderUseCase: DailyCompletionReminderUseCase
    private let commandUseCase: HouseworkCommandUseCase
    private let imageUseCase: HouseworkImageUseCase
    private let intentDonationClient: IntentDonationClient

    private let houseworkListObserveKey = "houseworkListObserveKey"

    public init(
        houseworkClient: HouseworkClient = .previewValue,
        houseworkCommandClient: HouseworkCommandClient = .previewValue,
        networkStatusClient: NetworkStatusClient = .previewValue,
        houseworkImageClient: HouseworkImageClient = .previewValue,
        houseworkManager: HouseworkManager = .init(houseworkClient: .previewValue),
        analyticsClient: AnalyticsClient = .previewValue,
        dailyCompletionReminderUseCase: DailyCompletionReminderUseCase = .init(client: .previewValue),
        intentDonationClient: IntentDonationClient = .previewValue,
        calendar: Calendar = .autoupdatingCurrent,
        now: @escaping @MainActor @Sendable () -> Date = { .now },
        items: [DailyHouseworkList] = [],
        idGenerator: @escaping @MainActor @Sendable () -> String = { UUID().uuidString }
    ) {
        self.houseworkClient = houseworkClient
        self.houseworkCommandClient = houseworkCommandClient
        self.networkStatusClient = networkStatusClient
        self.houseworkManager = houseworkManager
        self.analyticsClient = analyticsClient
        self.dailyCompletionReminderUseCase = dailyCompletionReminderUseCase
        self.intentDonationClient = intentDonationClient
        self.calendar = calendar
        self.now = now
        self.idGenerator = idGenerator
        serverItems = .init(value: items)
        self.items = .init(value: items)
        commandUseCase = .init(
            houseworkClient: houseworkClient,
            commandClient: houseworkCommandClient,
            analyticsClient: analyticsClient
        )
        imageUseCase = .init(
            houseworkClient: houseworkClient,
            imageClient: houseworkImageClient,
            analyticsClient: analyticsClient
        )

        Task {
            await startObserving()
        }
    }

    /// 家事を完了にする
    ///
    /// 書き込み・Analyticsの詳細は`HouseworkCommandUseCase.complete`を参照。
    /// 手元の家事は画面を開いた時点のものなので、登録済みの家事は画面に出している最新の家事に当てる。
    /// 応答を待たずに、完了にした家事を画面に出す（担当者のポイントはサーバーと同じ規則で手元で出す）。
    /// 同じ家事をSiriやロック画面で提案してもらえるようドネーションする。
    /// - Parameter executors: 担当者と割合。`nil`ならサーバーが、呼び出した人だけを担当者にして満額を配分する
    /// - Returns: サーバーが決めた担当者（ポイントを含む）
    @discardableResult
    // swiftlint:disable:next function_parameter_count
    public func complete(
        target: HouseworkItem,
        reporter: Account,
        executors: [HouseworkExecutorShare]?,
        effort: HouseworkEffort,
        comment: String,
        cohabitantId: String,
        isRegistered: Bool,
        step: HouseworkAnalyticsStep
    ) async throws -> [HouseworkExecutor] {
        try ensureCanSend([target])
        let current = isRegistered ? items.item(target) ?? target : target
        let completed = completedItem(
            current,
            reporterId: reporter.id,
            executors: executors,
            effort: effort,
            isRegistered: isRegistered
        )
        let savedExecutors = try await runOptimistically(.replacing([completed])) { [commandUseCase] in
            var savedExecutors: [HouseworkExecutor] = []
            try await self.reloadingIfChangedByOther([target], cohabitantId: cohabitantId) {
                savedExecutors = try await commandUseCase.complete(
                    current: current,
                    reporterId: reporter.id,
                    executors: executors,
                    effort: effort,
                    comment: comment,
                    cohabitantId: cohabitantId,
                    isRegistered: isRegistered,
                    step: step
                )
            }
            return savedExecutors
        }
        await reloadUnobservedDays(of: [target], cohabitantId: cohabitantId)
        intentDonationClient.donateCompleteHousework(target.title)
        return savedExecutors
    }

    /// 完了した家事を、もう一度やったものとして記録する
    ///
    /// 元の家事は変えずに、同じ日・同じ内容で、操作した人が担当した完了済みの家事をサーバーが新しく登録する。
    /// 同居人への完了通知は、家事を完了にしたときと同じくサーバーが送る。
    /// 応答を待たずに、操作した人が担当した家事を仮のIDで画面に足す。
    /// - Parameter reporter: 操作した人。サーバーはこの人を担当者にする
    public func redo(
        target: HouseworkItem,
        reporter: Account,
        cohabitantId: String,
        step: HouseworkAnalyticsStep
    ) async throws {
        try ensureCanSend([target])
        let redone = target.makeRedone(id: idGenerator(), at: now(), executor: reporter.id)
        do {
            try await runOptimistically(.inserting(redone)) { [houseworkCommandClient] in
                try await houseworkCommandClient.redo(target.id, cohabitantId)
            }
        } catch {
            analyticsClient.log(.housework(.redo(step: step, isSuccess: false)))
            throw error
        }
        analyticsClient.log(.housework(.redo(step: step, isSuccess: true)))
        await reloadUnobservedDays(of: [target], cohabitantId: cohabitantId)
    }

    /// 完了した家事に手伝った人を足す
    ///
    /// 家事の合計ポイントは変えず、担当者とポイントの配分だけを入れ替える。完了日時・頑張り度・
    /// ありがとうは変えない。同居人への通知は送らない（家事のステータスに関わる通知はふりかえり通知だけ）。
    /// - Parameter executors: 入れ替える担当者と割合。ポイントはサーバーが今の合計ポイントを配分する
    public func addHelpers(
        target: HouseworkItem,
        executors: [HouseworkExecutorShare],
        cohabitantId: String,
        step: HouseworkAnalyticsStep
    ) async throws {
        try ensureCanSend([target])
        let current = items.item(target) ?? target
        // 画面には、今の合計ポイントをサーバーと同じ規則で配分した担当者を先に出す
        let helped = current.updateExecutors(
            HouseworkExecutorShare.executors(executors, totalPoint: current.earnedPoint)
        )
        // 完了済みか（画面を開いている間に未完了へ戻されていないか）はサーバーが判断し、
        // 違えば`DomainError.houseworkChangedByOther`を投げるので、画面で同居人が先に変えたことを伝える
        do {
            // 割合だけを送り、サーバーが今の合計ポイントを配分する。画面を開いている間に同居人が完了をやり直して
            // 合計が変わっていても、家事の合計ポイントは増減しない
            try await runOptimistically(.replacing([helped])) { [houseworkCommandClient] in
                try await self.reloadingIfChangedByOther([target], cohabitantId: cohabitantId) {
                    _ = try await houseworkCommandClient.addHelpers(target.id, executors, cohabitantId)
                }
            }
        } catch {
            analyticsClient.log(.housework(.addHelper(step: step, isSuccess: false)))
            throw error
        }
        analyticsClient.log(.housework(.addHelper(step: step, isSuccess: true)))
        await reloadUnobservedDays(of: [target], cohabitantId: cohabitantId)
    }

    /// 完了した家事に「ありがとう」を記録する
    ///
    /// 判定と書き込みの詳細は`HouseworkCommandUseCase.sendThanks`を参照。
    /// 手元の家事は画面を開いた時点のものなので、リスナーで受け取った最新の記録を見て判断する。
    /// 初めてありがとうを記録したときは、Siriやロック画面で提案してもらえるようドネーションする（コメントの編集ではしない）。
    /// - Parameter comment: 添えるコメント。コメントなしで送る場合は`nil`
    /// - Returns: この家事に初めてありがとうを記録したかどうか
    @discardableResult
    public func sendThanks(
        target: HouseworkItem,
        sender: Account,
        comment: String?,
        cohabitantId: String,
        step: HouseworkAnalyticsStep
    ) async throws -> Bool {
        try ensureCanSend([target])
        let current = items.item(target) ?? target
        // サーバーが記録しないと分かっている家事（完了していない・担当者が自分だけなど）は、画面も変えない
        let thanked = current.recordingThanks(from: sender.id, comment: comment, at: now())
        let result = try await runOptimistically(.replacing(thanked.map { [$0] } ?? [])) { [commandUseCase] in
            try await commandUseCase.sendThanksResult(
                current: current,
                senderId: sender.id,
                comment: comment,
                cohabitantId: cohabitantId,
                step: step
            )
        } skippedIds: { result in
            // サーバーが記録しなかった（手元と違い、未完了に戻されていたなど）ら、出したありがとうを取り消す
            result == .skipped ? [current.id] : []
        }
        let isFirstThanks = result == .recorded
        await reloadUnobservedDays(of: [current], cohabitantId: cohabitantId)
        if isFirstThanks {
            intentDonationClient.donateSendThanks()
        }
        return isFirstThanks
    }

    /// 家事を未完了に戻す。応答を待たずに、未完了にした家事を画面に出す
    public func returnToIncomplete(
        target: HouseworkItem,
        cohabitantId: String,
        step: HouseworkAnalyticsStep
    ) async throws {
        try ensureCanSend([target])
        let current = items.item(target) ?? target
        do {
            try await runOptimistically(.replacing([current.updateIncomplete()])) { [houseworkCommandClient] in
                try await houseworkCommandClient.returnToIncomplete([target.id], cohabitantId)
            }
        } catch {
            analyticsClient.log(.housework(.returnIncomplete(step: step, isSuccess: false)))
            throw error
        }
        analyticsClient.log(.housework(.returnIncomplete(step: step, isSuccess: true)))
        await reloadUnobservedDays(of: [target], cohabitantId: cohabitantId)
    }

    /// 家事を「やらない」にする。応答を待たずに、「やらない」にした家事を画面に出す
    /// - Parameter isRegistered: `false`（テンプレートから出している家事）なら、サーバーがドキュメントを作る
    public func remove(
        target: HouseworkItem,
        cohabitantId: String,
        isRegistered: Bool,
        step: HouseworkAnalyticsStep
    ) async throws {
        try ensureCanSend([target])
        // 手元の家事は画面を開いた時点のものなので、画面に出している最新の家事の状態を前提として送る
        let current = isRegistered ? items.item(target) ?? target : target
        let skipped = newDocumentIfNeeded(current.updateNotTodo(), isRegistered: isRegistered)
        do {
            try await runOptimistically(.replacing([skipped])) { [houseworkCommandClient] in
                try await self.reloadingIfChangedByOther([target], cohabitantId: cohabitantId) {
                    try await houseworkCommandClient.skip(
                        [.init(item: current, isRegistered: isRegistered)],
                        cohabitantId
                    )
                }
            }
        } catch {
            analyticsClient.log(.housework(.delete(step: step, isSuccess: false)))
            throw error
        }
        analyticsClient.log(.housework(.delete(step: step, isSuccess: true)))
        await reloadUnobservedDays(of: [target], cohabitantId: cohabitantId)
    }

}

// MARK: - メモ・前の期間の取得

public extension HouseworkListStore {

    /// 家事のメモ（テキスト・チェックリストの項目）を保存する
    ///
    /// メモの追加・更新は同居人に通知しない。
    /// - Parameter limitPolicy: 上限の判定に使う、操作している本人のプラン
    /// - Throws: 画面を開いている間に同居人が完了・「やらない」にして、メモを編集できなくなっていた場合は
    ///           `HouseworkMemoError.notEditable`。上限を超えている場合は`HouseworkMemoError.limitExceeded`
    func updateMemo(
        target: HouseworkItem,
        memo: HouseworkMemo,
        cohabitantId: String,
        isRegistered: Bool,
        step: HouseworkAnalyticsStep,
        limitPolicy: HouseworkMemoLimitPolicy
    ) async throws {
        do {
            try await saveMemo(
                target: target,
                cohabitantId: cohabitantId,
                isRegistered: isRegistered,
                limitPolicy: limitPolicy
            ) { current in
                memo.mergingCheckState(from: current.memo)
            }
        } catch {
            analyticsClient.log(.housework(.editMemo(step: step, isSuccess: false)))
            throw error
        }
        analyticsClient.log(.housework(.editMemo(step: step, isSuccess: true)))
    }

    /// メモのチェックリストの項目のチェックを切り替えて保存する
    ///
    /// 同居人が同時に別の項目をチェックしたときに消しにくくするため、リスナーで受け取った最新のメモに対して切り替える。
    /// 読んでから書くまでの間に同居人が書いた分は上書きしうる。
    /// - Throws: メモを編集できなくなっていた場合は`HouseworkMemoError.notEditable`
    func toggleMemoChecklistItem(
        target: HouseworkItem,
        itemId: HouseworkMemoChecklistItem.ID,
        cohabitantId: String,
        isRegistered: Bool,
        limitPolicy: HouseworkMemoLimitPolicy
    ) async throws {
        try await saveMemo(
            target: target,
            cohabitantId: cohabitantId,
            isRegistered: isRegistered,
            limitPolicy: limitPolicy
        ) { current in
            (current.memo ?? .empty).toggled(itemId)
        }
    }

    /// 取得済みの期間より前の家事を、3ヶ月分追加で取得する
    ///
    /// 取得した家事は購読中のストリーム経由で`items`に反映される。
    /// - Returns: 追加で取得した家事の件数。失敗した場合などは`nil`
    func fetchOlderPeriod(cohabitantId: String) async -> Int? {
        await houseworkManager.fetchOlderPeriod(
            months: Self.olderPeriodMonths,
            cohabitantId: cohabitantId,
            calendar: calendar
        )
    }

}

private extension HouseworkListStore {

    /// `fetchOlderPeriod`で1回に取得する月数
    static var olderPeriodMonths: Int {
        3
    }

}

// MARK: - 別の日へまわす

/// `idGenerator`・`now`・`calendar`を使うため、クラスと同じファイルに置く
public extension HouseworkListStore {

    /// 未完了の家事を別の日へまわす
    ///
    /// 書き込む家事の決め方は`HouseworkPostponePlan`を参照。元の日の記録とまわす先の家事は1回の`WriteBatch`で書き込む。
    /// 同居人への通知は送らない（家事のステータスに関わる通知はふりかえり通知だけ）。
    /// 手元の家事は画面を開いた時点のものなので、登録済みの家事はリスナーで受け取った最新の記録で判断する。
    /// - Parameters:
    ///   - templateContext: まわす先の日にテンプレートから出る家事を探すのに使う
    /// - Returns: まわした結果。画面を開いている間に同居人が完了・「やらない」にしていて、まわさなかったときは`nil`
    @discardableResult
    func postpone( // swiftlint:disable:this function_parameter_count
        target: HouseworkItem,
        isRegistered: Bool,
        to destination: Date,
        templateContext: HouseworkTemplateContext,
        cohabitantId: String,
        step: HouseworkAnalyticsStep
    ) async throws -> HouseworkPostponePlan.Outcome? {
        let current = isRegistered ? items.item(target) ?? target : target
        guard current.state == .incomplete,
              isRegistered || !hasRegisteredTemplateRecord(of: target) else { return nil }

        let plan = postponePlan(
            target: current,
            isRegistered: isRegistered,
            to: destination,
            templateContext: templateContext
        )
        do {
            try await houseworkClient.insertOrUpdateItems(plan.writes, cohabitantId, plan.writesRequest)
        } catch {
            analyticsClient.log(.housework(.postpone(step: step, outcome: plan.outcome, isSuccess: false)))
            throw error
        }
        analyticsClient.log(.housework(.postpone(step: step, outcome: plan.outcome, isSuccess: true)))
        return plan.outcome
    }

    /// テンプレートから出している家事と同じテンプレートの記録が、その日にすでに登録されているか
    ///
    /// 画面を開いている間に同居人が完了・「やらない」にすると、テンプレートの家事は別のIDで登録される。
    /// そのまま元の日の記録を書くと、同じテンプレートの記録が2件になるため、まわさずに返す判定に使う。
    private func hasRegisteredTemplateRecord(of target: HouseworkItem) -> Bool {
        guard let templateItemId = target.templateHouseworkItemId else { return false }

        return items.value
            .first { $0.metaData.indexedDate == target.indexedDate }?
            .items
            .contains { $0.templateHouseworkItemId == templateItemId } ?? false
    }

    /// 家事を別の日へまわしたときに書き込む家事と結果を、書き込まずに返す
    ///
    /// まわす先に同じ名前の家事があるかを、書き込む前に確かめるのに使う。
    func postponePlan(
        target: HouseworkItem,
        isRegistered: Bool,
        to destination: Date,
        templateContext: HouseworkTemplateContext
    ) -> HouseworkPostponePlan {
        .make(
            target: target,
            isRegistered: isRegistered,
            destination: destination,
            storedItems: items,
            templateContext: templateContext,
            now: now(),
            calendar: calendar,
            newItemId: idGenerator()
        )
    }

}

// MARK: - 登録

/// `imageUseCase`・`commandUseCase`・`now`を使うため、クラスと同じファイルに置く
public extension HouseworkListStore {

    /// 家事をまとめて登録する
    ///
    /// 書き込み・Analyticsの詳細は`HouseworkCommandUseCase.register`を参照。
    /// 画像を添えた家事は、画像を上げてから家事を書き込む。家事の書き込みに失敗したら、上げた画像を消す（ADR-0067）。
    /// - Parameters:
    ///   - memoLimitPolicy: 入力したメモの上限の判定に使う、操作している本人のプラン
    ///   - imagePolicy: 画像を添えられるかの判定に使う、操作している本人のプラン
    ///   - uploaderId: 画像を添えた人（操作している本人）のユーザーID
    /// - Throws: 入力したメモが上限を超えている場合は`HouseworkMemoError.limitExceeded`、画像を添えられない場合は
    ///           `HouseworkImageError`（どちらも1件も書き込まない）
    func register( // swiftlint:disable:this function_parameter_count
        newItems: [NewHouseworkEntry],
        cohabitantId: String,
        step: HouseworkAnalyticsStep,
        memoLimitPolicy: HouseworkMemoLimitPolicy,
        imagePolicy: HouseworkImagePolicy,
        uploaderId: String
    ) async throws {
        let commandUseCase = commandUseCase
        let createdAt = now()
        // メモが上限を超えているなら、画像を上げる前に弾く。書き込みとAnalyticsは画像なしの登録と同じ扱いにする
        guard newItems.allSatisfy({ (try? $0.validateMemo(limitPolicy: memoLimitPolicy)) != nil }) else {
            try await commandUseCase.register(
                newItems: newItems,
                createdAt: createdAt,
                cohabitantId: cohabitantId,
                step: step,
                memoLimitPolicy: memoLimitPolicy
            )
            return
        }
        try await imageUseCase.register(
            newItems,
            cohabitantId: cohabitantId,
            uploaderId: uploaderId,
            policy: imagePolicy,
            step: step
        ) { entries in
            try await commandUseCase.register(
                newItems: entries,
                createdAt: createdAt,
                cohabitantId: cohabitantId,
                step: step,
                memoLimitPolicy: memoLimitPolicy
            )
        }
    }

}

// MARK: - 画像

/// `imageUseCase`・`now`を使うため、クラスと同じファイルに置く
public extension HouseworkListStore {

    /// 家事に画像を添える
    ///
    /// 書き込む順番とAnalyticsの詳細は`HouseworkImageUseCase`を参照。
    /// - Parameters:
    ///   - uploads: 縮小・圧縮した画像。今ある画像の後ろに並べる
    ///   - uploaderId: 操作している本人のユーザーID
    ///   - policy: 判定に使う、操作している本人のプラン
    /// - Throws: 画面を開いている間に同居人が完了・「やらない」にしていた場合は`HouseworkImageError.notEditable`。
    ///           プラン・枚数の条件を満たさない場合も`HouseworkImageError`（どちらも何も書き込まない）
    func addImages( // swiftlint:disable:this function_parameter_count
        _ uploads: [HouseworkImageUpload],
        target: HouseworkItem,
        cohabitantId: String,
        isRegistered: Bool,
        uploaderId: String,
        policy: HouseworkImagePolicy,
        step: HouseworkAnalyticsStep
    ) async throws {
        // 手元の家事は画面を開いた時点のものなので、リスナーで受け取った最新の状態を見て判断する
        let current = isRegistered ? items.item(target) ?? target : target
        try await imageUseCase.add(
            uploads,
            to: current,
            isRegistered: isRegistered,
            cohabitantId: cohabitantId,
            uploaderId: uploaderId,
            policy: policy,
            now: now(),
            step: step
        )
    }

    /// 家事に添えた画像を1枚消す
    ///
    /// 家事の状態に関係なく消せる。消せるのはプレミアムプランの人と、その画像を追加した人。
    /// - Parameters:
    ///   - userId: 操作している本人のユーザーID
    ///   - policy: 判定に使う、操作している本人のプラン
    /// - Throws: 消せない画像なら`HouseworkImageError.notDeletable`（何も書き込まない）
    func removeImage( // swiftlint:disable:this function_parameter_count
        _ imageId: HouseworkImage.ID,
        target: HouseworkItem,
        cohabitantId: String,
        userId: String,
        policy: HouseworkImagePolicy,
        step: HouseworkAnalyticsStep
    ) async throws {
        try await imageUseCase.remove(
            imageId,
            from: items.item(target) ?? target,
            cohabitantId: cohabitantId,
            userId: userId,
            policy: policy,
            step: step
        )
    }

}

// MARK: - 複数選択の一括操作

/// 複数選択で選んだ家事への一括操作
///
/// 1回の関数の呼び出しでまとめて反映し、全件成功か全件失敗のどちらかにする。1件ずつ呼ぶと、途中で失敗したときに
/// 一部の家事にだけ反映されてしまうため。未登録かどうかと前提として送る状態は、呼ぶ前にリスナーで受け取った
/// 最新の記録で全件分そろえ、送る家事が0件なら呼び出しもAnalyticsの送信もしない。
/// 応答を待たずに、全件分の変更を画面に出す。失敗したら全件分を元に戻す。
/// 操作できるか（状態の前提・ありがとうを記録できるか）はサーバーが判断する。
/// Analyticsは操作1回につき1イベントだけ送り、反映した件数を`item_count`に載せる。
public extension HouseworkListStore {

    /// 家事をまとめて完了にする
    ///
    /// 頑張り度や担当者を選ぶ画面を通らないため「ふつう」で記録し、担当者は送らない（サーバーが自分だけを担当者にして満額を配分する）。
    /// 家事ごとの個別の通知は送らず、件数をまとめた1件の完了通知を今日の家事で1日1回だけサーバーが送る。
    func completeBulk(
        targets: [HouseworkItem],
        reporter: Account,
        cohabitantId: String,
        step: HouseworkAnalyticsStep
    ) async throws {
        let bulkTargets = bulkTargets(targets)
        let commands = bulkTargets.map { current, isRegistered in
            HouseworkCompletionCommand(
                item: current,
                isRegistered: isRegistered,
                executors: nil,
                effort: .normal
            )
        }
        guard !commands.isEmpty else { return }
        try ensureCanSend(targets)
        let completedItems = bulkTargets.map { current, isRegistered in
            completedItem(current, reporterId: reporter.id, executors: nil, effort: .normal, isRegistered: isRegistered)
        }

        try await runBulk(targets, edit: .replacing(completedItems), cohabitantId: cohabitantId) {
            .complete(step: step, executorType: .ownOnly, effort: .normal, isSuccess: $0)
        } operation: { [houseworkCommandClient] in
            _ = try await houseworkCommandClient.complete(commands, cohabitantId)
        }
    }

    /// 家事をまとめて「やらない」にする
    func removeBulk(
        targets: [HouseworkItem],
        cohabitantId: String,
        step: HouseworkAnalyticsStep
    ) async throws {
        let commands = bulkTargets(targets).map { HouseworkSkipCommand(item: $0, isRegistered: $1) }
        guard !commands.isEmpty else { return }
        try ensureCanSend(targets)
        let skippedItems = commands.map { newDocumentIfNeeded($0.item.updateNotTodo(), isRegistered: $0.isRegistered) }

        try await runBulk(targets, edit: .replacing(skippedItems), cohabitantId: cohabitantId) {
            .delete(step: step, isSuccess: $0)
        } operation: { [houseworkCommandClient] in
            try await houseworkCommandClient.skip(commands, cohabitantId)
        }
    }

    /// 家事をまとめて未完了に戻す
    /// - Note: まだ登録されていない（テンプレートから出している）家事は、もともと未完了なので送らない
    func returnToIncompleteBulk(
        targets: [HouseworkItem],
        cohabitantId: String,
        step: HouseworkAnalyticsStep
    ) async throws {
        let registeredItems = bulkTargets(targets).filter(\.isRegistered).map(\.current)
        let houseworkIds = registeredItems.map(\.id)
        guard !houseworkIds.isEmpty else { return }
        try ensureCanSend(targets)

        try await runBulk(
            targets,
            edit: .replacing(registeredItems.map { $0.updateIncomplete() }),
            cohabitantId: cohabitantId,
            itemCount: houseworkIds.count
        ) {
            .returnIncomplete(step: step, isSuccess: $0)
        } operation: { [houseworkCommandClient] in
            try await houseworkCommandClient.returnToIncomplete(houseworkIds, cohabitantId)
        }
    }

    /// 家事にまとめて、コメントなしのありがとうを記録する
    ///
    /// 記録できるか（完了済みか・担当者に自分以外がいるか・まだ送っていないか）はサーバーが判断する。
    /// 送信済みの家事にコメントなしで送っても、サーバーは書いたコメントを消さずに何もしない。
    /// コメントがないので通知は送られない。
    /// - Returns: 1件でもありがとうを記録したかどうか。記録した家事はすべて初めてのありがとうになる
    @discardableResult
    func sendThanksBulk(
        targets: [HouseworkItem],
        sender: Account,
        cohabitantId: String,
        step: HouseworkAnalyticsStep
    ) async throws -> Bool {
        let houseworkIds = targets.map(\.id)
        guard !houseworkIds.isEmpty else { return false }
        try ensureCanSend(targets)
        let currentDate = now()
        let thankedItems = targets.compactMap { target in
            (items.item(target) ?? target).recordingThanks(from: sender.id, comment: nil, at: currentDate)
        }

        let results: [HouseworkThanksCommandResult]
        do {
            results = try await runOptimistically(.replacing(thankedItems)) { [houseworkCommandClient] in
                try await houseworkCommandClient.sendThanks(houseworkIds, nil, cohabitantId)
            } skippedIds: { results in
                Set(zip(houseworkIds, results).filter { $0.1 == .skipped }.map(\.0))
            }
        } catch {
            analyticsClient.log(
                .housework(.sendThanks(step: step, isSuccess: false), itemCount: houseworkIds.count)
            )
            throw error
        }
        // 画面の表示がリスナーに追いつく前に同居人が未完了に戻していたなど、サーバーが記録しなかった家事は数えない
        let recordedCount = results.count { $0 == .recorded }
        await reloadUnobservedDays(of: targets, cohabitantId: cohabitantId)
        guard recordedCount > 0 else { return false }

        analyticsClient.log(.housework(.sendThanks(step: step, isSuccess: true), itemCount: recordedCount))
        return true
    }

}

// MARK: - 保存を待っている家事

public extension HouseworkListStore {

    /// 「もう一度やる」で足した家事が、まだサーバーに保存されていない（仮のIDで出している）か
    ///
    /// 仮のIDで詳細を開くと、保存されて行が実際のIDに替わった後も、詳細は無い家事を指したままになる
    func isSaving(_ item: HouseworkItem) -> Bool {
        pendingChanges.isInsertedLocally(item)
    }

}

// MARK: - お願い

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

    /// 一括操作の家事を、画面に出している最新の家事にそろえる
    ///
    /// 一覧に見つからない家事は、まだ登録されていない（テンプレートから出している）家事として扱う。
    func bulkTargets(_ targets: [HouseworkItem]) -> [(current: HouseworkItem, isRegistered: Bool)] {
        targets.map { target in
            guard let current = items.item(target) else { return (target, false) }
            return (current, true)
        }
    }

    /// 一括操作の変更を画面に出してから関数を呼び、反映した件数を付けてAnalyticsを1回だけ送る
    /// - Parameter itemCount: Analyticsに載せる件数。省略すると`targets`の件数
    func runBulk(
        _ targets: [HouseworkItem],
        edit: HouseworkPendingChanges.Edit,
        cohabitantId: String,
        itemCount: Int? = nil,
        analyticsAction: (Bool) -> HouseworkAnalyticsAction,
        operation: @escaping @MainActor @Sendable () async throws -> Void
    ) async throws {
        let count = itemCount ?? targets.count
        do {
            try await runOptimistically(edit) {
                try await self.reloadingIfChangedByOther(targets, cohabitantId: cohabitantId, operation)
            }
        } catch {
            analyticsClient.log(.housework(analyticsAction(false), itemCount: count))
            throw error
        }
        analyticsClient.log(.housework(analyticsAction(true), itemCount: count))
        await reloadUnobservedDays(of: targets, cohabitantId: cohabitantId)
    }

    /// お願いの関数を呼び、Analyticsを1回だけ送る。まとめて操作したときだけ件数を載せる
    func runRequest(
        _ targets: [HouseworkItem],
        cohabitantId: String,
        analyticsAction: (Bool) -> HouseworkRequestAnalyticsAction,
        operation: () async throws -> Void
    ) async throws {
        try ensureCanSend(targets)
        let itemCount = targets.count > 1 ? targets.count : nil
        do {
            try await reloadingIfChangedByOther(targets, cohabitantId: cohabitantId, operation)
        } catch {
            analyticsClient.log(.houseworkRequest(analyticsAction(false), itemCount: itemCount))
            throw error
        }
        analyticsClient.log(.houseworkRequest(analyticsAction(true), itemCount: itemCount))
        await reloadUnobservedDays(of: targets, cohabitantId: cohabitantId)
    }

    /// 関数を呼び、同居人が先に家事を変えていて受け付けられなかったら、手元を最新に合わせてからエラーを投げ直す
    ///
    /// 完了・「やらない」は、リスナーで受け取った家事の状態を前提（`expectedState`）として送り、サーバーは
    /// 今の状態と違えば弾く。リスナーで届く日は手元がすでに最新なので、届かない日の家事だけを取り直す。
    /// 取り直さないと、古い状態のまま何度試しても同じ結果になる
    func reloadingIfChangedByOther(
        _ targets: [HouseworkItem],
        cohabitantId: String,
        _ operation: () async throws -> Void
    ) async throws {
        do {
            try await operation()
        } catch let error as DomainError
            where error == .houseworkChangedByOther || error == .houseworkAlreadyRegistered {
            await reloadUnobservedDays(of: targets, cohabitantId: cohabitantId)
            throw error
        }
    }

    /// 操作の変更を画面に出してから、関数を呼ぶ（楽観的な更新）
    ///
    /// 関数は1つずつ、操作した順に呼ぶ。同じ家事を続けて操作したときに、サーバーが受け付ける順番を
    /// 操作した順にそろえ、前の操作の前提（`expectedState`）が崩れないようにするため。
    /// 呼んでいる途中に呼び出し元（シートなど）が閉じても、応答まで続けて、変更を畳む。
    /// 失敗したら、この操作の変更だけを外して（画面を元に戻して）エラーを投げ直す。
    /// 変更をいつ外すかは`HouseworkPendingChanges`を参照。
    /// - Parameter skippedIds: 成功の応答から、サーバーが何もしなかった家事のIDを取り出す
    func runOptimistically<Value: Sendable>(
        _ edit: HouseworkPendingChanges.Edit,
        _ operation: @escaping @MainActor @Sendable () async throws -> Value,
        skippedIds: @escaping @MainActor @Sendable (Value) -> Set<String> = { _ in [] }
    ) async throws -> Value {
        let operationId = nextOperationId
        nextOperationId += 1
        pendingChanges.add(edit, for: operationId)
        refreshItems()

        let previous = lastCommand
        let task = Task {
            await previous?.value
            self.pendingChanges.markSent(operationId, server: self.serverItems)
            self.refreshItems()
            do {
                let value = try await operation()
                self.pendingChanges.markSucceeded(operationId, server: self.serverItems, skippedIds: skippedIds(value))
                self.refreshItems()
                return value
            } catch {
                self.pendingChanges.markFailed(operationId, server: self.serverItems)
                self.refreshItems()
                throw error
            }
        }
        lastCommand = Task { _ = await task.result }
        return try await task.value
    }

    /// サーバーの家事に、応答を待っている変更を重ねて画面に出す
    func refreshItems() {
        items = pendingChanges.applied(to: serverItems)
    }

    /// 完了にした家事を、サーバーが書くのと同じ形で作る
    /// - Parameter executors: 担当者と割合。`nil`なら操作した人だけを担当者にして満額を配分する
    func completedItem(
        _ current: HouseworkItem,
        reporterId: String,
        executors: [HouseworkExecutorShare]?, // swiftlint:disable:this discouraged_optional_collection
        effort: HouseworkEffort,
        isRegistered: Bool
    ) -> HouseworkItem {
        let earnedPoint = effort.boostedPoint(current.point)
        let completedExecutors = executors.map { HouseworkExecutorShare.executors($0, totalPoint: earnedPoint) }
            ?? [.solo(userId: reporterId, point: earnedPoint)]
        return newDocumentIfNeeded(
            current.updateCompleted(at: now(), executors: completedExecutors, effort: effort),
            isRegistered: isRegistered
        )
    }

    /// まだ登録されていない家事は、サーバーが新しく作るので作成日時を付ける（その日の家事の後ろに並ぶ）
    func newDocumentIfNeeded(_ item: HouseworkItem, isRegistered: Bool) -> HouseworkItem {
        isRegistered ? item : item.updateCreatedAt(now())
    }

    /// 関数を呼べないと分かっていれば、呼ばずにエラーを投げる
    ///
    /// - オフラインなら`DomainError.offline`
    /// - 「もう一度やる」で足した家事がまだサーバーに無い（仮のID）なら`DomainError.houseworkNotSavedYet`。
    ///   仮のIDで呼んでも、サーバーに無い家事として失敗するため
    ///
    /// 画面も変えず、Analyticsも送らない（操作を試していないため）。呼んでから通信に失敗したときは、
    /// 今までどおりClientが投げる`DomainError.noNetwork`になり、失敗としてAnalyticsを送る
    func ensureCanSend(_ targets: [HouseworkItem]) throws {
        guard networkStatusClient.isOnline() else { throw DomainError.offline }
        guard !targets.contains(where: pendingChanges.isInsertedLocally) else {
            throw DomainError.houseworkNotSavedYet
        }
    }

    /// 状態を変えた家事のうち、リスナーで届かない日の家事を取り直す（`HouseworkManager.reloadUnobservedDays`）
    func reloadUnobservedDays(of items: [HouseworkItem], cohabitantId: String) async {
        await houseworkManager.reloadUnobservedDays(
            items.map(\.indexedDate.value),
            cohabitantId: cohabitantId,
            calendar: calendar
        )
    }

    func startObserving() async {
        let stream = await houseworkManager.createObserver(houseworkListObserveKey)
        for await result in stream {
            switch result {
            case let .success(newItems):
                serverItems = StoredAllHouseworkList.makeMultiDateList(items: newItems)
                pendingChanges.receive(serverItems)
                refreshItems()
                print("did receive current items: \(serverItems)")
                loadState = .loaded
                updateHouseworkTitlesIfNeeded()
                await syncDailyCompletionReminder()

            case let .failure(error):
                print("error occurred at housework snapshot listener: \(error)")
                loadState = .failed(error)
            }
        }
    }

    /// メモを保存する。登録済みの家事はメモのフィールドだけを、未登録の家事はドキュメントごと書く
    /// - Parameter makeMemo: 最新の家事から、保存するメモを作る
    func saveMemo(
        target: HouseworkItem,
        cohabitantId: String,
        isRegistered: Bool,
        limitPolicy: HouseworkMemoLimitPolicy,
        makeMemo: (HouseworkItem) -> HouseworkMemo
    ) async throws {
        // 手元の家事は画面を開いた時点のものなので、リスナーで受け取った最新の状態を見て判断する
        let current = isRegistered ? items.item(target) ?? target : target
        // 編集できるか・上限を超えていないかは家事が判定する
        let updatedItem = try current.updateMemo(makeMemo(current), limitPolicy: limitPolicy)
        if isRegistered {
            try await houseworkClient.updateMemo(target.id, updatedItem.memo ?? .empty, cohabitantId)
        } else {
            try await houseworkClient.insertOrUpdateItem(updatedItem.updateCreatedAt(now()), cohabitantId)
        }
    }

    /// 今日の家事の名前か状態が変わったときだけ、Siriで言える家事の名前をOSに読み直してもらう
    ///
    /// Siriに出すのは未完了の家事の名前で、テンプレートから出している未登録の家事も含む。未登録の家事は
    /// 完了にすると初めて一覧に現れるため、未完了の名前だけでなく名前ごとの状態の変化を見る。
    /// 読み直すたびにIntentの候補をサーバーから取り直すため、スナップショットのたびには頼まない。
    func updateHouseworkTitlesIfNeeded() {
        let currentDate = now()
        // 応答を待っている変更は、取り消されることがあるので含めない
        let todayItems = serverItems.value
            .filter { calendar.isDate($0.metaData.indexedDate.value, inSameDayAs: currentDate) }
            .flatMap(\.items)
        let state = HouseworkTitlesState(
            day: calendar.startOfDay(for: currentDate),
            statesByTitle: Dictionary(grouping: todayItems, by: \.title).mapValues { Set($0.map(\.state)) }
        )
        guard state != lastHouseworkTitlesState else { return }

        lastHouseworkTitlesState = state
        intentDonationClient.updateHouseworkTitles()
    }

    /// 今日完了した家事があるかを、ふりかえり通知の予約に反映する
    func syncDailyCompletionReminder() async {
        let currentDate = now()
        // 応答を待っている変更は、取り消されることがあるので含めない
        let completedCount = serverItems.value
            .filter { calendar.isDate($0.metaData.indexedDate.value, inSameDayAs: currentDate) }
            .flatMap(\.items)
            .count { $0.state == .completed }
        let syncState = DailyCompletionReminderSyncState(
            day: calendar.startOfDay(for: currentDate),
            completedCount: completedCount
        )
        guard syncState != lastReminderSyncState else { return }

        lastReminderSyncState = syncState
        await dailyCompletionReminderUseCase.syncToday(
            hasCompletedHousework: completedCount > .zero,
            now: currentDate,
            calendar: calendar
        )
    }

}

/// ふりかえり通知へ最後に反映した内容
private struct DailyCompletionReminderSyncState: Equatable {

    let day: Date
    let completedCount: Int

}

/// Siriで言える家事の名前を、最後にOSへ読み直してもらったときの状態
private struct HouseworkTitlesState: Equatable {

    let day: Date
    let statesByTitle: [String: Set<HouseworkState>]

}
