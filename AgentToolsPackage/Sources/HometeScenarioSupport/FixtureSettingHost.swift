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
public final class FixtureSettingHost: SettingHosting {

    public let setting: SettingViewModel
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

    /// 問い合わせの未読の数
    nonisolated static let unreadInquiryCount = 2
    /// 発行する招待
    nonisolated static let invitation = CohabitantInvitation(
        token: "invitation-token",
        cohabitantId: Scenario.cohabitantId,
        expiresAt: Scenario.now.addingTimeInterval(7 * 24 * 60 * 60)
    )

    init(setup: SettingSetup, account: Account, profileBackend: FixtureProfileBackend, tasks: TaskTracker) {
        let counts = Counts()
        let recorder = Recorder()
        self.counts = counts
        self.recorder = recorder
        let accountStore = AccountStore(accountInfoClient: profileBackend.accountInfoClient, account: account)
        let invitationFails = setup.invitationFails
        setting = SettingViewModel(
            context: .init(
                account: account,
                isAnonymous: setup.isAnonymous,
                plan: setup.isPremium
                    ? .subscription(period: .monthly, nextRenewalDate: nil, willRenew: true)
                    : .free,
                isInvitationLinkAvailable: true
            ),
            inquiryListStore: InquiryListStore(inquiryClient: .init(list: { _ in
                .init(inquiries: [], nextCursor: nil, unreadCount: Self.unreadInquiryCount)
            })),
            cohabitantStore: CohabitantStore(),
            sentInvitationStore: SentInvitationStore(),
            accountAuthStore: Self.makeAccountAuthStore(
                account: account,
                isAnonymous: setup.isAnonymous,
                counts: counts
            ),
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
    }

    /// サインアウト・退会を数える。退会はApple連携済みなら再認証を挟むので、再認証は決まった結果を返す
    static func makeAccountAuthStore(account: Account, isAnonymous: Bool, counts: Counts) -> AccountAuthStore {
        AccountAuthStore(
            accountAuthClient: .init(
                signOut: { counts.increment(\.signOut) },
                reauthenticateWithApple: { _ in },
                deleteAccount: { counts.increment(\.deletedAccount) },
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

    init(setup: SettingNotificationSetup, calendar: Calendar, now: Date, tasks: TaskTracker) {
        let recorder = Recorder()
        self.recorder = recorder
        let permission = PermissionState(setup.permission)
        let liveActivityUseCase = Self.makeLiveActivityUseCase(areActivitiesEnabled: setup.areActivitiesEnabled)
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
                    dailyCompletionReminderUseCase: .init(client: .init()),
                    announcementTopicUseCase: .init(client: .init()),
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

    /// 日本時間で、Live Activityに対応している端末のUseCase。受け取る設定は端末の中に覚えておく
    static func makeLiveActivityUseCase(areActivitiesEnabled: Bool) -> ThanksLiveActivityUseCase {
        let preference = PreferenceBox()
        return ThanksLiveActivityUseCase(
            liveActivityClient: .init(isSupported: { true }, areActivitiesEnabled: { areActivitiesEnabled }),
            tokenClient: .previewValue,
            preferenceClient: .init(
                loadIsEnabled: { preference.isEnabled },
                saveIsEnabled: { preference.isEnabled = $0 }
            ),
            accountAuthClient: .previewValue,
            analyticsClient: .previewValue,
            dailyCompletionReminderUseCase: .init(client: .init()),
            timeZone: { TimeZone(identifier: "Asia/Tokyo") ?? .current }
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
