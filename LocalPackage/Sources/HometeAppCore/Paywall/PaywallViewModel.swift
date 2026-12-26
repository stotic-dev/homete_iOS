//
//  PaywallViewModel.swift
//  LocalPackage
//

import HometeDomain
import Observation

/// プレミアムプランのPaywallの状態と、プランの取得・購入・復元
///
/// iOSの`PaywallScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// UIからは`state`を読み、操作は`send(_:)`で送る。状態の変更は`update(_:)`に集め、非同期の結果も`Message`で戻す。
/// StoreKitとの境界は`PurchaseClient`（`SubscriptionStore`経由）で、ここではその結果だけを扱う。
@MainActor
@Observable
public final class PaywallViewModel {

    public struct State: Equatable, Sendable {

        public var phase: PaywallPhase
        /// 選んでいるプランの`PurchasePackage.id`。選べるプランが無ければnil
        public var selectedPackageId: String?
        /// 出しているアラート。閉じたらnilに戻す
        public var alert: PaywallAlert?
        /// 購入・復元の途中か。途中は全画面の通信中の表示で操作できない
        public var isProcessing: Bool

        public init(
            phase: PaywallPhase = .loading,
            selectedPackageId: String? = nil,
            alert: PaywallAlert? = nil,
            isProcessing: Bool = false
        ) {
            self.phase = phase
            self.selectedPackageId = selectedPackageId
            self.alert = alert
            self.isProcessing = isProcessing
        }

    }

    public enum Action: Equatable, Sendable {

        /// 画面を出した。プランの一覧を取得する
        case appeared
        /// 取得の失敗から「もう一度試す」を押した
        case retryTapped
        case packageSelected(String)
        case purchaseTapped
        case restoreTapped
        case alertDismissed
        case closeTapped

    }

    enum Message {

        case action(Action)
        case loadFinished(Result<PurchaseOffering, any Error>)
        case purchaseFinished(packageId: String, Result<PurchaseResult, any Error>)
        case restoreFinished(Result<Bool, any Error>)

    }

    public private(set) var state = State()
    /// 閉じたか。以降に届いた操作・非同期の結果は捨てる
    public private(set) var isClosed = false

    /// 購入・復元を結び付けるアカウントのID
    @ObservationIgnored private let accountId: String
    @ObservationIgnored private let purchaseClient: PurchaseClient
    @ObservationIgnored private let errorReportClient: ErrorReportClient
    @ObservationIgnored private let subscriptionStore: SubscriptionStore
    @ObservationIgnored private let tasks: TaskTracker
    /// 閉じたら手放す。iOSの呼び出し側はViewで、`dismiss`などを捕まえるため
    @ObservationIgnored private var onFinish: (@MainActor () -> Void)?

    /// - Parameters:
    ///   - accountId: 購入・復元を結び付けるアカウントのID
    ///   - onFinish: 閉じるボタンを押したときに呼ぶ
    public init(
        accountId: String,
        purchaseClient: PurchaseClient,
        errorReportClient: ErrorReportClient,
        subscriptionStore: SubscriptionStore,
        tasks: TaskTracker = TaskTracker(),
        onFinish: @escaping @MainActor () -> Void
    ) {
        self.accountId = accountId
        self.purchaseClient = purchaseClient
        self.errorReportClient = errorReportClient
        self.subscriptionStore = subscriptionStore
        self.tasks = tasks
        self.onFinish = onFinish
    }

    /// 契約中のプランのプロダクトID。契約していなければnil
    public var subscribedProductIdentifier: String? {
        guard let info = subscriptionStore.entitlementInfo, info.isActive else { return nil }
        return info.productIdentifier
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

    /// 親が画面を閉じたときに呼ぶ。以降の操作と、途中だった処理の結果を反映しない
    public func close() {
        isClosed = true
        onFinish = nil
    }

}

// MARK: - 状態の変更

private extension PaywallViewModel {

