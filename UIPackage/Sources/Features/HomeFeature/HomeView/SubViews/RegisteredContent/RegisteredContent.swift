//
//  RegisteredContent.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/09/04.
//

import ContributionFeature
import HomeFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeModel
import HometeUI
import HouseworkFeature
import HouseworkFeatureUI
import SwiftUI

/// グループに所属しているときのダッシュボード
///
/// 購読の状態・家事テンプレートとペイウォールを出すか・子の画面の状態は`DashboardViewModel`が持ち（doc/adr/0072）、
/// ここでは画面遷移と、子のViewModelを各コンポーネントへ渡すことを受け持つ。見た目は`DashboardContent`に任せる。
struct RegisteredContent: View {

    @Environment(\.adComponentResolver) var adComponentResolver
    @Environment(CohabitantStore.self) var cohabiantStore
    @Environment(ContributionStore.self) var contributionStore
    @Environment(HouseworkListStore.self) var houseworkListstore
    @Environment(SubscriptionStore.self) var subscriptionStore
    @Environment(\.isAdsEnabled) var isAdsEnabled
    @Environment(\.routeResolver) var router
    @Environment(\.registeredContentNavigationPath) var navigationPath
    @Environment(\.houseworkTemplateContext) var templateContext
    @Environment(\.cohabitantMembers) var members
    @Environment(\.loginContext.account) var account
    @Environment(\.now) var now
    @Environment(\.calendar) var calendar

    @State var viewModel: DashboardViewModel

    @LoadingState var loadingState

    /// - Parameter onRetry: 「再読み込み」で、渡した時点の日付・アカウント・プランでグループと家事を購読し直す処理
    static func make(onRetry: @escaping @MainActor (DashboardViewModel.Context) async -> Void) -> some View {
        RegisteredContentLoader(onRetry: onRetry)
    }

    var body: some View {
        DashboardContent(
            loadFailure: viewModel.state.loadFailure,
            showsAdvertisement: viewModel.showsAdvertisement,
            isLoading: viewModel.state.isLoading,
            showsTemplateBanner: viewModel.showsTemplateBanner,
            onTapRetry: { viewModel.send(.retryTapped) },
            onTapRemoveAdsPromotion: { viewModel.send(.removeAdsPromotionTapped) },
            onTapTemplateBanner: { viewModel.send(.templateBannerTapped) },
            encouragementComment: {
                EncouragementCommentComponent(viewModel: viewModel.encouragement)
            },
            todaySummary: {
                TodayHouseworkSummaryComponent(
                    viewModel: viewModel.today,
                    menuActions: viewModel.menuActions(for:),
                    onSelectMenuAction: { viewModel.send(.menuActionSelected($0, itemId: $1.id)) }
                )
            },
            advertisement: {
                adComponentResolver.resolve(.banner(.dashboardTop))
            },
            contributionSummary: {
                ContributionSummaryComponent(viewModel: viewModel.contributionSummary)
            },
            pastIncompleteHousework: {
                PastIncompleteHouseworkComponent(
                    viewModel: viewModel.pastIncomplete,
                    menuActions: viewModel.menuActions(for:),
                    onSelectMenuAction: { viewModel.send(.menuActionSelected($0, itemId: $1.id)) }
                )
            }
        )
        .houseworkPostponeConfirmation(
            viewModel.quickActions.state.postponeConfirmation,
            onConfirm: { viewModel.quickActions.send(.postponeConfirmed($0)) },
            onDismiss: { viewModel.quickActions.send(.postponeConfirmationDismissed) }
        )
        .commonError(content: quickActionErrorContent)
        .fullScreenCoverOnIOS(isPresented: isShowingHouseworkTemplate) {
            router.resolve(.houseworkTemplate)
        }
        .fullScreenCoverOnIOS(
            isPresented: isShowingPaywall,
            content: { router.resolve(.paywall(step: .dashboardAd)) }
        )
        .onChange(of: context) { _, context in
            viewModel.send(.contextChanged(context))
        }
        .onChange(of: contributionStore.loadState) {
            viewModel.send(.loadStateChanged)
        }
        .onChange(of: cohabiantStore.loadState) {
            viewModel.send(.loadStateChanged)
        }
        .onChange(of: houseworkListstore.loadState) {
            viewModel.send(.loadStateChanged)
        }
        .onChange(of: viewModel.state.isLoading, initial: true) { _, isLoading in
            loadingState.isLoading = isLoading
        }
        .navigationDestination(for: RegisteredContentRoute.self) { route in
            navigationHandler(route)
                .environment(houseworkListstore)
                .environment(cohabiantStore)
        }
        .fullScreenLoadingIndicator(loadingState)
        .trackScreenView(.dashboard)
    }

}

