//
//  OnboardingFlowViewModel.swift
//  LocalPackage
//

import HometeDomain
import Observation

/// アカウント登録直後のオンボーディングを、ステップの順に案内する
///
/// iOSの`OnboardingFlowView`とCLI・行動テストが同じものを使う（doc/adr/0072）。
/// 今のステップの画面のViewModelを子として持ち、そのステップを終えたら次のステップの画面のViewModelに差し替える。
/// 購入・権限の許可・パートナー登録は強制せずスキップできるが、匿名のままパートナー登録を終えた人のApple連携だけはスキップできない。
/// - Note: 全ステップを終えたら`onFinish`でログイン状態に入る（iOSでは`LaunchStateProxy`へ渡す）
@MainActor
@Observable
public final class OnboardingFlowViewModel {

    public struct State: Equatable, Sendable {

        /// 今案内しているステップ
        public var step: OnboardingStep
        /// 実際に案内するステップの並び（案内が不要なステップは除く）。進捗の分母になる
        public var steps: [OnboardingStep]

        public init(step: OnboardingStep, steps: [OnboardingStep]) {
            self.step = step
            self.steps = steps
        }

    }

    public enum Action: Equatable, Sendable {

        /// 画面を出した。通知の案内が要るかを確かめて、ステップの並びを決め直す
        case appeared

    }

    enum Message {

        case action(Action)
        case shouldGuideNotificationLoaded(Bool)

    }

    /// 今のステップの画面
    public enum StepContent {

        case registration(RegistrationAccountViewModel)
        case partnerRegistration(PartnerRegistrationViewModel)
        case accountLink(AccountLinkViewModel)
        case premiumIntroduction(PremiumIntroductionViewModel)
        case notificationPermission(OnboardingNotificationGuideViewModel)

    }

    public private(set) var state: State
    /// 今のステップの画面。登録したアカウントが無いままパートナー登録へ進んだときだけnil
    /// - Note: 全ステップを終えても最後の画面のまま残す。ログイン後の画面へは起動状態が切り替える
    public private(set) var content: StepContent?
    /// 登録したアカウント。ニックネームの登録を終えるまではnil
    public private(set) var registeredAccount: Account?

    /// オンボーディングを始めたときの認証
    public let authInfo: AccountAuthResult

    @ObservationIgnored private let dependencies: OnboardingDependencies
    @ObservationIgnored private let tasks: TaskTracker
    /// オンボーディングを始めたときに匿名だったか
    /// - Note: 連携すると`authInfo`は匿名でなくなる。連携のステップを並びに残したまま次へ進めるよう、始めたときの値で並びを決める
    @ObservationIgnored private let startedAnonymously: Bool
    /// 通知の権限が未決定で、通知の案内を出すか
    @ObservationIgnored private var shouldGuideNotification = true
    /// パートナー登録で、招待の共有・P2Pでの登録・招待への参加のどれかを終えたか
    @ObservationIgnored private var hasRegisteredPartner = false
    @ObservationIgnored private var onFinish: (@MainActor (LoginContext) -> Void)?

    /// - Parameter onFinish: 全ステップを終えたとき。最新のアカウントと認証でログイン状態に入る
    public init(
        authInfo: AccountAuthResult,
        dependencies: OnboardingDependencies,
        tasks: TaskTracker = TaskTracker(),
        onFinish: @escaping @MainActor (LoginContext) -> Void
    ) {
        self.authInfo = authInfo
        self.dependencies = dependencies
        self.tasks = tasks
        self.onFinish = onFinish
        startedAnonymously = authInfo.isAnonymous
        state = State(
            step: .registration,
            steps: OnboardingStep.steps(
                isAnonymous: authInfo.isAnonymous,
                shouldGuideNotification: true,
                hasRegisteredPartner: false
            )
        )
        content = makeContent(for: .registration)
    }

    public func send(_ action: Action) {
        update(.action(action))
    }

}

// MARK: - 状態の変更

private extension OnboardingFlowViewModel {

