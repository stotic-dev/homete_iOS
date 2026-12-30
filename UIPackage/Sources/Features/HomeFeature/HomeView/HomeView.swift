//
//  HomeView.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/08/11.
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

public struct HomeView: View {

    @Environment(\.loginContext) var loginContext
    @Environment(\.routeResolver) var router
    @Environment(\.appDependencies.houseworkManager) var houseworkManager
    @Environment(\.appDependencies.notificationPermissionUseCase) var notificationPermissionUseCase
    @Environment(\.appDependencies.adsSetupUseCase) var adsSetupUseCase
    @Environment(\.appDependencies.ageRangeUseCase) var ageRangeUseCase
    @Environment(\.appDependencies.pasteboardClient) var pasteboardClient
    @Environment(\.appDependencies.analyticsClient) var analyticsClient
    @Environment(\.now) var now
    @Environment(\.calendar) var calendar
    @Environment(\.houseworkStoragePolicy) var storagePolicy
    @Environment(\.scenePhase) var scenePhase
    @Environment(PendingInvitationStore.self) var pendingInvitationStore
    @Environment(SentInvitationStore.self) var sentInvitationStore
    @Environment(CohabitantStore.self) var cohabitantStore
    @Environment(PendingRouteStore.self) var pendingRouteStore
    @Environment(AnnouncementStore.self) var announcementStore
    @Environment(RegistrationTutorialStore.self) var registrationTutorialStore

    @State var isShowCohabitantRegistrationModal = false
    @State var pasteboardInvitationStore: PasteboardInvitationStore?
    @State var isShowSetting = false
    @State var isShowAccountLink = false
    @State var isShowAnnouncementList = false
    /// 起動時のシートで出しているお知らせ
    @State var presentedAnnouncementModal: Announcement?
    /// 起動時のシートで最後に出したお知らせ。閉じたときに既読にするために控える
    /// - Note: シートを閉じると`presentedAnnouncementModal`は`onDismiss`より先に`nil`になるため、別に持つ
    @State var lastPresentedAnnouncementModal: Announcement?
    /// 起動時に求めた年齢区分のシートが閉じたか。閉じるまで、起動時のお知らせのシートを重ねない
    @State var hasFinishedAgeRangeRequest = false
    /// 「もう一度送る」で共有シートに出している招待
    @State var resendingInvitation: CohabitantInvitation?
    /// パートナー登録の画面を開いたときに送ってあった招待。登録画面の中から招待を送ったかを見分けるために使う
    @State var sentInvitationTokenBeforeRegistration: String?
    @State var registeredContentNavigationPath = ScreenNavigationPath<RegisteredContentRoute>()
    let contributionStore: ContributionStore?
    let houseworkTemplateListStore: HouseworkTemplateListStore?
    let houseworkListStore: HouseworkListStore?
    let encouragementCommentStore: EncouragementCommentStore?

    public var body: some View {
        NavigationStack(path: $registeredContentNavigationPath.path) {
            ZStack {
                VStack(spacing: .space16) {
                    if loginContext.hasCohabitant,
                       let contributionStore,
                       let houseworkListStore,
                       let houseworkTemplateListStore,
                       let encouragementCommentStore {
                        registeredContent(
                            contributionStore: contributionStore,
                            houseworkTemplateListStore: houseworkTemplateListStore,
                            houseworkListStore: houseworkListStore,
                            encouragementCommentStore: encouragementCommentStore
                        )
                    } else if !loginContext.hasCohabitant {
                        notRegisteredContent()
                    }
                }
                .fullScreenCoverOnIOS(
                    isPresented: $isShowCohabitantRegistrationModal,
                    onDismiss: { dismissedCohabitantRegistration() },
                    content: { router.resolve(.cohabitantRegistration) }
                )
                .homeNavigationBar(
                    unreadAnnouncementCount: announcementStore.state.unreadCount,
                    onTapAnnouncement: { isShowAnnouncementList = true },
                    onTapSetting: { isShowSetting = true }
                )
            }
            .environment(\.registeredContentNavigationPath, registeredContentNavigationPath)
        }
        .sheet(isPresented: $isShowAnnouncementList) {
            AnnouncementListScreen.make()
        }
        .sheet(item: $presentedAnnouncementModal) {
            dismissedAnnouncementModal()
        } content: { announcement in
            AnnouncementModalScreen(announcement: announcement)
        }
        .task {
            await onAppear()
        }
        .onChange(of: pendingRouteStore.pendingRoute, initial: true) {
            openForPendingRouteIfNeeded()
        }
        .onChange(of: isPresentingModal) {
            openForPendingRouteIfNeeded()
        }
        .onChange(of: isShowSetting) {
            openForPendingRouteIfNeeded()
        }
        .onChange(of: hasRegisteredContent) {
            openForPendingRouteIfNeeded()
        }
        .onChange(of: registrationTutorialStore.currentStep == nil) {
            openForPendingRouteIfNeeded()
        }
        .onChange(of: announcementModalCandidate, initial: true) {
            presentAnnouncementModalIfNeeded()
        }
    }

}

