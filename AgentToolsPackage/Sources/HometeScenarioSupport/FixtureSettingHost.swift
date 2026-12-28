//
//  FixtureSettingHost.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

/// 設定画面の代役。サインアウト・退会・外部のページを開いたことを数える
@MainActor
public final class FixtureSettingHost: SettingNavigationHosting {

    public let setting: SettingViewModel
    public var screens: any SettingScreensProviding {
        settingScreens
    }

    public var openedExternalPages: [SettingExternalPage] {
        recorder.openedExternalPages
    }

    public var signOutCount: Int {
        counts.signOut
    }

    public var deletedAccountCount: Int {
        counts.deletedAccount
    }

    private let counts: Counts
    private let recorder: Recorder
    private let settingScreens: FixtureSettingScreens
    /// 発行する招待
    nonisolated static let invitation = CohabitantInvitation(
        token: "invitation-token",
        cohabitantId: Scenario.cohabitantId,
        expiresAt: Scenario.now.addingTimeInterval(7 * 24 * 60 * 60)
    )

    /// - Parameter lifetime: 設定画面から開いた画面（いつもの家事）が始めた購読を、シナリオを閉じたときに止める
    init(
        setup: SettingSetup,
        scenario: Scenario,
        profileBackend: FixtureProfileBackend,
        tasks: TaskTracker,
        lifetime: ScenarioLifetime
    ) {
        let account = scenario.ownAccount
        let counts = Counts()
        let recorder = Recorder()
        self.counts = counts
        self.recorder = recorder
        let accountStore = AccountStore(accountInfoClient: profileBackend.accountInfoClient, account: account)
        let shared = Self.makeShared(setup: setup, account: account, accountStore: accountStore, counts: counts)
        settingScreens = FixtureSettingScreens(shared: shared, scenario: scenario, tasks: tasks, lifetime: lifetime)
        let invitationFails = setup.invitationFails
        setting = SettingViewModel(
            context: .init(
                account: account,
                isAnonymous: setup.isAnonymous,
                plan: shared.subscriptionStore.plan,
                isInvitationLinkAvailable: true
            ),
            inquiryListStore: shared.inquiryListStore,
            cohabitantStore: CohabitantStore(),
            sentInvitationStore: SentInvitationStore(),
            accountAuthStore: shared.accountAuthStore,
            pendingRouteStore: PendingRouteStore(),
            dependencies: .init(
                cohabitantInvitationClient: .init(issue: {
                    if invitationFails {
                        throw DomainError.noNetwork
                    }
                    return Self.invitation
                }),
                analyticsClient: .previewValue,
                thanksLiveActivityUseCase: AppDependencies.previewValue.thanksLiveActivityUseCase,
                makeProfileSetting: {
                    ProfileSettingViewModel(
                        accountStore: accountStore,
                        useCase: profileBackend.profileImageUseCase,
                        cropImage: profileBackend.cropImage,
                        tasks: tasks
                    )
                },
                openExternalPage: { recorder.openedExternalPages.append($0) },
                now: { Scenario.now }
            ),
            tasks: tasks
        )
        settingScreens.setting = setting
    }

    /// iOSで、設定画面と、設定画面から開く画面が同じ実体を使うもの
    static func makeShared(
        setup: SettingSetup,
        account: Account,
        accountStore: AccountStore,
        counts: Counts
    ) -> FixtureSettingScreens.Shared {
        let inquiryBackend = FixtureInquiryBackend(setup: .init())
        let purchaseBackend = FixturePurchaseBackend(
            setup: .init(
                subscribedProductIdentifier: setup.isPremium ? FixturePurchaseBackend.monthly.productIdentifier : nil
            ),
            accountId: account.id
        )
        return .init(
            accountStore: accountStore,
            accountAuthStore: makeAccountAuthStore(account: account, isAnonymous: setup.isAnonymous, counts: counts),
            inquiryClient: inquiryBackend.client,
            inquiryListStore: InquiryListStore(inquiryClient: inquiryBackend.client),
            purchaseBackend: purchaseBackend,
            subscriptionStore: SubscriptionStore(
                purchaseClient: purchaseBackend.purchaseClient,
                entitlementInfo: purchaseBackend.entitlementInfo
            )
        )
    }

    /// サインアウト・退会を数える。退会はApple連携済みなら再認証を挟むので、再認証は決まった結果を返す
    static func makeAccountAuthStore(account: Account, isAnonymous: Bool, counts: Counts) -> AccountAuthStore {
        AccountAuthStore(
            accountAuthClient: .init(
                signOut: { counts.increment(\.signOut) },
                reauthenticateWithApple: { _ in },
                deleteAccount: { counts.increment(\.deletedAccount) },
                // 設定画面から出すApple連携のシート。連携してもuidは変わらない
                linkWithApple: { _, _ in .init(id: account.id, isAnonymous: false) },
                deleteAnonymousAccount: { counts.increment(\.deletedAccount) }
            ),
            signInWithAppleClient: .init(reauthentication: { _ in
                .init(tokenId: "token", nonce: "nonce", authorizationCode: "code")
            }),
            currentAuth: .init(
                result: .init(id: account.id, isAnonymous: isAnonymous),
                alreadyLoadedAtInitiate: true
            )
        )
    }

}

/// 代役が画面の外で行ったこと
@MainActor
private final class Recorder {

    var openedExternalPages: [SettingExternalPage] = []
    var openedNotificationSettingsCount = 0
    var openedSystemSettingsCount = 0

}

/// サインアウト・退会した回数。Clientのクロージャから数えるので、ロックで守る
final class Counts: @unchecked Sendable {

    private let lock = NSLock()
    private var values: (signOut: Int, deletedAccount: Int) = (0, 0)

