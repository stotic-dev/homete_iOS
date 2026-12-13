//
//  LiveActivityFake.swift
//  LocalPackage
//

import Foundation
@testable import HometeDomain

/// 2026-12-05 22:00（日本時間）。Live Activityを表示している時間帯
let thanksReminderNight = Date.previewDate(year: 2026, month: 12, day: 5, hour: 22)
/// 2026-12-05 8:00（日本時間）。前日のLive Activityが残っていうる時間帯
let thanksReminderMorning = Date.previewDate(year: 2026, month: 12, day: 5, hour: 8)

struct ThanksLiveActivitySettingResult: Equatable {

    let state: ThanksLiveActivitySettingState
    let entries: [LiveActivityFake.Entry]
    let loggedEvents: [AnalyticsEvent]

}

private struct SaveError: Error {}

/// Live Activity・トークンの保存先・端末の設定・ふりかえり通知への呼び出しを順に記録するフェイク
actor LiveActivityFake {

    enum Entry: Equatable {

        case savePushToStartToken(accountId: String, token: String)
        case saveUpdateToken(accountId: String, token: String)
        case deleteUpdateToken(accountId: String)
        case delete(accountId: String)
        case update(id: String, progress: ThanksReminderProgress)
        case end(id: String, progress: ThanksReminderProgress?, dismissal: ThanksLiveActivityDismissal)
        case saveIsEnabled(Bool)
        case saveIsReceivable(Bool)
        case scheduleReminder(DailyCompletionReminderRequest)
        case cancelReminder(String)

    }

    private(set) var entries: [Entry] = []
    /// Analyticsの送信は同期で呼ばれるため、アクターの外で記録する
    nonisolated let loggedEvents = TestBox<[AnalyticsEvent]>(value: [])
    /// ログイン中のアカウント。`currentAuth`は同期で呼ばれるため、アクターの外に置く
    nonisolated let accountId: TestBox<String?>
    private var isEnabled: Bool
    private var isReceivable: Bool
    /// サーバーにトークンが残っているかもしれないか。呼び出しの順番は問わないため`entries`には記録しない
    private var mayHaveStoredTokens = false
    private var activities: [ThanksLiveActivitySnapshot]
    private nonisolated let isSupported: Bool
    private nonisolated let areActivitiesEnabled: Bool
    private nonisolated let timeZoneIdentifier: String
    private nonisolated let failsToSavePushToStartToken: Bool
    private nonisolated let deletionNeverFinishes: Bool
    private nonisolated let completedDayIdentifier: String?

    init(
        accountId: String? = "me",
        isSupported: Bool = true,
        areActivitiesEnabled: Bool = true,
        timeZoneIdentifier: String = "Asia/Tokyo",
        isEnabled: Bool = true,
        isReceivable: Bool = false,
        activities: [ThanksLiveActivitySnapshot] = [],
        failsToSavePushToStartToken: Bool = false,
        deletionNeverFinishes: Bool = false,
        completedDayIdentifier: String? = nil
    ) {
        self.accountId = .init(value: accountId)
        self.isSupported = isSupported
        self.areActivitiesEnabled = areActivitiesEnabled
        self.timeZoneIdentifier = timeZoneIdentifier
        self.isEnabled = isEnabled
        self.isReceivable = isReceivable
        self.activities = activities
        self.failsToSavePushToStartToken = failsToSavePushToStartToken
        self.deletionNeverFinishes = deletionNeverFinishes
        self.completedDayIdentifier = completedDayIdentifier
    }

    nonisolated func makeUseCase() -> ThanksLiveActivityUseCase {
        let accountId = accountId
        let loggedEvents = loggedEvents
        // swiftlint:disable:next force_unwrapping
        let timeZone = TimeZone(identifier: timeZoneIdentifier)!
        let preferenceClient = makePreferenceClient()
        return .init(
            liveActivityClient: makeLiveActivityClient(),
            tokenClient: makeTokenClient(),
            preferenceClient: preferenceClient,
            accountAuthClient: .init(currentAuth: { accountId.value.map { AccountAuthResult(id: $0) } }),
            analyticsClient: .init(log: { loggedEvents.value.append($0) }),
            dailyCompletionReminderUseCase: makeDailyCompletionReminderUseCase(preferenceClient: preferenceClient),
            timeZone: { timeZone },
            calendar: { .japanese },
            writeTimeout: .milliseconds(200),
            logOutDeletionTimeout: .milliseconds(200)
        )
    }

    func clearEntries() {
        entries = []
    }

    func setActivities(_ activities: [ThanksLiveActivitySnapshot]) {
        self.activities = activities
    }

    func append(_ entry: Entry) {
        entries.append(entry)
    }

    private func saveIsEnabled(_ isEnabled: Bool) {
        self.isEnabled = isEnabled
        entries.append(.saveIsEnabled(isEnabled))
    }

    private func saveMayHaveStoredTokens(_ mayHaveStoredTokens: Bool) {
        self.mayHaveStoredTokens = mayHaveStoredTokens
    }

    private func saveIsReceivable(_ isReceivable: Bool) {
        self.isReceivable = isReceivable
        entries.append(.saveIsReceivable(isReceivable))
    }

}