public extension HomeView {

    static func make(
        contributionStore: ContributionStore?,
        houseworkTemplateListStore: HouseworkTemplateListStore?,
        houseworkListStore: HouseworkListStore?,
        encouragementCommentStore: EncouragementCommentStore?
    ) -> some View {
        HomeView(
            contributionStore: contributionStore,
            houseworkTemplateListStore: houseworkTemplateListStore,
            houseworkListStore: houseworkListStore,
            encouragementCommentStore: encouragementCommentStore
        )
    }

}

private extension HomeView {

    func registeredContent(
        contributionStore: ContributionStore,
        houseworkTemplateListStore: HouseworkTemplateListStore,
        houseworkListStore: HouseworkListStore,
        encouragementCommentStore: EncouragementCommentStore
    ) -> some View {
        // ダッシュボードのViewModelは最初に渡した処理を持ち続けるため、日付・アカウント・プランは押した時点の値を受け取る
        RegisteredContent.make(onRetry: { context in
            await subscribeRegisteredContent(
                account: context.account,
                now: context.now,
                storagePolicy: .init(isPremium: context.isPremium)
            )
        })
        // プランが変わったら、そのプランで閲覧できる期間で家事を取り直す。
        // 取り直さないと、プレミアムを解約した後もプレミアムで読み込んだ過去の家事が表示されたままになる
        .task(id: storagePolicy) {
            await didAppearRegisteredContent()
        }
        // 設定から開く画面（家事テンプレートなど）がStoreを使うため、Storeの注入より内側で出す
        .sheet(isPresented: $isShowSetting) {
            router.resolve(.setting)
        }
        .environment(contributionStore)
        .environment(houseworkTemplateListStore)
        .environment(houseworkListStore)
        .environment(encouragementCommentStore)
    }

    func notRegisteredContent() -> some View {
        NotRegisteredContent(
            isAnonymous: loginContext.isAnonymous,
            isWaitingForPartner: waitingInvitation != nil,
            pasteboardInvitationState: pasteboardInvitationStore?.state ?? .idle,
            onTapRegisterPartner: { tappedRegisterPartner() },
            onTapResendInvitation: { tappedResendInvitation() },
            onTapLinkAccount: { isShowAccountLink = true },
            onTapCheckPasteboard: {
                Task {
                    await pasteboardInvitationStore?.readInvitation()
                }
            }
        )
        .task {
            await didAppearNotRegisteredContent()
        }
        .sheet(isPresented: $isShowSetting) {
            router.resolve(.setting)
        }
        .shareSheet(
            item: $resendingInvitation,
            text: CohabitantInvitation.shareMessage,
            url: \.url,
            onFinish: { invitation, isCompleted in
                finishedShareSheet(invitation, isCompleted: isCompleted)
            }
        )
        .sheet(isPresented: $isShowAccountLink) {
            router.resolve(.accountLink(entry: .todo))
        }
        // 着地ページでコピーしてからApp Store経由で戻ってくるため、復帰のたびにクリップボードを確認し直す
        .onChange(of: scenePhase) {
            guard scenePhase == .active else { return }
            Task {
                await pasteboardInvitationStore?.checkIfNeeded()
            }
        }
        .trackScreenView(.dashboardNotRegistered)
    }

}

// MARK: プレゼンテーションロジック

private extension HomeView {

