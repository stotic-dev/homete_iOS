//
//  DailyCompletionReminderSettingViewModel.swift
//  LocalPackage
//

import Foundation
import HometeDomain
import Observation

/// 通知が許可されているときの通知設定の状態（ふりかえり通知・ありがとうを促すLive Activity・お知らせの通知）
///
/// UIからは`state`を読み、操作は`send(_:)`で送る（doc/adr/0072）。切り替えたらその場で表示を変え、保存は後から行う。
@MainActor
@Observable
public final class DailyCompletionReminderSettingViewModel {

    public struct State: Equatable, Sendable {

        /// ふりかえり通知の設定。読み込むまでは初期値
        public var setting: DailyCompletionReminderSetting
        /// お知らせの通知を受け取る設定か。未設定の端末は受け取る設定になるため、読み込むまではオン
        public var isAnnouncementNotificationEnabled: Bool
        /// ありがとうを促すLive Activityの設定。読み込むまでは項目を出さない
        public var liveActivityState: ThanksLiveActivitySettingState

        public init(
            setting: DailyCompletionReminderSetting = .initial,
            isAnnouncementNotificationEnabled: Bool = true,
            liveActivityState: ThanksLiveActivitySettingState = .unavailable
        ) {
            self.setting = setting
            self.isAnnouncementNotificationEnabled = isAnnouncementNotificationEnabled
            self.liveActivityState = liveActivityState
        }

    }

    public enum Action: Equatable, Sendable {

        /// 画面を開いた
        case appeared
        /// アプリが前面に戻った（設定アプリでLive Activityを許可して戻ってきたときに、案内を消す）
        case becameActive
        /// ふりかえり通知のオン・オフを切り替えた
        case enabledChanged(Bool)
        /// ふりかえり通知の時刻を変えた
        case timeChanged(hour: Int, minute: Int)
        /// Live Activityのオン・オフを切り替えた
        case liveActivityEnabledChanged(Bool)
        /// Live Activityの案内で「設定を開く」を押した
        case openSystemSettingsTapped
        /// お知らせの通知のオン・オフを切り替えた
        case announcementNotificationEnabledChanged(Bool)

    }

    enum Message {

        case action(Action)
        case loaded(DailyCompletionReminderSetting, isAnnouncementNotificationEnabled: Bool)
        case liveActivityStateLoaded(ThanksLiveActivitySettingState)
        case liveActivityUpdated(ThanksLiveActivitySettingState)

    }

    public private(set) var state = State()

    @ObservationIgnored private let dailyCompletionReminderUseCase: DailyCompletionReminderUseCase
    @ObservationIgnored private let announcementTopicUseCase: AnnouncementTopicUseCase
    @ObservationIgnored private let thanksLiveActivityUseCase: ThanksLiveActivityUseCase
    @ObservationIgnored private let openSystemSettings: @MainActor () -> Void
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let now: @MainActor () -> Date
    @ObservationIgnored private let tasks: TaskTracker
    /// 直前のLive Activityの設定の切り替え
    /// - Note: 素早く切り替えると保存とトークンの登録が前後するため、前の切り替えを待ってから次を行う
    @ObservationIgnored private var liveActivityUpdate: Task<Void, Never>?
    /// 直前のお知らせの通知の切り替え
    /// - Note: 素早く切り替えると、保存と購読の切り替えが前後して設定と購読が食い違うため、前の切り替えを待ってから次を行う
    @ObservationIgnored private var announcementUpdate: Task<Void, Never>?

    /// - Parameters:
    ///   - openSystemSettings: 設定アプリのこのアプリの設定を開く
    ///   - now: 通知・Live Activityを予約し直すときの時刻
    public init(
        dailyCompletionReminderUseCase: DailyCompletionReminderUseCase,
        announcementTopicUseCase: AnnouncementTopicUseCase,
        thanksLiveActivityUseCase: ThanksLiveActivityUseCase,
        openSystemSettings: @escaping @MainActor () -> Void,
        calendar: Calendar,
        now: @escaping @MainActor () -> Date,
        tasks: TaskTracker
    ) {
        self.dailyCompletionReminderUseCase = dailyCompletionReminderUseCase
        self.announcementTopicUseCase = announcementTopicUseCase
        self.thanksLiveActivityUseCase = thanksLiveActivityUseCase
        self.openSystemSettings = openSystemSettings
        self.calendar = calendar
        self.now = now
        self.tasks = tasks
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}

// MARK: - 状態の変更

private extension DailyCompletionReminderSettingViewModel {