// MARK: UI定義

private extension RegisteredContent {

    @ViewBuilder
    func navigationHandler(_ route: RegisteredContentRoute) -> some View {
        switch route {
        case .incompleteHouseworkList:
            IncompleteHouseworkListScreen.make { item in
                navigationPath.push(.houseworkDetail(item))
            }

        case let .houseworkDetail(item):
            HouseworkDetailScreen.make(item: item)

        case .thanksTargetList:
            ThanksTargetListScreen.make {
                navigationPath.push(.pastThanksTargetList)
            }

        case .pastThanksTargetList:
            PastThanksTargetListScreen.make()
        }
    }

}

// MARK: プレゼンテーションロジック

private extension RegisteredContent {

    /// ダッシュボードの表示に使う、画面の外から決まる値
    var context: DashboardViewModel.Context {
        .make(
            now: now,
            calendar: calendar,
            templateContext: templateContext,
            members: members,
            account: account,
            isPremium: subscriptionStore.isPremium,
            isAdsEnabled: isAdsEnabled
        )
    }

    /// 行のクイックアクションの書き込みで起きたエラー
    var quickActionErrorContent: Binding<DomainErrorAlertContent> {
        let error = viewModel.quickActions.state.error
        return .init(
            get: { .init(isPresenting: error != nil, error: error) },
            set: { newValue in
                if !newValue.isPresenting {
                    viewModel.quickActions.send(.errorDismissed)
                }
            }
        )
    }

    /// 家事テンプレートの画面の表示状態。閉じたこともViewModelへ伝える
    var isShowingHouseworkTemplate: Binding<Bool> {
        .init(
            get: { viewModel.state.isShowingHouseworkTemplate },
            set: { isShowing in
                if !isShowing {
                    viewModel.send(.houseworkTemplateDismissed)
                }
            }
        )
    }

    /// ペイウォールの表示状態。閉じたこともViewModelへ伝える
    var isShowingPaywall: Binding<Bool> {
        .init(
            get: { viewModel.state.isShowingPaywall },
            set: { isShowing in
                if !isShowing {
                    viewModel.send(.paywallDismissed)
                }
            }
        )
    }

}

private extension DashboardViewModel.Context {

    static func make( // swiftlint:disable:this function_parameter_count
        now: Date,
        calendar: Calendar,
        templateContext: HouseworkTemplateContext,
        members: CohabitantMemberList,
        account: Account,
        isPremium: Bool,
        isAdsEnabled: Bool
    ) -> Self {
        .init(
            now: now,
            template: templateContext.templateOfDay(by: now, calendar: calendar),
            hasTemplate: templateContext.hasTemplate,
            members: members,
            account: account,
            isPremium: isPremium,
            isAdsEnabled: isAdsEnabled,
            templateContext: templateContext
        )
    }

}

/// 環境の値から`DashboardViewModel`を作って、`RegisteredContent`に渡す
private struct RegisteredContentLoader: View {

    @Environment(CohabitantStore.self) var cohabitantStore
    @Environment(ContributionStore.self) var contributionStore
    @Environment(HouseworkListStore.self) var houseworkListStore
    @Environment(EncouragementCommentStore.self) var encouragementCommentStore
    @Environment(SubscriptionStore.self) var subscriptionStore
    @Environment(\.isAdsEnabled) var isAdsEnabled
    @Environment(\.houseworkTemplateContext) var templateContext
    @Environment(\.cohabitantMembers) var members
    @Environment(\.loginContext.account) var account
    @Environment(\.now) var now
    @Environment(\.calendar) var calendar
    @Environment(\.appDependencies) var appDependencies

    let onRetry: @MainActor (DashboardViewModel.Context) async -> Void

    var body: some View {
        RegisteredContent(viewModel: .init(
            context: .make(
                now: now,
                calendar: calendar,
                templateContext: templateContext,
                members: members,
                account: account,
                isPremium: subscriptionStore.isPremium,
                isAdsEnabled: isAdsEnabled
            ),
            houseworkListStore: houseworkListStore,
            contributionStore: contributionStore,
            cohabitantStore: cohabitantStore,
            encouragementCommentStore: encouragementCommentStore,
            encouragementDisplayRecordClient: appDependencies.encouragementDisplayRecordClient,
            analyticsClient: appDependencies.analyticsClient,
            intentDonationClient: appDependencies.intentDonationClient,
            calendar: calendar,
            tasks: TaskTracker(),
            resubscribe: onRetry
        ))
    }

}