    /// ホーム着地のたびに、権限まわりのリクエストを順番に行う
    /// - Note: オンボーディングを途中で抜けたユーザーにも権限を案内するため、着地のたびに実行する。
    ///         ただし通知権限はオンボーディングで案内済みなら`requestIfNeeded`側でスキップされる（直前のスキップ操作を尊重するため）。
    ///         いずれもOSの仕様上、決定済みの場合はダイアログが出ずに即座に完了する。
    ///         ダイアログが重ならないよう、起動時の年齢区分のシートが閉じてから、通知権限 → 広告の同意（ATT含む）の順に直列で実行する
    func onAppear() async {
        await ageRangeUseCase.waitUntilLaunchRequestFinished()
        hasFinishedAgeRangeRequest = true
        await notificationPermissionUseCase.requestIfNeeded()
        await adsSetupUseCase.setup()
    }

    func didAppearRegisteredContent() async {
        await subscribeRegisteredContent(account: loginContext.account, now: now, storagePolicy: storagePolicy)
    }

    /// グループと家事を購読する
    /// - Note: `HouseworkManager`・`CohabitantStore`は同じものを使い続けるので、`self`から読む。
    ///         日付・アカウント・プランは変わるため、呼んだ時点の値を受け取る
    func subscribeRegisteredContent(
        account: Account,
        now: Date,
        storagePolicy: HouseworkStoragePolicy
    ) async {
        guard let cohabitantId = account.cohabitantId else {
            // パートナー登録完了後にcohabitantIdが無いケースは想定外なので表明としてassertionFailureを行う
            assertionFailure("Required param is nil(cohabitantId)")
            return
        }
        await cohabitantStore.addSnapshotListenerIfNeeded(cohabitantId, ownId: account.id)
        await houseworkManager.setupObserver(
            currentTime: now,
            cohabitantId: cohabitantId,
            calendar: calendar,
            storagePolicy: storagePolicy
        )
    }

    /// 通知から開く画面のうち、ダッシュボードのシートから開くものを出す
    func openForPendingRouteIfNeeded() {
        openSettingForPendingRouteIfNeeded()
        openAnnouncementListForPendingRouteIfNeeded()
        openThanksTargetListForPendingRouteIfNeeded()
    }

    /// 通知から問い合わせの詳細を開くときに、問い合わせの詳細を持つ設定画面を出す
    /// - Note: 詳細画面は設定画面が開いてから積む。設定画面を開いていれば何もしない。
    ///         ダッシュボードの上に別のシートを出している間は、シートを重ねて出せないため閉じるまで待つ。
    ///         入力中の画面を通知で勝手に閉じないよう、こちらからは閉じない
    func openSettingForPendingRouteIfNeeded() {
        guard pendingRouteStore.hasPendingInquiryDetail, !isPresentingModal else { return }
        isShowSetting = true
    }

    /// お知らせの通知から、お知らせの一覧を出す
    /// - Note: すでに一覧を開いていれば、そのまま見てもらう（取り直しは復帰時に行われる）。
    ///         別のシートを出している間は、シートを重ねて出せないため閉じるまで待つ
    func openAnnouncementListForPendingRouteIfNeeded() {
        guard pendingRouteStore.pendingRoute == .announcementList else { return }
        if isShowAnnouncementList {
            _ = pendingRouteStore.takeAnnouncementList()
            return
        }
        guard !isPresentingModal, !isShowSetting, pendingRouteStore.takeAnnouncementList() else { return }
        isShowAnnouncementList = true
    }

    /// ありがとうを促すLive Activityのタップから、ありがとうを伝えられる家事の一覧を開く
    /// - Note: 一覧の遷移先はダッシュボードの中身（`RegisteredContent`）が登録するため、グループ用のStoreがそろって
    ///         中身を表示するまで待つ。アプリが終了していた状態からタップで起動したときは、最初はStoreがまだ無い。
    ///         ダッシュボードの上にシート・設定画面・登録後のチュートリアルを出している間も、閉じるまで待つ。
    ///         開いている画面は壊さないよう、今の画面遷移の上に積む。すでに一覧を開いた遷移の中にいれば、そのまま見てもらう。
    ///         グループに所属していなければ一覧が無いため、`AppTabView`が破棄する
    func openThanksTargetListForPendingRouteIfNeeded() {
        guard pendingRouteStore.pendingRoute == .thanksTargetList,
              hasRegisteredContent,
              !isPresentingModal,
              !isShowSetting,
              registrationTutorialStore.currentStep == nil,
              pendingRouteStore.takeThanksTargetList() else { return }
        guard !registeredContentNavigationPath.path.contains(.thanksTargetList) else { return }
        registeredContentNavigationPath.push(.thanksTargetList)
    }

