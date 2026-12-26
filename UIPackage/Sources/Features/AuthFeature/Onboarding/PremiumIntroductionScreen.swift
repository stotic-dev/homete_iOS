//
//  PremiumIntroductionScreen.swift
//  LocalPackage
//

import AuthFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SwiftUI

/// オンボーディングでプレミアムプランの特典を説明し、Paywallへの導線を提供する画面
///
/// 状態は`PremiumIntroductionViewModel`が持ち、このViewはつなぐだけにする
struct PremiumIntroductionScreen: View {

    @Environment(\.routeResolver) var router

    let viewModel: PremiumIntroductionViewModel

    var body: some View {
        PremiumIntroductionView(
            onTapShowPaywall: { viewModel.send(.showPaywallTapped) },
            onTapSkip: { viewModel.send(.skipTapped) }
        )
        .onAppear {
            viewModel.send(.appeared)
        }
        .fullScreenCoverOnIOS(
            isPresented: isPresentedPaywall,
            onDismiss: { viewModel.send(.paywallDismissed) },
            content: { router.resolve(.paywall(step: .onboarding)) }
        )
        .trackScreenView(.onboardingPremiumIntroduction)
    }

}

// MARK: プレゼンテーションロジック

private extension PremiumIntroductionScreen {

    var isPresentedPaywall: Binding<Bool> {
        .init(
            get: { viewModel.state.isPresentingPaywall },
            set: { isPresented in
                if !isPresented {
                    viewModel.send(.paywallClosed)
                }
            }
        )
    }

}
