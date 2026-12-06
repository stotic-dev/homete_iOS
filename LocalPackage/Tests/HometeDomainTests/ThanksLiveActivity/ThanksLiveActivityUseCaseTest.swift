//
//  ThanksLiveActivityUseCaseTest.swift
//  LocalPackage
//

import Foundation
@testable import HometeDomain
import Testing

enum ThanksLiveActivityUseCaseTest {

    struct TokenCase {}
    struct RefreshCase {}
    struct ReminderCase {}
    struct SyncProgressCase {}
    struct SettingCase {}
    struct SignOutCase {}

}

// MARK: - トークンの登録

extension ThanksLiveActivityUseCaseTest.TokenCase {

    @Test("受け取れる端末でpush-to-startのトークンを受け取ると、保存して受け取れる端末にする")
    func receivePushToStartToken_eligible_savesTokenAndMarksReceivable() async {
        // Arrange

        let fake = LiveActivityFake()
        let sut = fake.makeUseCase()
        let expected: [LiveActivityFake.Entry] = [
            .savePushToStartToken(accountId: "me", token: "start-token"),
            .saveIsReceivable(true),
        ]

        // Act

        await sut.receivePushToStartToken("start-token", now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("トークンをサーバーに保存できなければ、受け取れない端末のままにする")
    func receivePushToStartToken_saveFailed_staysNotReceivable() async {
        // Arrange

        let fake = LiveActivityFake(failsToSavePushToStartToken: true)
        let sut = fake.makeUseCase()
        let expected: [LiveActivityFake.Entry] = [
            .savePushToStartToken(accountId: "me", token: "start-token"),
            .saveIsReceivable(false),
        ]

        // Act

        await sut.receivePushToStartToken("start-token", now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("ログイン前に受け取ったトークンは保存せず、受け取れない端末のままにする")
    func receivePushToStartToken_notLoggedIn_doesNotSave() async {
        // Arrange

        let fake = LiveActivityFake(accountId: nil)
        let sut = fake.makeUseCase()
        let expected: [LiveActivityFake.Entry] = [.saveIsReceivable(false)]

        // Act

        await sut.receivePushToStartToken("start-token", now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("同じアカウント・同じトークンは、判定し直しても書き直さない")
    func refresh_sameToken_doesNotSaveAgain() async {
        // Arrange

        let fake = LiveActivityFake()
        let sut = fake.makeUseCase()
        await sut.receivePushToStartToken("start-token", now: thanksReminderNight)
        await fake.clearEntries()
        let expected: [LiveActivityFake.Entry] = [.saveIsReceivable(true)]

        // Act

        await sut.refresh(now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("ログインしているアカウントが変わったら、同じトークンでもそのアカウントに保存し直す")
    func refresh_accountChanged_savesAgain() async {
        // Arrange

        let fake = LiveActivityFake()
        let sut = fake.makeUseCase()
        await sut.receivePushToStartToken("start-token", now: thanksReminderNight)
        await fake.clearEntries()
        fake.accountId.value = "other"
        let expected: [LiveActivityFake.Entry] = [
            .savePushToStartToken(accountId: "other", token: "start-token"),
            .saveIsReceivable(true),
        ]

        // Act

        await sut.refresh(now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("開始されたLive Activityの更新用トークンを受け取ると保存する")
    func receiveUpdateToken_eligible_savesUpdateToken() async {
        // Arrange

        let fake = LiveActivityFake()
        let sut = fake.makeUseCase()
        let expected: [LiveActivityFake.Entry] = [.saveUpdateToken(accountId: "me", token: "update-token")]

        // Act

        await sut.receiveUpdateToken(
            .init(activity: .init(id: "a", day: "2026-12-05", progress: nil), token: "update-token"),
            now: thanksReminderNight
        )

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("アプリを開いている間に開始されたら、数えておいた件数をすぐに出す")
    func receiveUpdateToken_hasLatestProgress_appliesProgress() async {
        // Arrange

        let fake = LiveActivityFake()
        let sut = fake.makeUseCase()
        await sut.syncProgress(.init(totalCount: 3, remainingCount: 2), now: thanksReminderNight)
        await fake.setActivities([.init(id: "a", day: "2026-12-05", progress: nil)])
        let expected: [LiveActivityFake.Entry] = [
            .saveUpdateToken(accountId: "me", token: "update-token"),
            .update(id: "a", progress: .init(totalCount: 3, remainingCount: 2)),
        ]

        // Act

        await sut.receiveUpdateToken(
            .init(activity: .init(id: "a", day: "2026-12-05", progress: nil), token: "update-token"),
            now: thanksReminderNight
        )

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("バックグラウンドに入った後に開始されたら、数えておいた件数を出さず終了もしない")
    func receiveUpdateToken_afterEnteringBackground_doesNotApplyStaleProgress() async {
        // Arrange
        // ありがとうを伝え終えてからバックグラウンドに入り、その間に同居人が別の家事を完了して21:00に開始された

        let fake = LiveActivityFake()
        let sut = fake.makeUseCase()
        await sut.syncProgress(.init(totalCount: 2, remainingCount: 0), now: thanksReminderNight)
        await sut.enterBackground()
        await fake.setActivities([.init(id: "a", day: "2026-12-05", progress: nil)])
        let expected: [LiveActivityFake.Entry] = [
            .saveUpdateToken(accountId: "me", token: "update-token"),
        ]

        // Act

        await sut.receiveUpdateToken(
            .init(activity: .init(id: "a", day: "2026-12-05", progress: nil), token: "update-token"),
            now: thanksReminderNight
        )

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("バックグラウンドから前面に戻って判定し直しても、バックグラウンドに入る前の件数は出さない")
    func refresh_afterEnteringBackground_doesNotApplyStaleProgress() async {
        // Arrange

        let fake = LiveActivityFake()
        let sut = fake.makeUseCase()
        await sut.syncProgress(.init(totalCount: 2, remainingCount: 0), now: thanksReminderNight)
        await sut.enterBackground()
        await fake.setActivities([.init(id: "a", day: "2026-12-05", progress: nil)])
        await fake.clearEntries()
        let expected: [LiveActivityFake.Entry] = [.saveIsReceivable(false)]

        // Act

        await sut.refresh(now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("設定がOFFなら、更新用トークンを受け取っても保存しない")
    func receiveUpdateToken_settingDisabled_doesNotSave() async {
        // Arrange

        let fake = LiveActivityFake(isEnabled: false)
        let sut = fake.makeUseCase()
        let expected: [LiveActivityFake.Entry] = []

        // Act

        await sut.receiveUpdateToken(
            .init(activity: .init(id: "a", day: "2026-12-05", progress: nil), token: "update-token"),
            now: thanksReminderNight
        )

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

}

// MARK: - 判定し直し

extension ThanksLiveActivityUseCaseTest.RefreshCase {

    @Test("受け取れていた端末で設定がOFFになると、表示中のものを終了してトークンを消す")
    func refresh_settingDisabled_endsActivitiesAndDeletesTokens() async {
        // Arrange

        let fake = LiveActivityFake(
            isEnabled: false,
            isReceivable: true,
            activities: [.init(id: "a", day: "2026-12-05", progress: nil)]
        )
        let sut = fake.makeUseCase()
        let expected: [LiveActivityFake.Entry] = [
            .end(id: "a", progress: nil, dismissal: .immediate),
            .delete(accountId: "me"),
            .saveIsReceivable(false),
        ]

        // Act

        await sut.refresh(now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("保存できたと分からなかったトークンも、設定をOFFにしたら消す")
    func updateIsEnabled_disabledAfterUnconfirmedSave_deletesTokens() async {
        // Arrange
        // 保存を待ちきれなかった書き込みは取り消されず、通信が戻るとサーバーに届く

        let fake = LiveActivityFake(failsToSavePushToStartToken: true)
        let sut = fake.makeUseCase()
        await sut.receivePushToStartToken("start-token", now: thanksReminderNight)
        await fake.clearEntries()
        let expected: [LiveActivityFake.Entry] = [
            .saveIsEnabled(false),
            .delete(accountId: "me"),
            .saveIsReceivable(false),
        ]

        // Act

        _ = await sut.updateIsEnabled(false, now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("消した後は、判定し直しても削除を書き直さない")
    func refresh_afterDeletingUnconfirmedTokens_doesNotDeleteAgain() async {
        // Arrange

        let fake = LiveActivityFake(failsToSavePushToStartToken: true)
        let sut = fake.makeUseCase()
        await sut.receivePushToStartToken("start-token", now: thanksReminderNight)
        _ = await sut.updateIsEnabled(false, now: thanksReminderNight)
        await fake.clearEntries()
        let expected: [LiveActivityFake.Entry] = [.saveIsReceivable(false)]

        // Act

        await sut.refresh(now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("日本時間でない端末は、一度も登録していなければ削除も書かない")
    func refresh_outsideJapanNeverRegistered_doesNotDelete() async {
        // Arrange

        let fake = LiveActivityFake(timeZoneIdentifier: "America/New_York")
        let sut = fake.makeUseCase()
        let expected: [LiveActivityFake.Entry] = [.saveIsReceivable(false)]

        // Act

        await sut.refresh(now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("OSの設定で許可されていない端末は、受け取れない端末にする")
    func refresh_activitiesDisabled_marksNotReceivable() async {
        // Arrange

        let fake = LiveActivityFake(areActivitiesEnabled: false, isReceivable: true)
        let sut = fake.makeUseCase()
        let expected: [LiveActivityFake.Entry] = [
            .delete(accountId: "me"),
            .saveIsReceivable(false),
        ]

        // Act

        await sut.refresh(now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("0:00の終了が届かなかった前日のLive Activityは、すぐに終了して更新用トークンを消す")
    func receivePushToStartToken_staleActivity_endsImmediatelyAndDeletesUpdateToken() async {
        // Arrange

        let fake = LiveActivityFake(activities: [.init(id: "old", day: "2026-12-04", progress: nil)])
        let sut = fake.makeUseCase()
        let expected: [LiveActivityFake.Entry] = [
            .savePushToStartToken(accountId: "me", token: "start-token"),
            .end(id: "old", progress: nil, dismissal: .immediate),
            .deleteUpdateToken(accountId: "me"),
            .saveIsReceivable(true),
        ]

        // Act

        await sut.receivePushToStartToken("start-token", now: thanksReminderMorning)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("今日のLive Activityも出ていれば、前日のものだけ終了して更新用トークンは残す")
    func receivePushToStartToken_staleAndTodayActivities_keepsUpdateToken() async {
        // Arrange

        let fake = LiveActivityFake(
            activities: [
                .init(id: "old", day: "2026-12-04", progress: nil),
                .init(id: "today", day: "2026-12-05", progress: nil),
            ]
        )
        let sut = fake.makeUseCase()
        let expected: [LiveActivityFake.Entry] = [
            .savePushToStartToken(accountId: "me", token: "start-token"),
            .end(id: "old", progress: nil, dismissal: .immediate),
            .saveIsReceivable(true),
        ]

        // Act

        await sut.receivePushToStartToken("start-token", now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

}

// MARK: - ふりかえり通知

extension ThanksLiveActivityUseCaseTest.ReminderCase {

    @Test("受け取れる端末になったら、今日のふりかえり通知を取り消す")
    func receivePushToStartToken_becameReceivable_cancelsTodayReminder() async {
        // Arrange

        let fake = LiveActivityFake(completedDayIdentifier: "dailyCompletionReminder-2026-12-5")
        let sut = fake.makeUseCase()
        let expected: [LiveActivityFake.Entry] = [
            .savePushToStartToken(accountId: "me", token: "start-token"),
            .saveIsReceivable(true),
            .cancelReminder("dailyCompletionReminder-2026-12-5"),
        ]

        // Act

        await sut.receivePushToStartToken("start-token", now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

    @Test("受け取れない端末になったら、今日のふりかえり通知を予約し直す")
    func refresh_becameNotReceivable_schedulesTodayReminder() async {
        // Arrange

        let fake = LiveActivityFake(
            isEnabled: false,
            isReceivable: true,
            completedDayIdentifier: "dailyCompletionReminder-2026-12-5"
        )
        let sut = fake.makeUseCase()
        let expected: [LiveActivityFake.Entry] = [
            .delete(accountId: "me"),
            .saveIsReceivable(false),
            .scheduleReminder(
                .init(
                    identifier: "dailyCompletionReminder-2026-12-5",
                    fireDateComponents: DateComponents(year: 2026, month: 12, day: 5, hour: 23, minute: 0)
                )
            ),
        ]

        // Act

        await sut.refresh(now: thanksReminderNight)

        // Assert

        let actual = await fake.entries
        #expect(actual == expected)
    }

}