private extension LiveActivityFake {

    nonisolated func makeLiveActivityClient() -> ThanksLiveActivityClient {
        let isSupported = isSupported
        let areActivitiesEnabled = areActivitiesEnabled
        return .init(
            isSupported: { isSupported },
            areActivitiesEnabled: { areActivitiesEnabled },
            activities: { await self.activities },
            update: { id, progress in await self.append(.update(id: id, progress: progress)) },
            end: { id, progress, dismissal in
                await self.append(.end(id: id, progress: progress, dismissal: dismissal))
            }
        )
    }

    nonisolated func makeTokenClient() -> LiveActivityTokenClient {
        let failsToSavePushToStartToken = failsToSavePushToStartToken
        let deletionNeverFinishes = deletionNeverFinishes
        return .init(
            savePushToStartToken: { accountId, token in
                await self.append(.savePushToStartToken(accountId: accountId, token: token))
                if failsToSavePushToStartToken {
                    throw SaveError()
                }
            },
            saveUpdateToken: { accountId, token in
                await self.append(.saveUpdateToken(accountId: accountId, token: token))
            },
            deleteUpdateToken: { accountId in await self.append(.deleteUpdateToken(accountId: accountId)) },
            delete: { accountId in
                await self.append(.delete(accountId: accountId))
                if deletionNeverFinishes {
                    // オフラインでサーバーの応答が返らない状態。キャンセルも見ない
                    try? await Task.sleep(for: .seconds(60))
                }
            }
        )
    }

    nonisolated func makePreferenceClient() -> ThanksLiveActivityPreferenceClient {
        .init(
            loadIsEnabled: { await self.isEnabled },
            saveIsEnabled: { await self.saveIsEnabled($0) },
            loadIsReceivable: { await self.isReceivable },
            saveIsReceivable: { await self.saveIsReceivable($0) },
            loadMayHaveStoredTokens: { await self.mayHaveStoredTokens },
            saveMayHaveStoredTokens: { await self.saveMayHaveStoredTokens($0) }
        )
    }

    nonisolated func makeDailyCompletionReminderUseCase(
        preferenceClient: ThanksLiveActivityPreferenceClient
    ) -> DailyCompletionReminderUseCase {
        let completedDayIdentifier = completedDayIdentifier
        return .init(
            client: .init(
                loadSetting: { .init(isEnabled: true, hour: 23, minute: 0) },
                loadCompletedDayIdentifier: { completedDayIdentifier },
                schedule: { await self.append(.scheduleReminder($0)) },
                cancel: { await self.append(.cancelReminder($0)) }
            ),
            liveActivityPreferenceClient: preferenceClient
        )
    }

}
