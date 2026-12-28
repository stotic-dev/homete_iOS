//
//  PremiumIntroductionViewModel.swift
//  LocalPackage
//

import HometeDomain
import Observation

/// オンボーディングでプレミアムプランの特典を説明し、Paywallへの導線を出す画面
///
/// iOSの`PremiumIntroductionScreen`とCLI・行動テストが同じものを使う（doc/adr/0072）。Paywallの中身は`PaywallViewModel`
@MainActor
@Observable
public final class PremiumIntroductionViewModel {

    public struct State: Equatable, Sendable {

        /// Paywallを全画面で出しているか
        public var isPresentingPaywall: Bool

        public init(isPresentingPaywall: Bool = false) {
            self.isPresentingPaywall = isPresentingPaywall
        }

    }

    public enum Action: Equatable, Sendable {

        case appeared
        /// 「プランを見る」を押した
        case showPaywallTapped
        /// Paywallが閉じ始めた
        case paywallClosed
        /// Paywallが閉じ終わった。購入したかに関わらず次へ進む
        case paywallDismissed
        /// 「あとで」を押した
        case skipTapped

    }

    public private(set) var state = State()

    @ObservationIgnored private let analyticsClient: AnalyticsClient
    @ObservationIgnored private var onNext: (@MainActor () -> Void)?

    /// - Parameter onNext: この画面での操作が終わり、次のステップへ進むとき
    public init(analyticsClient: AnalyticsClient, onNext: @escaping @MainActor () -> Void) {
        self.analyticsClient = analyticsClient
        self.onNext = onNext
    }

    public func send(_ action: Action) {
        switch action {
        case .appeared:
            analyticsClient.log(.onboarding(.premiumIntroductionShown))

        case .showPaywallTapped:
            state.isPresentingPaywall = true

        case .paywallClosed:
            state.isPresentingPaywall = false

        case .paywallDismissed:
            state.isPresentingPaywall = false
            next()

        case .skipTapped:
            analyticsClient.log(.onboarding(.premiumIntroductionSkipped))
            next()
        }
    }

}

private extension PremiumIntroductionViewModel {

    /// 次のステップへ進んだら、この画面には戻らない
    func next() {
        let onNext = onNext
        self.onNext = nil
        onNext?()
    }

}