    /// グループ用のStoreがそろい、ダッシュボードの中身（`RegisteredContent`）を表示しているか
    var hasRegisteredContent: Bool {
        loginContext.hasCohabitant
            && contributionStore != nil
            && houseworkTemplateListStore != nil
            && houseworkListStore != nil
            && encouragementCommentStore != nil
    }

    /// ダッシュボードの上に、設定画面以外のシートやフルスクリーンカバーを出しているか
    var isPresentingModal: Bool {
        isShowCohabitantRegistrationModal || isShowAccountLink || resendingInvitation != nil
            || isShowAnnouncementList || presentedAnnouncementModal != nil
    }

    /// 起動時のシートで出せるお知らせ
    ///
    /// ダッシュボードの上に別の画面（シート・フルスクリーンカバー・登録後のチュートリアル・招待リンクの参加画面）を
    /// 出している間や、通知から開く画面・起動時の年齢区分のシートが残っている間は出さず、閉じてから出す。
    var announcementModalCandidate: Announcement? {
        guard hasFinishedAgeRangeRequest,
              !isShowCohabitantRegistrationModal,
              !isShowAccountLink,
              resendingInvitation == nil,
              !isShowSetting,
              !isShowAnnouncementList,
              registrationTutorialStore.currentStep == nil,
              pendingInvitationStore.pendingToken == nil,
              pendingRouteStore.pendingRoute == nil else { return nil }
        return announcementStore.state.modalAnnouncement
    }

    func presentAnnouncementModalIfNeeded() {
        guard presentedAnnouncementModal == nil, let announcementModalCandidate else { return }
        presentedAnnouncementModal = announcementModalCandidate
        lastPresentedAnnouncementModal = announcementModalCandidate
    }

    func dismissedAnnouncementModal() {
        guard let announcement = lastPresentedAnnouncementModal else { return }
        lastPresentedAnnouncementModal = nil
        Task {
            await announcementStore.markModalRead(announcement)
        }
    }

    /// 送った招待のうち、有効期限内で相手の参加を待っているもの
    /// - Note: 環境値の`now`は画面を作った時点のまま変わらない。アプリを開いたまま期限を過ぎても参加待ちを出し続けないよう、
    ///         見るたびに今の時刻で判定する（バックグラウンドから戻ると`scenePhase`の変化で描き直される）
    var waitingInvitation: CohabitantInvitation? {
        sentInvitationStore.waitingInvitation(accountId: loginContext.account.id, now: .now)
    }

    func tappedRegisterPartner() {
        sentInvitationTokenBeforeRegistration = sentInvitationStore.sentInvitation?.token
        isShowCohabitantRegistrationModal = true
    }

    /// 匿名のまま招待を送ると、相手が参加した時点でApple連携の画面から先に進めなくなる。
    /// 登録画面の中から招待を送ったら、その場で連携してもらう
    /// - Note: P2Pでの登録を終えた場合はグループに入り、起動状態がApple連携を求める画面に切り替わるため、ここでは出さない
    func dismissedCohabitantRegistration() {
        let hasSentInvitation = sentInvitationStore.sentInvitation?.token != sentInvitationTokenBeforeRegistration
        guard loginContext.isAnonymous, hasSentInvitation else { return }
        isShowAccountLink = true
    }

    func tappedResendInvitation() {
        resendingInvitation = waitingInvitation
    }

    /// 共有を完了したら、匿名ならApple連携を求める
    func finishedShareSheet(_ invitation: CohabitantInvitation, isCompleted: Bool) {
        guard isCompleted else { return }
        Task {
            await sentInvitationStore.save(invitation, accountId: loginContext.account.id)
        }
        if loginContext.isAnonymous {
            isShowAccountLink = true
        }
    }

    func didAppearNotRegisteredContent() async {
        await sentInvitationStore.loadIfNeeded()
        // グループに所属していない間は、脱退前のグループの購読とメンバーを残さない
        await cohabitantStore.clear()
        if pasteboardInvitationStore == nil {
            pasteboardInvitationStore = .init(
                pasteboardClient: pasteboardClient,
                analyticsClient: analyticsClient,
                pendingInvitationStore: pendingInvitationStore
            )
        }
        await pasteboardInvitationStore?.checkIfNeeded()
    }

}
