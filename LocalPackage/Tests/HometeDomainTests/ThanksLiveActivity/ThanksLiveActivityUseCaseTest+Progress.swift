//
//  ThanksLiveActivityUseCaseTest+Progress.swift
//  LocalPackage
//

import Foundation
@testable import HometeDomain
import Testing

// MARK: - 進み具合

extension ThanksLiveActivityUseCaseTest.SyncProgressCase {

    @Test("件数が変わったら、今日のLive Activityだけを更新する")
    func syncProgress_changed_updatesTodayActivity() async {
        // Arrange

        let fake = LiveActivityFake(
            activities: [
                .init(id: "today", day: "2026-12-05", progress: .init(totalCount: 3, remainingCount: 2)),
                .init(id: "old", day: "2026-12-04", progress: nil),
            ]
        )
        let sut = fake.makeUseCase()
        let expected: [LiveActivityFake.Entry] = [
            .update(id: "today", progress: .init(totalCount: 3, remainingCount: 1)),
        ]

        // Act

        await sut.syncProgress(.init(totalCount: 3, remainingCount: 1), now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("件数が変わっていなければ更新しない")
    func syncProgress_unchanged_doesNothing() async {
        // Arrange

        let fake = LiveActivityFake(
            activities: [.init(id: "today", day: "2026-12-05", progress: .init(totalCount: 3, remainingCount: 2))]
        )
        let sut = fake.makeUseCase()
        let expected: [LiveActivityFake.Entry] = []

        // Act

        await sut.syncProgress(.init(totalCount: 3, remainingCount: 2), now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("伝え終えたら、一周したリングで終了して5分後に消し、更新用トークンを消す")
    func syncProgress_completed_endsAfterDelayAndDeletesUpdateToken() async {
        // Arrange

        let fake = LiveActivityFake(
            activities: [.init(id: "today", day: "2026-12-05", progress: .init(totalCount: 3, remainingCount: 1))]
        )
        let sut = fake.makeUseCase()
        let expected: [LiveActivityFake.Entry] = [
            .end(
                id: "today",
                progress: .init(totalCount: 3, remainingCount: 0),
                dismissal: .after(.previewDate(year: 2026, month: 12, day: 5, hour: 22, minute: 5))
            ),
            .deleteUpdateToken(accountId: "me"),
        ]

        // Act

        await sut.syncProgress(.init(totalCount: 3, remainingCount: 0), now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("ありがとうを伝えられる家事が0件と数えたときは、サーバーが開始したものを終了も更新もしない")
    func syncProgress_noThankableItems_doesNothing() async {
        // Arrange

        let fake = LiveActivityFake(
            activities: [.init(id: "today", day: "2026-12-05", progress: .init(totalCount: 3, remainingCount: 1))]
        )
        let sut = fake.makeUseCase()
        let expected: [LiveActivityFake.Entry] = []

        // Act

        await sut.syncProgress(.init(totalCount: 0, remainingCount: 0), now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

}

// MARK: - 設定

extension ThanksLiveActivityUseCaseTest.SettingCase {

    @Test("日本時間でiOS 17.2以上の端末では、設定の項目を出す状態を返す")
    func loadSettingState_available_returnsState() async {
        // Arrange

        let fake = LiveActivityFake(areActivitiesEnabled: false)
        let sut = fake.makeUseCase()
        let expected = ThanksLiveActivitySettingState(isAvailable: true, isEnabled: true, areActivitiesEnabled: false)

        // Act

        let actual = await sut.loadSettingState()

        // Assert

        #expect(actual == expected)
    }

    @Test("push-to-startに対応していない端末では、設定の項目を出さない状態を返す")
    func loadSettingState_unsupported_returnsUnavailable() async {
        // Arrange

        let fake = LiveActivityFake(isSupported: false)
        let sut = fake.makeUseCase()
        let expected = ThanksLiveActivitySettingState(isAvailable: false, isEnabled: true, areActivitiesEnabled: true)

        // Act

        let actual = await sut.loadSettingState()

        // Assert

        #expect(actual == expected)
    }

    @Test("設定をOFFにすると、保存してAnalyticsを送り、トークンを消す")
    func updateIsEnabled_disable_savesLogsAndDeletesTokens() async {
        // Arrange

        let fake = LiveActivityFake(isReceivable: true)
        let sut = fake.makeUseCase()
        let expected = ThanksLiveActivitySettingResult(
            state: .init(isAvailable: true, isEnabled: false, areActivitiesEnabled: true),
            entries: [
                .saveIsEnabled(false),
                .delete(accountId: "me"),
                .saveIsReceivable(false),
            ],
            loggedEvents: [.thanksLiveActivity(.settingChanged(isEnabled: false))]
        )

        // Act

        let state = await sut.updateIsEnabled(false, now: thanksReminderNight)

        // Assert

        let actual = await ThanksLiveActivitySettingResult(
            state: state,
            entries: fake.entries,
            loggedEvents: fake.loggedEvents.value
        )
        #expect(actual == expected)
    }

}

// MARK: - サインアウト

extension ThanksLiveActivityUseCaseTest.SignOutCase {

    @Test("ログアウトの前に、トークンを消し、表示中のものをすぐに終了して受け取れない端末にする")
    func prepareForLogOut_deletesTokensAndEndsActivities() async {
        // Arrange

        let fake = LiveActivityFake(
            isReceivable: true,
            activities: [.init(id: "today", day: "2026-12-05", progress: nil)]
        )
        let sut = fake.makeUseCase()
        let expected: [LiveActivityFake.Entry] = [
            .delete(accountId: "me"),
            .end(id: "today", progress: nil, dismissal: .immediate),
            .saveIsReceivable(false),
        ]

        // Act

        await sut.prepareForLogOut(now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("トークンの削除がサーバーから返らなくても、上限の時間でログアウトの準備を終える")
    func prepareForLogOut_deletionNeverFinishes_finishesAfterTimeout() async {
        // Arrange

        let fake = LiveActivityFake(isReceivable: true, deletionNeverFinishes: true)
        let sut = fake.makeUseCase()
        let expected: [LiveActivityFake.Entry] = [
            .delete(accountId: "me"),
            .saveIsReceivable(false),
        ]

        // Act

        await sut.prepareForLogOut(now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("サインアウトした後は、表示中のものを終了して受け取れない端末にする")
    func handleSignedOut_endsActivitiesAndMarksNotReceivable() async {
        // Arrange

        let fake = LiveActivityFake(
            accountId: nil,
            isReceivable: true,
            activities: [.init(id: "today", day: "2026-12-05", progress: nil)]
        )
        let sut = fake.makeUseCase()
        let expected: [LiveActivityFake.Entry] = [
            .end(id: "today", progress: nil, dismissal: .immediate),
            .saveIsReceivable(false),
        ]

        // Act

        await sut.handleSignedOut(now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

}
