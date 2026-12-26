//
//  FixtureSettingPresentedHosts.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain
import HometeIntrospection

/// 設定画面から全画面で出すペイウォール。閉じたら設定画面へ伝える
@MainActor
final class SettingPaywallHost: PaywallHosting {

    let subscriptionStore: SubscriptionStore
    private(set) var paywall: PaywallViewModel?

    private let purchaseClient: PurchaseClient
    private let tasks: TaskTracker
    private var onFinish: (@MainActor () -> Void)?

    init(
        purchaseClient: PurchaseClient,
        subscriptionStore: SubscriptionStore,
        tasks: TaskTracker,
        onFinish: @escaping @MainActor () -> Void
    ) {
        self.purchaseClient = purchaseClient
        self.subscriptionStore = subscriptionStore
        self.tasks = tasks
        self.onFinish = onFinish
    }

    func openPaywall() {
        let paywall = PaywallViewModel(
            accountId: Scenario.account.id,
            purchaseClient: purchaseClient,
            errorReportClient: .previewValue,
            subscriptionStore: subscriptionStore,
            tasks: tasks,
            onFinish: { self.finish() }
        )
        self.paywall = paywall
        // iOSでは出した直後の`.task`で送る
        paywall.send(.appeared)
    }

    /// 閉じたら、ペイウォールと設定画面へ伝えるクロージャを手放す
    private func finish() {
        paywall = nil
        let onFinish = onFinish
        self.onFinish = nil
        onFinish?()
    }

}

/// 設定画面からシートで出すApple連携。閉じたら設定画面へ伝える
@MainActor
final class SettingAccountLinkHost: AccountLinkHosting {

    let accountAuthStore: AccountAuthStore
    private(set) var accountLink: AccountLinkViewModel?
    private(set) var lastFinish: AccountLinkFinish?

    private let tasks: TaskTracker
    private var onFinish: (@MainActor () -> Void)?

    init(accountAuthStore: AccountAuthStore, tasks: TaskTracker, onFinish: @escaping @MainActor () -> Void) {
        self.accountAuthStore = accountAuthStore
        self.tasks = tasks
        self.onFinish = onFinish
    }

    func openAccountLink() {
        accountLink = AccountLinkViewModel(
            entry: .setting,
            accountAuthStore: accountAuthStore,
            analyticsClient: .previewValue,
            tasks: tasks,
            onClose: { self.finish(.closed) },
            onCompleted: { self.finish(.completed) }
        )
    }

    /// 閉じたら、Apple連携の画面と設定画面へ伝えるクロージャを手放す
    private func finish(_ finish: AccountLinkFinish) {
        lastFinish = finish
        accountLink = nil
        let onFinish = onFinish
        self.onFinish = nil
        onFinish?()
    }

}

/// 設定画面からpushで開く問い合わせの一覧。詳細は、iOSと同じく設定画面のpathに積む
@MainActor
final class SettingInquiryHost: InquiryHosting {

    let list: InquiryListViewModel
    var details: [(inquiryId: String, viewModel: InquiryDetailViewModel)] {
        let ids = setting?.state.path.compactMap(\.inquiryDetailId) ?? []
        var kept = 0
        while kept < min(cachedDetails.count, ids.count), cachedDetails[kept].inquiryId == ids[kept] {
            kept += 1
        }
        cachedDetails.removeLast(cachedDetails.count - kept)
        for inquiryId in ids.dropFirst(kept) {
            let detail = makeDetail(inquiryId)
            cachedDetails.append((inquiryId, detail))
            // iOSでは、積んだ画面が出たときに送る
            detail.send(.appeared)
        }
        return cachedDetails
    }

    private weak var setting: SettingViewModel?
    private let inquiryClient: InquiryClient
    private let inquiryListStore: InquiryListStore
    private let requestIds: RequestIdSequence
    private let tasks: TaskTracker
    private var cachedDetails: [(inquiryId: String, viewModel: InquiryDetailViewModel)] = []

    init(
        setting: SettingViewModel?,
        inquiryClient: InquiryClient,
        inquiryListStore: InquiryListStore,
        requestIds: RequestIdSequence,
        tasks: TaskTracker
    ) {
        self.setting = setting
        self.inquiryClient = inquiryClient
        self.inquiryListStore = inquiryListStore
        self.requestIds = requestIds
        self.tasks = tasks
        list = InquiryListViewModel(
            inquiryListStore: inquiryListStore,
            makeCreationStore: {
                InquiryCreationStore(inquiryClient: inquiryClient, makeRequestId: { requestIds.next() })
            },
            // iOSの`pushSettingDestination`と同じく、設定画面のpathに積む
            openDetail: { [weak setting] inquiryId in
                guard let setting else { return }
                setting.send(.pathChanged(setting.state.path + [.inquiryDetail(inquiryId: inquiryId)]))
            },
            tasks: tasks
        )
    }

    func popDetail() {
        guard let setting else { return }
        setting.send(.pathChanged(Array(setting.state.path.dropLast())))
        // 一覧に戻ると、iOSでは一覧が出たときに取り直す
        if !setting.state.path.contains(where: { $0.inquiryDetailId != nil }) {
            list.send(.appeared)
        }
    }

}

private extension SettingInquiryHost {

    func makeDetail(_ inquiryId: String) -> InquiryDetailViewModel {
        InquiryDetailViewModel(
            store: InquiryDetailStore(
                inquiryId: inquiryId,
                inquiryClient: inquiryClient,
                makeRequestId: { [requestIds] in requestIds.next() },
                onUpdate: { [inquiryListStore] in inquiryListStore.apply($0) }
            ),
            tasks: tasks
        )
    }

}

private extension SettingDestination {

    var inquiryDetailId: String? {
        if case let .inquiryDetail(inquiryId) = self {
            return inquiryId
        }
        return nil
    }

}