    func update(_ message: Message) {
        guard !isClosed else { return }
        switch message {
        case let .action(action):
            handle(action)

        case let .loadFinished(.success(offering)):
            state.selectedPackageId = initialSelectedPackageId(in: offering)
            state.phase = .loaded(offering)

        case let .loadFinished(.failure(error)):
            // 「商品が取れない」問題を追えるよう、取得の失敗も記録する
            errorReportClient.record(error, ["operation": "fetch_offering"])
            state.phase = .loadFailed

        case let .purchaseFinished(packageId, result):
            state.isProcessing = false
            handlePurchaseResult(result, packageId: packageId)

        case let .restoreFinished(result):
            state.isProcessing = false
            switch result {
            case .success(true):
                state.phase = .completed

            case .success(false):
                state.alert = .restoreNotFound

            case .failure:
                state.alert = .restoreFailed
            }
        }
    }

    func handle(_ action: Action) {
        switch action {
        case .appeared, .retryTapped:
            state.phase = .loading
            load()

        case let .packageSelected(packageId):
            state.selectedPackageId = packageId

        case .purchaseTapped:
            // ボタンの非活性と全画面の通信中の表示だけに頼らず、途中の再要求はここで捨てる
            guard !state.isProcessing, let packageId = state.selectedPackageId else { return }
            state.isProcessing = true
            purchase(packageId)

        case .restoreTapped:
            guard !state.isProcessing else { return }
            state.isProcessing = true
            restore()

        case .alertDismissed:
            state.alert = nil

        case .closeTapped:
            let onFinish = onFinish
            close()
            onFinish?()
        }
    }

    func handlePurchaseResult(_ result: Result<PurchaseResult, any Error>, packageId: String) {
        switch result {
        case .success(.purchased):
            state.phase = .completed

        case .success(.cancelled):
            break

        case .success(.pending):
            state.alert = .purchasePending

        case let .failure(error):
            errorReportClient.record(error, ["operation": "purchase", "package_id": packageId])
            state.alert = .purchaseFailed
        }
    }

    func load() {
        tasks.run { [purchaseClient] in
            let result: Result<PurchaseOffering, any Error>
            do {
                let offering = try await Self.sortedYearlyFirst(purchaseClient.fetchOffering())
                guard !offering.packages.isEmpty else { throw PurchaseError.offeringNotFound }
                result = .success(offering)
            } catch {
                result = .failure(error)
            }
            self.update(.loadFinished(result))
        }
    }

    func purchase(_ packageId: String) {
        tasks.run { [accountId, subscriptionStore] in
            let result: Result<PurchaseResult, any Error>
            do {
                result = try await .success(subscriptionStore.purchase(packageId, for: accountId))
            } catch {
                result = .failure(error)
            }
            self.update(.purchaseFinished(packageId: packageId, result))
        }
    }

    func restore() {
        tasks.run { [accountId, subscriptionStore] in
            let result: Result<Bool, any Error>
            do {
                result = try await .success(subscriptionStore.restorePurchases(for: accountId))
            } catch {
                result = .failure(error)
            }
            self.update(.restoreFinished(result))
        }
    }

    /// 年額のプランを先頭に並べる。ほかのプランは取得した順のまま後ろに並べる
    /// - Note: 年額をいちばんお得なプランとして目立たせたいため、RevenueCatのOfferingの並び順に任せない
    static func sortedYearlyFirst(_ offering: PurchaseOffering) -> PurchaseOffering {
        let yearly = offering.packages.filter { $0.period == .yearly }
        let others = offering.packages.filter { $0.period != .yearly }
        return PurchaseOffering(packages: yearly + others)
    }

    /// 年額を選ぶ。年額が無い・契約中なら、契約中でない先頭のプランを選ぶ
    func initialSelectedPackageId(in offering: PurchaseOffering) -> String? {
        let selectable = offering.packages.filter { $0.productIdentifier != subscribedProductIdentifier }
        return (selectable.first { $0.period == .yearly } ?? selectable.first)?.id
    }

}
