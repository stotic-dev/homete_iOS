//
//  DailyCompletionReminderUseCase.swift
//  LocalPackage
//

import Foundation

/// 今日完了した家事がある日に、ユーザーが決めた時刻へふりかえり通知を予約するUseCase
///
/// 予約のきっかけは2つある。
/// - アプリで家事の一覧を購読している間に、今日の完了家事が見つかったとき（`syncToday`）
/// - 同居人から今日の家事の完了通知が届いたとき（Notification Service Extensionが起動するため、アプリが終了していてもよい）
///   （`handleCompleted`）
///
/// 同居人の端末へのきっかけ（完了通知）は、家事を完了にする関数の中でサーバーが今日の家事で1日1回送る。
///
/// 定期実行のサーバー処理を持たずに済むよう、条件を満たした端末自身がその日の通知を1件だけ予約する。
///
/// ありがとうを促すLive Activityを受け取れる端末では、21:00にLive Activityが出るため予約しない（doc/adr/0073）。
public final class DailyCompletionReminderUseCase: Sendable {

    private let client: DailyCompletionReminderClient
    private let liveActivityPreferenceClient: ThanksLiveActivityPreferenceClient

    public init(
        client: DailyCompletionReminderClient,
        liveActivityPreferenceClient: ThanksLiveActivityPreferenceClient = .previewValue
    ) {
        self.client = client
        self.liveActivityPreferenceClient = liveActivityPreferenceClient
    }

    /// 現在の通知設定を返す
    public func loadSetting() async -> DailyCompletionReminderSetting {
        await client.loadSetting()
    }

    /// 家事の一覧から分かった「今日完了した家事があるか」に合わせて、今日の通知を予約・取消する
    /// - Note: 完了を取り消して0件に戻った場合は、予約済みの通知も取り消す
    public func syncToday(hasCompletedHousework: Bool, now: Date, calendar: Calendar) async {
        let identifier = DailyCompletionReminderRequest.identifier(for: now, calendar: calendar)
        guard hasCompletedHousework else {
            await client.saveCompletedDayIdentifier(nil)
            await client.cancel(identifier)
            return
        }

        await client.saveCompletedDayIdentifier(identifier)
        await scheduleToday(now: now, calendar: calendar)
    }

    /// 同居人から家事の完了を知らせる通知を受け取ったときに、今日の家事なら今日の通知を予約する
    /// - Note: Notification Service Extensionから呼ぶ
    public func handleCompleted(
        _ data: HouseworkCompletedNotificationData,
        now: Date,
        calendar: Calendar
    ) async {
        guard calendar.isDate(data.houseworkDate, inSameDayAs: now) else { return }

        let identifier = DailyCompletionReminderRequest.identifier(for: now, calendar: calendar)
        await client.saveCompletedDayIdentifier(identifier)
        await scheduleToday(now: now, calendar: calendar)
    }

    /// 通知設定を保存し、今日すでに完了した家事があれば新しい設定で予約し直す
    public func updateSetting(_ setting: DailyCompletionReminderSetting, now: Date, calendar: Calendar) async {
        await client.saveSetting(setting)

        let identifier = DailyCompletionReminderRequest.identifier(for: now, calendar: calendar)
        guard await client.loadCompletedDayIdentifier() == identifier else { return }

        await scheduleToday(now: now, calendar: calendar)
    }

    /// 今日すでに完了した家事があれば、今の設定で予約し直す
    /// - Note: Live Activityを受け取れるかどうかが変わったときに呼ぶ。受け取れるようになれば取り消し、受け取れなくなれば予約する
    public func rescheduleToday(now: Date, calendar: Calendar) async {
        let identifier = DailyCompletionReminderRequest.identifier(for: now, calendar: calendar)
        guard await client.loadCompletedDayIdentifier() == identifier else { return }

        await scheduleToday(now: now, calendar: calendar)
    }

}

private extension DailyCompletionReminderUseCase {

    /// 現在の設定で今日の通知を予約する。無効・時刻を過ぎている・Live Activityを受け取れる場合は予約を取り消す
    func scheduleToday(now: Date, calendar: Calendar) async {
        // Live Activityと二重に出さない。受け取れない端末（設定OFF・OSで不許可・トークン未登録など）には従来どおり出す
        guard await !liveActivityPreferenceClient.loadIsReceivable() else {
            await client.cancel(DailyCompletionReminderRequest.identifier(for: now, calendar: calendar))
            return
        }
        let setting = await client.loadSetting()
        guard let request = DailyCompletionReminderRequest.make(
            day: now,
            setting: setting,
            now: now,
            calendar: calendar
        ) else {
            await client.cancel(DailyCompletionReminderRequest.identifier(for: now, calendar: calendar))
            return
        }

        do {
            try await client.schedule(request)
        } catch {
            print("failed to schedule daily completion reminder: \(error)")
        }
    }

}
