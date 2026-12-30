//
//  AppDependencies.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/08/03.
//

import Foundation

public struct AppDependencies: Sendable {

    public let nonceGeneratorClient: NonceGenerationClient
    public let accountAuthClient: AccountAuthClient
    public let analyticsClient: AnalyticsClient
    public let errorReportClient: ErrorReportClient
    public let accountInfoClient: AccountInfoClient
    public let cohabitantClient: CohabitantClient
    public let cohabitantInvitationClient: CohabitantInvitationClient
    public let sentInvitationClient: SentInvitationClient
    public let houseworkClient: HouseworkClient
    public let houseworkCommandClient: HouseworkCommandClient
    /// 端末のネットワークの状態。バックエンドの関数を呼ぶ前に、オフラインと分かっていれば呼ばないのに使う
    public let networkStatusClient: NetworkStatusClient
    public let houseworkImageClient: HouseworkImageClient
    public let signInWithAppleClient: SignInWithAppleClient
    public let purchaseClient: PurchaseClient
    public let houseworkTemplateClient: HouseworkTemplateClient
    public let frequentHouseworkClient: FrequentHouseworkClient
    public let houseworkEntryHistoryClient: HouseworkEntryHistoryClient
    public let consentClient: ConsentClient
    public let mobileAdsClient: MobileAdsClient
    public let notificationPermissionClient: NotificationPermissionClient
    public let notificationGuideStateClient: NotificationGuideStateClient
    public let ageRangeClient: AgeRangeClient
    public let appReviewStateClient: AppReviewStateClient
    public let registrationTutorialStateClient: RegistrationTutorialStateClient
    public let screenTutorialStateClient: ScreenTutorialStateClient
    /// ダッシュボードの励ましのカードに、届いたありがとう・過去の促しを出した記録
    public let encouragementDisplayRecordClient: EncouragementDisplayRecordClient
    public let pasteboardClient: PasteboardClient
    public let dailyCompletionReminderClient: DailyCompletionReminderClient
    public let remoteConfigClient: RemoteConfigClient
    public let maintenanceStateClient: MaintenanceStateClient
    public let encouragementCommentClient: EncouragementCommentClient
    public let encouragementCommentCacheClient: EncouragementCommentCacheClient
    public let intentDonationClient: IntentDonationClient
    public let inquiryClient: InquiryClient
    public let announcementClient: AnnouncementClient
    public let announcementTopicClient: AnnouncementTopicClient
    public let thanksLiveActivityClient: ThanksLiveActivityClient
    public let liveActivityTokenClient: LiveActivityTokenClient
    public let thanksLiveActivityPreferenceClient: ThanksLiveActivityPreferenceClient
    public let p2pSessionClient: P2PSessionClient
    /// デバッグメニュー専用。リリースビルドでは何もしない実装が入る
    public let debugAuthClient: DebugAuthClient
    /// デバッグメニュー専用。リリースビルドでは何もしない実装が入る
    public let debugLocalDataClient: DebugLocalDataClient
    /// デバッグメニュー専用。リリースビルドでは何もしない実装が入る
    public let debugLiveActivityClient: DebugLiveActivityClient
    public let houseworkManager: HouseworkManager
    /// 広告の同意取得（ATT含む）とMobileAdsの初期化を行うUseCase
    public let adsSetupUseCase: AdsSetupUseCase
    /// プッシュ通知の権限リクエストを行うUseCase
    public let notificationPermissionUseCase: NotificationPermissionUseCase
    /// 年齢確認の法令の対象の利用者にだけ、年齢区分の共有を求めるUseCase
    public let ageRangeUseCase: AgeRangeUseCase
    /// 今日完了した家事がある日に、ふりかえり通知を予約するUseCase
    public let dailyCompletionReminderUseCase: DailyCompletionReminderUseCase
    /// お知らせのPush通知の設定とトピックの購読をそろえるUseCase
    public let announcementTopicUseCase: AnnouncementTopicUseCase
    /// ありがとうを促すLive Activityのトークンの登録・表示中のものの更新を行うUseCase
    public let thanksLiveActivityUseCase: ThanksLiveActivityUseCase
    /// 自分のプロフィール画像を登録・差し替えるUseCase
    public let profileImageUseCase: ProfileImageUseCase

