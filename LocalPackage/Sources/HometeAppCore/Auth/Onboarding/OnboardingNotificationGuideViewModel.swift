//
//  OnboardingNotificationGuideViewModel.swift
//  LocalPackage
//

import HometeDomain
import Observation

/// オンボーディングでプッシュ通知の役割を説明し、権限のリクエストを出す画面
///
/// iOSの`OnboardingNotificationPermissionGuideView`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// OSの許可のダイアログは`NotificationPermissionUseCase`（`NotificationPermissionClient`）の先で出す
@MainActor
@Observable
public final class OnboardingNotificationGuideViewModel {

    public struct State: Equatable, Sendable {

        /// 権限のリクエスト・スキップの記録の途中か。途中の操作は捨てる
        public var isProcessing: Bool

        public init(isProcessing: Bool = false) {
            self.isProcessing = isProcessing
        }

    }

    public enum Action: Equatable, Sendable {

        /// 「通知をオンにする」を押した
        case enableTapped
        /// 「あとで」を押した
        case skipTapped

    }

    enum Message {

        case action(Action)
        case finished

    }

    public private(set) var state = State()

    @ObservationIgnored private let notificationPermissionUseCase: NotificationPermissionUseCase
    @ObservationIgnored private let analyticsClient: AnalyticsClient
    @ObservationIgnored private let tasks: TaskTracker
    @ObservationIgnored private var onNext: (@MainActor () -> Void)?

    /// - Parameter onNext: この画面での操作が終わり、次のステップへ進むとき
    public init(
        notificationPermissionUseCase: NotificationPermissionUseCase,
        analyticsClient: AnalyticsClient,
        tasks: TaskTracker = TaskTracker(),
        onNext: @escaping @MainActor () -> Void
    ) {
        self.notificationPermissionUseCase = notificationPermissionUseCase
        self.analyticsClient = analyticsClient
        self.tasks = tasks
        self.onNext = onNext
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}

// MARK: - 状態の変更

private extension OnboardingNotificationGuideViewModel {

    func update(_ message: Message) {
        switch message {
        case .action(.enableTapped):
            guard !state.isProcessing else { return }
            state.isProcessing = true
            requestPermission()

        case .action(.skipTapped):
            guard !state.isProcessing else { return }
            state.isProcessing = true
            skip()

        case .finished:
            state.isProcessing = false
            // 次のステップへ進んだら、この画面には戻らない
            let onNext = onNext
            self.onNext = nil
            onNext?()
        }
    }

    /// 許可されたかどうかに関わらず、リクエストを終えたら次へ進む
    func requestPermission() {
        tasks.run { [notificationPermissionUseCase, analyticsClient] in
            let isGranted = await notificationPermissionUseCase.requestOnOnboarding()
            analyticsClient.log(.notificationPermission(.permissionRequested(step: .onboarding, isGranted: isGranted)))
            self.update(.finished)
        }
    }

    /// スキップした直後にホームで再びダイアログが出ないよう、案内済みであることをUseCaseに記録してから次へ進む
    func skip() {
        tasks.run { [notificationPermissionUseCase, analyticsClient] in
            await notificationPermissionUseCase.skipOnOnboarding()
            analyticsClient.log(.notificationPermission(.skipped(step: .onboarding)))
            self.update(.finished)
        }
    }

}
