//
//  FixtureAccountLinkHost.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain
import HometeIntrospection

/// アカウント連携の画面を開く元の画面の代役
///
/// iOSでは連携を求めた場所（`AccountLinkEntry`）ごとに開く元が違い、閉じた後の動きも違う。
/// 代役は開くことと、閉じた理由を残すことだけをする。閉じるボタンは、iOSで閉じるボタンを渡す場所（やることリスト・設定・Paywallの前）だけ出す
@MainActor
public final class FixtureAccountLinkHost: AccountLinkHosting {

    public let accountAuthStore: AccountAuthStore
    public private(set) var accountLink: AccountLinkViewModel?
    public private(set) var lastFinish: AccountLinkFinish?

    private let entry: AccountLinkEntry
    private let analyticsClient: AnalyticsClient
    private let tasks: TaskTracker

    init(entry: AccountLinkEntry, accountAuthStore: AccountAuthStore, tasks: TaskTracker) {
        self.entry = entry
        self.accountAuthStore = accountAuthStore
        analyticsClient = .previewValue
        self.tasks = tasks
    }

    public func openAccountLink() {
        var onClose: (@MainActor () -> Void)?
        if Self.isClosable(entry) {
            onClose = { [weak self] in self?.finish(.closed) }
        }
        accountLink = AccountLinkViewModel(
            entry: entry,
            accountAuthStore: accountAuthStore,
            analyticsClient: analyticsClient,
            tasks: tasks,
            onClose: onClose,
            onCompleted: { [weak self] in self?.finish(.completed) }
        )
    }

}

private extension FixtureAccountLinkHost {

    /// オンボーディングと全画面（匿名のままグループに参加している）は、連携するまで閉じられない
    static func isClosable(_ entry: AccountLinkEntry) -> Bool {
        switch entry {
        case .onboarding, .required:
            false

        case .todo, .setting, .paywall:
            true
        }
    }

    func finish(_ finish: AccountLinkFinish) {
        // iOSでは画面を破棄したときにViewModelごと手放す。代役は閉じて、途中だった処理の結果を反映しないようにする
        accountLink?.close()
        accountLink = nil
        lastFinish = finish
    }

}
