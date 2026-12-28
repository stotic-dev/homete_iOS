//
//  SubscriptionManagementViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 契約中のプランの確認・変更・復元・解約の導線をまとめた画面（サブスクリプション管理）
///
/// 設定からpushで開くほか、契約中の人がペイウォールを開いたときに、プランの一覧の代わりに単独で出す。
/// 単独で出したときの「閉じる」は、出した側が持つ（この画面の状態は変えない）
@MainActor
@Observable
public final class SubscriptionManagementViewModel {

    /// 購入の復元の結果
    public enum RestoreResult: Equatable, Sendable {

        /// 有効な購入を復元した
        case restored
        /// 復元できる購入が無かった
        case notFound
        /// 復元に失敗した
        case failed

    }

    public struct State: Equatable, Sendable {

        /// プランの一覧（ペイウォール）を全画面で出しているか
        public var isPresentedPaywall: Bool
        /// 出している復元の結果のアラート
        public var restoreResult: RestoreResult?
        /// 復元・解約の画面を開く途中か（全画面の通信中の表示を出す）
        public var isProcessing: Bool

        public init(isPresentedPaywall: Bool = false, restoreResult: RestoreResult? = nil, isProcessing: Bool = false) {
            self.isPresentedPaywall = isPresentedPaywall
            self.restoreResult = restoreResult
            self.isProcessing = isProcessing
        }

    }

    public enum Action: Equatable, Sendable {

        /// 「プランを変更」を押した
        case changePlanTapped
        /// プランの一覧（ペイウォール）を閉じた
        case paywallDismissed
        /// 「購入を復元」を押した
        case restorePurchasesTapped
        /// 復元の結果のアラートを閉じた
        case restoreResultDismissed
        /// 「解約・管理」を押した（OSのサブスクリプション管理の画面を開く）
        case manageSubscriptionTapped

    }

    enum Message {

        case action(Action)
        case restoreFinished(RestoreResult)
        case manageSubscriptionFinished

    }

    public private(set) var state = State()

    /// 契約中のプラン
    public var plan: SubscriptionPlan {
        subscriptionStore.plan
    }

    /// プランの一覧を、プランの変更として出すか。契約中なら、この画面ではなくプランの一覧を出す（この画面へ戻り続けないように）
    public var isPlanChange: Bool {
        subscriptionStore.isPremium
    }

    @ObservationIgnored private let accountId: String
    @ObservationIgnored private let subscriptionStore: SubscriptionStore
    @ObservationIgnored private let tasks: TaskTracker

    /// - Parameter accountId: 復元した購入を結び付けるアカウントのID
    public init(accountId: String, subscriptionStore: SubscriptionStore, tasks: TaskTracker = TaskTracker()) {
        self.accountId = accountId
        self.subscriptionStore = subscriptionStore
        self.tasks = tasks
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}

private extension SubscriptionManagementViewModel {

    func update(_ message: Message) {
        switch message {
        case let .action(action):
            handle(action)

        case let .restoreFinished(result):
            state.isProcessing = false
            state.restoreResult = result

        case .manageSubscriptionFinished:
            state.isProcessing = false
        }
    }

    func handle(_ action: Action) {
        switch action {
        case .changePlanTapped:
            state.isPresentedPaywall = true

        case .paywallDismissed:
            state.isPresentedPaywall = false

        case .restorePurchasesTapped:
            restorePurchases()

        case .restoreResultDismissed:
            state.restoreResult = nil

        case .manageSubscriptionTapped:
            showManageSubscriptions()
        }
    }

    func restorePurchases() {
        guard !state.isProcessing else { return }
        state.isProcessing = true
        tasks.run { [accountId, subscriptionStore] in
            let result: RestoreResult
            do {
                result = try await subscriptionStore.restorePurchases(for: accountId) ? .restored : .notFound
            } catch {
                result = .failed
            }
            self.update(.restoreFinished(result))
        }
    }

    func showManageSubscriptions() {
        guard !state.isProcessing else { return }
        state.isProcessing = true
        tasks.run { [subscriptionStore] in
            await subscriptionStore.showManageSubscriptions()
            self.update(.manageSubscriptionFinished)
        }
    }

}