    func update(_ message: Message) {
        switch message {
        case .action(.appeared):
            tasks.run { [notificationPermissionUseCase = dependencies.notificationPermissionUseCase] in
                let shouldGuide = await notificationPermissionUseCase.shouldGuideOnOnboarding()
                self.update(.shouldGuideNotificationLoaded(shouldGuide))
            }

        case let .shouldGuideNotificationLoaded(shouldGuide):
            shouldGuideNotification = shouldGuide
            // 確認が返る前にパートナー登録を終えていることがある。その結果を捨てると、Apple連携のステップが並びから消える
            rebuildSteps()
        }
    }

    /// 案内が不要なステップを除いて、進捗の分母を実際に表示する画面数と一致させる
    func rebuildSteps() {
        state.steps = OnboardingStep.steps(
            isAnonymous: startedAnonymously,
            shouldGuideNotification: shouldGuideNotification,
            hasRegisteredPartner: hasRegisteredPartner
        )
    }

    func completedRegistration(_ account: Account) {
        registeredAccount = account
        moveToNextStep()
    }

    /// パートナー登録の結果を受けて並びを組み立て直してから次へ進む（匿名なら次はApple連携になる）
    func completedPartnerRegistration(hasRegisteredPartner: Bool) {
        self.hasRegisteredPartner = hasRegisteredPartner
        rebuildSteps()
        moveToNextStep()
    }

    /// 次のステップへ進む。残りのステップがなければオンボーディングを終える
    func moveToNextStep() {
        guard let nextStep = state.step.next(in: state.steps) else {
            finish()
            return
        }
        state.step = nextStep
        content = makeContent(for: nextStep)
    }

    /// - Note: パートナー登録で参加・P2P登録をするとグループIDが入り、Apple連携をすると匿名でなくなる。
    ///         どちらもオンボーディング中は起動状態に反映されないため、最新のアカウントと認証で入り直す。
    ///         `authInfo`は連携の後の同期が終わるまで匿名のままなので、連携した時点で変わる`AccountAuthStore`の認証を見る
    func finish() {
        guard let account = dependencies.accountStore.account ?? registeredAccount else { return }
        let isAnonymous = dependencies.accountAuthStore.currentAuth.result?.isAnonymous ?? authInfo.isAnonymous
        let onFinish = onFinish
        self.onFinish = nil
        onFinish?(LoginContext(account: account, isAnonymous: isAnonymous))
    }

    /// 子のViewModelは、ステップを終えたことをこのViewModelへ伝える。子を持っているのはこのViewModelなので、弱く捕まえる
    func makeContent(for step: OnboardingStep) -> StepContent? {
        switch step {
        case .registration:
            return .registration(RegistrationAccountViewModel(
                authInfo: authInfo,
                authSubscriptionSyncUseCase: dependencies.authSubscriptionSyncUseCase,
                tasks: tasks,
                onRegistered: { [weak self] in self?.completedRegistration($0) }
            ))

        case .partnerRegistration:
            guard let registeredAccount else { return nil }
            return .partnerRegistration(PartnerRegistrationViewModel(
                account: registeredAccount,
                dependencies: dependencies,
                tasks: tasks,
                onNext: { [weak self] in self?.completedPartnerRegistration(hasRegisteredPartner: $0) }
            ))

        case .accountLink:
            // 匿名のままパートナーと使い始めると、機種変更で共有した家事ごと失われるため、閉じる導線を出さない
            return .accountLink(AccountLinkViewModel(
                entry: .onboarding,
                accountAuthStore: dependencies.accountAuthStore,
                analyticsClient: dependencies.analyticsClient,
                tasks: tasks,
                onClose: nil,
                onCompleted: { [weak self] in self?.moveToNextStep() }
            ))

        case .premiumIntroduction:
            return .premiumIntroduction(PremiumIntroductionViewModel(
                analyticsClient: dependencies.analyticsClient,
                onNext: { [weak self] in self?.moveToNextStep() }
            ))

        case .notificationPermission:
            return .notificationPermission(OnboardingNotificationGuideViewModel(
                notificationPermissionUseCase: dependencies.notificationPermissionUseCase,
                analyticsClient: dependencies.analyticsClient,
                tasks: tasks,
                onNext: { [weak self] in self?.moveToNextStep() }
            ))
        }
    }

}