    // 依存を受け取って並べるだけの処理で、Clientを足すたびに行数が増えるため、本体の長さは問わない
    // swiftlint:disable:next function_body_length
    public init(
        nonceGeneratorClient: NonceGenerationClient = .previewValue,
        accountAuthClient: AccountAuthClient = .previewValue,
        analyticsClient: AnalyticsClient = .previewValue,
        errorReportClient: ErrorReportClient = .previewValue,
        accountInfoClient: AccountInfoClient = .previewValue,
        cohabitantClient: CohabitantClient = .previewValue,
        cohabitantInvitationClient: CohabitantInvitationClient = .previewValue,
        sentInvitationClient: SentInvitationClient = .previewValue,
        houseworkClient: HouseworkClient = .previewValue,
        houseworkCommandClient: HouseworkCommandClient = .previewValue,
        networkStatusClient: NetworkStatusClient = .previewValue,
        houseworkImageClient: HouseworkImageClient = .previewValue,
        signInWithAppleClient: SignInWithAppleClient = .previewValue,
        purchaseClient: PurchaseClient = .previewValue,
        houseworkTemplateClient: HouseworkTemplateClient = .previewValue,
        frequentHouseworkClient: FrequentHouseworkClient = .previewValue,
        houseworkEntryHistoryClient: HouseworkEntryHistoryClient = .previewValue,
        consentClient: ConsentClient = .previewValue,
        mobileAdsClient: MobileAdsClient = .previewValue,
        notificationPermissionClient: NotificationPermissionClient = .previewValue,
        notificationGuideStateClient: NotificationGuideStateClient = .previewValue,
        ageRangeClient: AgeRangeClient = .previewValue,
        appReviewStateClient: AppReviewStateClient = .previewValue,
        registrationTutorialStateClient: RegistrationTutorialStateClient = .previewValue,
        screenTutorialStateClient: ScreenTutorialStateClient = .previewValue,
        encouragementDisplayRecordClient: EncouragementDisplayRecordClient = .previewValue,
        pasteboardClient: PasteboardClient = .previewValue,
        dailyCompletionReminderClient: DailyCompletionReminderClient = .previewValue,
        remoteConfigClient: RemoteConfigClient = .previewValue,
        maintenanceStateClient: MaintenanceStateClient = .previewValue,
        encouragementCommentClient: EncouragementCommentClient = .previewValue,
        encouragementCommentCacheClient: EncouragementCommentCacheClient = .previewValue,
        intentDonationClient: IntentDonationClient = .previewValue,
        inquiryClient: InquiryClient = .previewValue,
        announcementClient: AnnouncementClient = .previewValue,
        announcementTopicClient: AnnouncementTopicClient = .previewValue,
        thanksLiveActivityClient: ThanksLiveActivityClient = .previewValue,
        liveActivityTokenClient: LiveActivityTokenClient = .previewValue,
        thanksLiveActivityPreferenceClient: ThanksLiveActivityPreferenceClient = .previewValue,
        p2pSessionClient: P2PSessionClient = .previewValue,
        debugAuthClient: DebugAuthClient = .previewValue,
        debugLocalDataClient: DebugLocalDataClient = .previewValue,
        debugLiveActivityClient: DebugLiveActivityClient = .previewValue
    ) {
        self.nonceGeneratorClient = nonceGeneratorClient
        self.accountAuthClient = accountAuthClient
        self.analyticsClient = analyticsClient
        self.errorReportClient = errorReportClient
        self.accountInfoClient = accountInfoClient
        self.cohabitantClient = cohabitantClient
        self.cohabitantInvitationClient = cohabitantInvitationClient
        self.sentInvitationClient = sentInvitationClient
        self.houseworkClient = houseworkClient
        self.houseworkCommandClient = houseworkCommandClient
        self.networkStatusClient = networkStatusClient
        self.houseworkImageClient = houseworkImageClient
        self.signInWithAppleClient = signInWithAppleClient
        self.purchaseClient = purchaseClient
        self.houseworkTemplateClient = houseworkTemplateClient
        self.frequentHouseworkClient = frequentHouseworkClient
        self.houseworkEntryHistoryClient = houseworkEntryHistoryClient
        self.consentClient = consentClient
        self.mobileAdsClient = mobileAdsClient
        self.notificationPermissionClient = notificationPermissionClient
        self.notificationGuideStateClient = notificationGuideStateClient
        self.ageRangeClient = ageRangeClient
        self.appReviewStateClient = appReviewStateClient
        self.registrationTutorialStateClient = registrationTutorialStateClient
        self.screenTutorialStateClient = screenTutorialStateClient
        self.encouragementDisplayRecordClient = encouragementDisplayRecordClient
        self.pasteboardClient = pasteboardClient
        self.dailyCompletionReminderClient = dailyCompletionReminderClient
        self.remoteConfigClient = remoteConfigClient
        self.maintenanceStateClient = maintenanceStateClient
        self.encouragementCommentClient = encouragementCommentClient
        self.encouragementCommentCacheClient = encouragementCommentCacheClient
        self.intentDonationClient = intentDonationClient
        self.inquiryClient = inquiryClient
        self.announcementClient = announcementClient
        self.announcementTopicClient = announcementTopicClient
        self.thanksLiveActivityClient = thanksLiveActivityClient
        self.liveActivityTokenClient = liveActivityTokenClient
        self.thanksLiveActivityPreferenceClient = thanksLiveActivityPreferenceClient
        self.p2pSessionClient = p2pSessionClient
        self.debugAuthClient = debugAuthClient
        self.debugLocalDataClient = debugLocalDataClient
        self.debugLiveActivityClient = debugLiveActivityClient
        houseworkManager = .init(houseworkClient: houseworkClient)
        adsSetupUseCase = .init(consentClient: consentClient, mobileAdsClient: mobileAdsClient)
        notificationPermissionUseCase = .init(
            notificationPermissionClient: notificationPermissionClient,
            notificationGuideStateClient: notificationGuideStateClient
        )
        ageRangeUseCase = .init(client: ageRangeClient)
        let dailyCompletionReminderUseCase = DailyCompletionReminderUseCase(
            client: dailyCompletionReminderClient,
            liveActivityPreferenceClient: thanksLiveActivityPreferenceClient
        )
        self.dailyCompletionReminderUseCase = dailyCompletionReminderUseCase
        announcementTopicUseCase = .init(client: announcementTopicClient)
        thanksLiveActivityUseCase = .init(
            liveActivityClient: thanksLiveActivityClient,
            tokenClient: liveActivityTokenClient,
            preferenceClient: thanksLiveActivityPreferenceClient,
            accountAuthClient: accountAuthClient,
            analyticsClient: analyticsClient,
            dailyCompletionReminderUseCase: dailyCompletionReminderUseCase
        )
        profileImageUseCase = .init(accountInfoClient: accountInfoClient, imageClient: houseworkImageClient)
    }

}

// MARK: Preview用の定義

public extension AppDependencies {

    static let previewValue: Self = .init()

}
