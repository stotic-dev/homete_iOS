//
//  SettingViewScreen.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/08/11.
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SettingFeatureUI
import SwiftUI

/// 設定画面
///
/// 状態と判断は`SettingViewModel`にあり（doc/adr/0072）、ここでは状態を読んで`send(_:)`するだけにする。
public struct SettingViewScreen: View {

    @Environment(\.routeResolver) var router
    @Environment(\.scenePhase) var scenePhase
    @Environment(\.loginContext) var loginContext
    @Environment(\.cohabitantMembers) var cohabitantMembers
    @Environment(\.dismiss) var dismiss
    @Environment(SubscriptionStore.self) var subscriptionStore
    @Environment(PendingRouteStore.self) var pendingRouteStore

    @State var viewModel: SettingViewModel

    public static func make() -> some View {
        DependenciesInjectLayer {
            SettingViewScreenLoader(inquiryListStore: .init(inquiryClient: $0.inquiryClient))
        }
    }

    public var body: some View {
        NavigationStack(path: path) {
            menu
                .navigationDestination(for: SettingDestination.self) { destination in
                    navigationHandler(destination)
                }
        }
        // pushした画面にも届くよう、NavigationStackの外から渡す
        .environment(\.pushSettingDestination) { destination in
            viewModel.send(.pathChanged(viewModel.state.path + [destination]))
        }
        .task {
            viewModel.send(.appeared)
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }
            viewModel.send(.becameActive)
        }
        .onChange(of: pendingRouteStore.pendingRoute, initial: true) {
            viewModel.send(.pendingRouteChanged)
        }
        .onChange(of: context) {
            viewModel.send(.contextChanged(context))
        }
        .onChange(of: state.isDismissed) { _, isDismissed in
            if isDismissed {
                dismiss()
            }
        }
        // NavigationStackの中で出すと、出した画面がシートを出した直後に作り直されて
        // `@State`ごと初期化され、追加・編集のシートがすぐ閉じてしまう。NavigationStackの外から出す
        .fullScreenCoverOnIOS(isPresented: isPresentedFullScreen(.houseworkTemplate)) {
            router.resolve(.houseworkTemplate)
        }
        .fullScreenCoverOnIOS(isPresented: isPresentedFullScreen(.frequentHousework)) {
            router.resolve(.frequentHouseworkManagement)
        }
        .sheet(item: profileSetting) { profileSetting in
            ProfileSettingScreen(viewModel: profileSetting)
        }
    }

}

// MARK: - UI定義

private extension SettingViewScreen {

    var state: SettingViewModel.State {
        viewModel.state
    }

    var menu: some View {
        SettingView(
            userName: loginContext.account.userName,
            profileImageStoragePath: loginContext.account.profileImageStoragePath,
            plan: subscriptionStore.plan,
            otherMembers: cohabitantMembers.others,
            menuGroups: viewModel.menuGroups,
            unreadInquiryCount: viewModel.unreadInquiryCount,
            isAnonymous: loginContext.isAnonymous,
            profileIcon: { storagePath, diameter in
                ProfileImageLoader(storagePath: storagePath, diameter: diameter) { image in
                    ProfileIcon(image: image, diameter: diameter)
                }
            },
            onTapProfile: { viewModel.send(.profileTapped) },
            onTapMenuItem: { viewModel.send(.menuItemTapped($0)) },
            onTapAccountLink: { viewModel.send(.accountLinkTapped) },
            onTapLogout: { viewModel.send(.logoutTapped) },
            onTapAccountDeletion: { viewModel.send(.accountDeletionTapped) },
            onTapClose: { viewModel.send(.closeTapped) }
        )
        .shareSheet(
            item: sharingInvitation,
            text: CohabitantInvitation.shareMessage,
            url: \.url,
            onFinish: { invitation, isCompleted in
                viewModel.send(.shareFinished(invitation, isCompleted: isCompleted))
            }
        )
        .sheet(isPresented: isPresentedAccountLink) {
            router.resolve(.accountLink(entry: .setting))
        }
        .commonError(content: errorContent)
        .fullScreenLoadingIndicator(LoadingStateStore(isLoading: state.isProcessing))
        .alert(.localized("ログアウトしますか？"), isPresented: isPresentedAlert(.logoutConfirm)) {
            Button(.localized("ログアウト"), role: .destructive) {
                viewModel.send(.logoutConfirmed)
            }
        }
        .alert(.localized("退会しますか？"), isPresented: isPresentedAlert(.accountDeletionConfirm)) {
            accountDeletionAlertActions(plan: subscriptionStore.plan)
        } message: {
            Text(accountDeletionAlertMessage(plan: subscriptionStore.plan))
        }
        .fullScreenCoverOnIOS(
            isPresented: isPresentedFullScreen(.paywall),
            content: { router.resolve(.paywall(step: .setting)) }
        )
        .trackScreenView(.setting)
    }