    var signOut: Int {
        lock.withLock { values.signOut }
    }

    var deletedAccount: Int {
        lock.withLock { values.deletedAccount }
    }

    func increment(_ keyPath: WritableKeyPath<(signOut: Int, deletedAccount: Int), Int>) {
        lock.withLock { values[keyPath: keyPath] += 1 }
    }

}

/// 通知設定の代役。設定アプリを開いたことを数える
@MainActor
public final class FixtureSettingNotificationHost: SettingNotificationHosting {

    public let notification: SettingNotificationViewModel
    public var openedNotificationSettingsCount: Int {
        recorder.openedNotificationSettingsCount
    }

    public var openedSystemSettingsCount: Int {
        recorder.openedSystemSettingsCount
    }

    private let recorder: Recorder

    /// - Parameter storage: 端末に保存する通知の許可と設定。設定画面から開くときは、開き直しても同じものを使う
    init(storage: SettingNotificationStorage, calendar: Calendar, now: Date, tasks: TaskTracker) {
        let recorder = Recorder()
        self.recorder = recorder
        let permission = storage.permission
        let liveActivityUseCase = Self.makeLiveActivityUseCase(storage: storage)
        notification = SettingNotificationViewModel(
            notificationPermissionClient: .init(
                requestAuthorization: { permission.request() },
                isAuthorizationDetermined: { permission.isDetermined },
                isAuthorized: { permission.isAuthorized }
            ),
            analyticsClient: .previewValue,
            openNotificationSettings: { recorder.openedNotificationSettingsCount += 1 },
            makeReminder: {
                // iOSでは、出てきた設定の画面が`appeared`を送る。CLIには画面が無いので、作ったその場で送る
                let reminder = DailyCompletionReminderSettingViewModel(
                    dailyCompletionReminderUseCase: .init(client: storage.dailyCompletionReminderClient),
                    announcementTopicUseCase: .init(client: storage.announcementTopicClient),
                    thanksLiveActivityUseCase: liveActivityUseCase,
                    openSystemSettings: { recorder.openedSystemSettingsCount += 1 },
                    calendar: calendar,
                    now: { now },
                    tasks: tasks
                )
                reminder.send(.appeared)
                return reminder
            },
            tasks: tasks
        )
    }

    /// 日本時間で、Live Activityに対応している端末のUseCase。受け取る設定は`storage`（端末の中）に覚えておく
    static func makeLiveActivityUseCase(storage: SettingNotificationStorage) -> ThanksLiveActivityUseCase {
        let preference = storage.liveActivityPreference
        let areActivitiesEnabled = storage.areActivitiesEnabled
        return ThanksLiveActivityUseCase(
            liveActivityClient: .init(isSupported: { true }, areActivitiesEnabled: { areActivitiesEnabled }),
            tokenClient: .previewValue,
            preferenceClient: .init(
                loadIsEnabled: { preference.isEnabled },
                saveIsEnabled: { preference.isEnabled = $0 }
            ),
            accountAuthClient: .previewValue,
            analyticsClient: .previewValue,
            dailyCompletionReminderUseCase: .init(client: storage.dailyCompletionReminderClient),
            timeZone: { TimeZone(identifier: "Asia/Tokyo") ?? .current }
        )
    }

}

/// 端末に保存する、通知の許可と通知の設定（ふりかえり通知・お知らせの通知・Live Activity）
///
/// iOSではOSとUserDefaultsが持ち、通知設定の画面を閉じても残る。設定画面から開くときは、設定画面と同じ間使い続ける
final class SettingNotificationStorage: @unchecked Sendable {

    fileprivate let permission: PermissionState
    fileprivate let liveActivityPreference = PreferenceBox()
    let areActivitiesEnabled: Bool

    private let lock = NSLock()
    private var reminderSetting = DailyCompletionReminderSetting.initial
    private var completedDayIdentifier: String?
    private var isAnnouncementEnabled = true

    init(_ setup: SettingNotificationSetup) {
        permission = PermissionState(setup.permission)
        areActivitiesEnabled = setup.areActivitiesEnabled
    }

    var dailyCompletionReminderClient: DailyCompletionReminderClient {
        .init(
            loadSetting: { self.lock.withLock { self.reminderSetting } },
            saveSetting: { setting in self.lock.withLock { self.reminderSetting = setting } },
            loadCompletedDayIdentifier: { self.lock.withLock { self.completedDayIdentifier } },
            saveCompletedDayIdentifier: { identifier in
                self.lock.withLock { self.completedDayIdentifier = identifier }
            }
        )
    }

    var announcementTopicClient: AnnouncementTopicClient {
        .init(
            loadIsEnabled: { self.lock.withLock { self.isAnnouncementEnabled } },
            saveIsEnabled: { isEnabled in self.lock.withLock { self.isAnnouncementEnabled = isEnabled } }
        )
    }

}

/// 通知の許可の状態。ダイアログで許可したら許可された状態にする
private final class PermissionState: @unchecked Sendable {

    private let lock = NSLock()
    private var permission: SettingNotificationSetup.Permission

    init(_ permission: SettingNotificationSetup.Permission) {
        self.permission = permission
    }

    var isDetermined: Bool {
        lock.withLock { permission != .notDetermined }
    }

    var isAuthorized: Bool {
        lock.withLock { permission == .authorized }
    }

    func request() -> Bool {
        lock.withLock {
            if permission == .notDetermined {
                permission = .authorized
            }
            return permission == .authorized
        }
    }

}

/// Live Activityを受け取る設定
private final class PreferenceBox: @unchecked Sendable {

    private let lock = NSLock()
    private var value = true

    var isEnabled: Bool {
        get { lock.withLock { value } }
        set { lock.withLock { value = newValue } }
    }

}
