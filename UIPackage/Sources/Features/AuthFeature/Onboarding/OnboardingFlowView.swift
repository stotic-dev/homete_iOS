//
//  OnboardingFlowView.swift
//  LocalPackage
//

import AuthFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SwiftUI

/// アカウント登録直後のオンボーディングを順番に案内する画面
///
/// ステップの並びと今のステップの画面は`OnboardingFlowViewModel`が持ち、このViewはつなぐだけにする。
/// 全ステップを終えた時点でログイン状態へ遷移する
public struct OnboardingFlowView: View {

    @Environment(\.launchStateProxy) var launchStateProxy
    @Environment(\.appDependencies) var appDependencies
    @Environment(AccountStore.self) var accountStore
    @Environment(AccountAuthStore.self) var accountAuthStore
    @Environment(PendingInvitationStore.self) var pendingInvitationStore
    @Environment(SentInvitationStore.self) var sentInvitationStore

    let authInfo: AccountAuthResult
    let authSubscriptionSyncUseCase: AuthSubscriptionSyncUseCase

    public init(authInfo: AccountAuthResult, authSubscriptionSyncUseCase: AuthSubscriptionSyncUseCase) {
        self.authInfo = authInfo
        self.authSubscriptionSyncUseCase = authSubscriptionSyncUseCase
    }

    public var body: some View {
        OnboardingFlowContent(viewModel: .init(
            authInfo: authInfo,
            dependencies: .init(
                authSubscriptionSyncUseCase: authSubscriptionSyncUseCase,
                notificationPermissionUseCase: appDependencies.notificationPermissionUseCase,
                analyticsClient: appDependencies.analyticsClient,
                cohabitantInvitationClient: appDependencies.cohabitantInvitationClient,
                pasteboardClient: appDependencies.pasteboardClient,
                isInvitationAvailable: CohabitantInvitationLink.isAvailable,
                accountStore: accountStore,
                accountAuthStore: accountAuthStore,
                pendingInvitationStore: pendingInvitationStore,
                sentInvitationStore: sentInvitationStore
            ),
            onFinish: { [launchStateProxy] context in launchStateProxy(.entered(context)) }
        ))
    }

}

/// ViewModelを作って持ち、今のステップの画面へつなぐ
private struct OnboardingFlowContent: View {

    @State var viewModel: OnboardingFlowViewModel

    init(viewModel: @autoclosure () -> OnboardingFlowViewModel) {
        _viewModel = State(wrappedValue: viewModel())
    }

    var body: some View {
        VStack(spacing: .space8) {
            ZStack {
                switch viewModel.content {
                case let .registration(registration):
                    RegistrationAccountScreen(viewModel: registration)

                case let .partnerRegistration(partnerRegistration):
                    PartnerRegistrationScreen(viewModel: partnerRegistration)
                        // P2Pでの登録画面は、ログイン後と同じくログイン中のアカウントを環境から読む
                        .environment(
                            \.loginContext,
                            LoginContext(
                                account: partnerRegistration.account,
                                isAnonymous: viewModel.authInfo.isAnonymous
                            )
                        )
                        .transition(stepTransition)

                case let .accountLink(accountLink):
                    AccountLinkContent(viewModel: accountLink)
                        .transition(stepTransition)

                case let .premiumIntroduction(premiumIntroduction):
                    PremiumIntroductionScreen(viewModel: premiumIntroduction)
                        .transition(stepTransition)

                case let .notificationPermission(notificationPermission):
                    OnboardingNotificationPermissionGuideView(viewModel: notificationPermission)
                        .transition(stepTransition)

                case nil:
                    EmptyView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            OnboardingProgressIndicator(steps: viewModel.state.steps, currentStep: viewModel.state.step)
        }
        .padding(.bottom, .space16)
        // 各ステップの背景は進捗の上で切れるため、進捗の下と安全領域まで画面全体を同じ背景で塗る
        .background(.backgroundScreen)
        .animation(.spring, value: viewModel.state.step)
        .task {
            viewModel.send(.appeared)
        }
    }

}

private extension OnboardingFlowContent {

    var stepTransition: AnyTransition {
        .asymmetric(
            insertion: .push(from: .trailing),
            removal: .opacity
        )
    }

}