    func update(_ message: Message) {
        switch message {
        case let .action(action):
            handle(action)

        case let .loaded(setting, isAnnouncementNotificationEnabled):
            state.setting = setting
            state.isAnnouncementNotificationEnabled = isAnnouncementNotificationEnabled

        case let .liveActivityStateLoaded(liveActivityState):
            state.liveActivityState = liveActivityState

        case let .liveActivityUpdated(liveActivityState):
            // 後から切り替えられていたら、その切り替えの結果で表示する
            guard liveActivityState.isEnabled == state.liveActivityState.isEnabled else { return }
            state.liveActivityState = liveActivityState
        }
    }

    func handle(_ action: Action) {
        switch action {
        case .appeared:
            load()

        case .becameActive:
            loadLiveActivityState()

        case let .enabledChanged(isEnabled):
            saveSetting(state.setting.updateIsEnabled(isEnabled))

        case let .timeChanged(hour, minute):
            saveSetting(state.setting.updateTime(hour: hour, minute: minute))

        case let .liveActivityEnabledChanged(isEnabled):
            state.liveActivityState = .init(
                isAvailable: state.liveActivityState.isAvailable,
                isEnabled: isEnabled,
                areActivitiesEnabled: state.liveActivityState.areActivitiesEnabled
            )
            updateLiveActivity(isEnabled: isEnabled)

        case .openSystemSettingsTapped:
            openSystemSettings()

        case let .announcementNotificationEnabledChanged(isEnabled):
            state.isAnnouncementNotificationEnabled = isEnabled
            updateAnnouncement(isEnabled: isEnabled)
        }
    }

    func load() {
        tasks.run { [dailyCompletionReminderUseCase, announcementTopicUseCase, thanksLiveActivityUseCase] in
            let setting = await dailyCompletionReminderUseCase.loadSetting()
            let isAnnouncementNotificationEnabled = await announcementTopicUseCase.isEnabled()
            self.update(.loaded(setting, isAnnouncementNotificationEnabled: isAnnouncementNotificationEnabled))
            let liveActivityState = await thanksLiveActivityUseCase.loadSettingState()
            self.update(.liveActivityStateLoaded(liveActivityState))
        }
    }

    func loadLiveActivityState() {
        tasks.run { [thanksLiveActivityUseCase] in
            let liveActivityState = await thanksLiveActivityUseCase.loadSettingState()
            self.update(.liveActivityStateLoaded(liveActivityState))
        }
    }

    func saveSetting(_ setting: DailyCompletionReminderSetting) {
        state.setting = setting
        tasks.run { [dailyCompletionReminderUseCase, calendar, now] in
            await dailyCompletionReminderUseCase.updateSetting(setting, now: now(), calendar: calendar)
        }
    }

    func updateLiveActivity(isEnabled: Bool) {
        let previous = liveActivityUpdate
        let update = Task { [thanksLiveActivityUseCase, now] in
            await previous?.value
            let liveActivityState = await thanksLiveActivityUseCase.updateIsEnabled(isEnabled, now: now())
            self.update(.liveActivityUpdated(liveActivityState))
        }
        liveActivityUpdate = update
        // テスト・CLIで終わるのを待てるよう、TaskTrackerにも載せる
        tasks.run { await update.value }
    }

    func updateAnnouncement(isEnabled: Bool) {
        let previous = announcementUpdate
        let update = Task { [announcementTopicUseCase] in
            await previous?.value
            await announcementTopicUseCase.update(isEnabled: isEnabled)
        }
        announcementUpdate = update
        tasks.run { await update.value }
    }

}