    @ViewBuilder
    func navigationHandler(_ destination: SettingDestination) -> some View {
        switch destination {
        case .licenseList:
            LicenseListView { license in
                viewModel.send(.licenseTapped(id: license.id))
            }
            .trackScreenView(.licenseList)

        case let .licenseDetail(licenseId):
            if let license = OSSLicense.all.first(where: { $0.id == licenseId }) {
                LicenseDetailView(license: license)
                    .trackScreenView(.licenseDetail)
            }

        case .subscriptionManagement:
            SubscriptionManagementScreen()

        case .notification:
            SettingNotificationScreen.make()

        case .inquiryList:
            InquiryListScreen()

        case let .inquiryDetail(inquiryId):
            InquiryDetailScreen(inquiryId: inquiryId)

        #if DEBUG
        case .debugMenu:
            DebugMenuView()
        #endif
        }
    }

    /// 自動更新中の場合は、退会だけでは課金が止まらないため解約導線を併せて提示する
    @ViewBuilder
    func accountDeletionAlertActions(plan: SubscriptionPlan) -> some View {
        if plan.willAutoRenew {
            Button(.localized("解約手続きへ")) {
                viewModel.send(.manageSubscriptionInDeletionTapped)
            }
        }
        Button(.localized("退会する"), role: .destructive) {
            viewModel.send(.accountDeletionConfirmed)
        }
    }

    func accountDeletionAlertMessage(plan: SubscriptionPlan) -> LocalizedStringResource {
        guard plan.willAutoRenew else {
            return .localized("""
            あなたのデータは全て削除され、復元することはできません。
            また、現在参加しているグループが2名以下の場合は、グループごと削除されます。
            """)
        }

        return .localized("""
        退会してもサブスクリプションは解約されず、料金の請求が続きます。先に解約手続きを行ってください。
        また、あなたのデータは全て削除され、復元することはできません。現在参加しているグループが2名以下の場合は、グループごと削除されます。
        """)
    }

}

// MARK: - 状態とのつなぎ

private extension SettingViewScreen {

    var context: SettingViewModel.Context {
        .init(
            account: loginContext.account,
            isAnonymous: loginContext.isAnonymous,
            plan: subscriptionStore.plan,
            isInvitationLinkAvailable: CohabitantInvitationLink.isAvailable
        )
    }

    var path: Binding<[SettingDestination]> {
        .init(
            get: { viewModel.state.path },
            set: { viewModel.send(.pathChanged($0)) }
        )
    }

    var profileSetting: Binding<ProfileSettingViewModel?> {
        .init(
            get: { viewModel.profileSetting },
            set: { newValue in
                if newValue == nil {
                    viewModel.send(.profileSettingDismissed)
                }
            }
        )
    }

    var sharingInvitation: Binding<CohabitantInvitation?> {
        .init(
            get: { viewModel.state.sharingInvitation },
            set: { newValue in
                if newValue == nil {
                    viewModel.send(.shareDismissed)
                }
            }
        )
    }

    var isPresentedAccountLink: Binding<Bool> {
        .init(
            get: { viewModel.state.isPresentedAccountLink },
            set: { isPresented in
                if !isPresented {
                    viewModel.send(.accountLinkDismissed)
                }
            }
        )
    }

    func isPresentedAlert(_ alert: SettingViewModel.Alert) -> Binding<Bool> {
        .init(
            get: { viewModel.state.alert == alert },
            set: { isPresented in
                if !isPresented, viewModel.state.alert == alert {
                    viewModel.send(.alertDismissed)
                }
            }
        )
    }

    func isPresentedFullScreen(_ fullScreen: SettingViewModel.FullScreen) -> Binding<Bool> {
        .init(
            get: { viewModel.state.fullScreen == fullScreen },
            set: { isPresented in
                if !isPresented, viewModel.state.fullScreen == fullScreen {
                    viewModel.send(.fullScreenDismissed)
                }
            }
        )
    }

    var errorContent: Binding<DomainErrorAlertContent> {
        .init(
            get: { .init(isPresenting: state.error != nil, error: state.error) },
            set: { newValue in
                if !newValue.isPresenting {
                    viewModel.send(.errorDismissed)
                }
            }
        )
    }

}

/// 環境の値から`SettingViewModel`を作って、`SettingViewScreen`に渡す
private struct SettingViewScreenLoader: View {

    @Environment(\.loginContext) var loginContext
    @Environment(\.openURL) var openURL
    @Environment(SubscriptionStore.self) var subscriptionStore
    @Environment(AccountStore.self) var accountStore
    @Environment(AccountAuthStore.self) var accountAuthStore
    @Environment(CohabitantStore.self) var cohabitantStore
    @Environment(SentInvitationStore.self) var sentInvitationStore
    @Environment(PendingRouteStore.self) var pendingRouteStore
    @Environment(\.appDependencies) var appDependencies

    /// 導線のバッジと問い合わせの一覧で同じ状態を使う
    @State var inquiryListStore: InquiryListStore

    init(inquiryListStore: InquiryListStore) {
        _inquiryListStore = State(initialValue: inquiryListStore)
    }

    var body: some View {
        SettingViewScreen(viewModel: .init(
            context: .init(
                account: loginContext.account,
                isAnonymous: loginContext.isAnonymous,
                plan: subscriptionStore.plan,
                isInvitationLinkAvailable: CohabitantInvitationLink.isAvailable
            ),
            inquiryListStore: inquiryListStore,
            cohabitantStore: cohabitantStore,
            sentInvitationStore: sentInvitationStore,
            accountAuthStore: accountAuthStore,
            pendingRouteStore: pendingRouteStore,
            dependencies: dependencies,
            tasks: TaskTracker()
        ))
        .environment(inquiryListStore)
    }

    var dependencies: SettingViewModel.Dependencies {
        let accountStore = accountStore
        let profileImageUseCase = appDependencies.profileImageUseCase
        let openURL = openURL
        return .init(
            cohabitantInvitationClient: appDependencies.cohabitantInvitationClient,
            analyticsClient: appDependencies.analyticsClient,
            thanksLiveActivityUseCase: appDependencies.thanksLiveActivityUseCase,
            makeProfileSetting: {
                ProfileSettingViewModel(
                    accountStore: accountStore,
                    useCase: profileImageUseCase,
                    cropImage: { source, crop in
                        try await ProfileImageProcessor.makeUploadData(from: source, crop: crop)
                    }
                )
            },
            openExternalPage: { page in
                let urlString = switch page {
                case .termsOfService: Constants.termsOfServiceURLString
                case .privacyPolicy: Constants.privacyPolicyURLString
                }
                guard let url = URL(string: urlString) else { return }
                openURL(url)
            },
            now: { .now }
        )
    }

}
