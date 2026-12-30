//
//  AppDependencies+liveValue.swift
//

import HometeAppIntents
import HometeAppIntentsUI
import HometeDomain
import HometeDomainUI
import HometeFirebaseClients
import HometeInfrastructure
import HometeLiveActivity
import HometeLocalNotification
import HometePersistence

// MARK: Live用の定義

public extension AppDependencies {

    static let liveValue: Self = .init(
        nonceGeneratorClient: .liveValue,
        accountAuthClient: .liveValue,
        analyticsClient: .liveValue,
        errorReportClient: .liveValue,
        accountInfoClient: .liveValue,
        cohabitantClient: .liveValue,
        cohabitantInvitationClient: .liveValue,
        sentInvitationClient: .liveValue,
        houseworkClient: .liveValue,
        houseworkCommandClient: .liveValue,
        networkStatusClient: .liveValue,
        houseworkImageClient: .liveValue,
        signInWithAppleClient: .liveValue,
        purchaseClient: livePurchaseClient,
        houseworkTemplateClient: .liveValue,
        frequentHouseworkClient: .liveValue,
        houseworkEntryHistoryClient: .liveValue,
        consentClient: liveConsentClient,
        mobileAdsClient: .liveValue,
        notificationPermissionClient: liveNotificationPermissionClient,
        notificationGuideStateClient: .liveValue,
        ageRangeClient: liveAgeRangeClient,
        appReviewStateClient: .liveValue,
        registrationTutorialStateClient: .liveValue,
        screenTutorialStateClient: .liveValue,
        encouragementDisplayRecordClient: .liveValue,
        pasteboardClient: livePasteboardClient,
        dailyCompletionReminderClient: .liveValue,
        remoteConfigClient: .liveValue,
        maintenanceStateClient: .liveValue,
        encouragementCommentClient: .liveValue,
        encouragementCommentCacheClient: .liveValue,
        intentDonationClient: .liveValue,
        inquiryClient: .liveValue,
        announcementClient: .liveValue,
        announcementTopicClient: .liveValue,
        thanksLiveActivityClient: liveThanksLiveActivityClient,
        liveActivityTokenClient: .liveValue,
        thanksLiveActivityPreferenceClient: .liveValue,
        p2pSessionClient: .liveValue,
        debugAuthClient: liveDebugAuthClient,
        debugLocalDataClient: liveDebugLocalDataClient,
        debugLiveActivityClient: liveDebugLiveActivityClient
    )

}

#if os(iOS)
private let livePurchaseClient: PurchaseClient = .liveValue
private let liveConsentClient: ConsentClient = .liveValue
private let liveNotificationPermissionClient: NotificationPermissionClient = .liveValue
private let liveAgeRangeClient: AgeRangeClient = .liveValue
private let livePasteboardClient: PasteboardClient = .liveValue
private let liveThanksLiveActivityClient: ThanksLiveActivityClient = .liveValue
#else
private let livePurchaseClient: PurchaseClient = .previewValue
private let liveConsentClient: ConsentClient = .previewValue
private let liveNotificationPermissionClient: NotificationPermissionClient = .previewValue
private let liveAgeRangeClient: AgeRangeClient = .previewValue
private let livePasteboardClient: PasteboardClient = .previewValue
private let liveThanksLiveActivityClient: ThanksLiveActivityClient = .previewValue
#endif

// デバッグメニューからしか使わないため、リリースビルドには実装を持ち込まない
#if DEBUG
private let liveDebugAuthClient: DebugAuthClient = .liveValue
private let liveDebugLocalDataClient: DebugLocalDataClient = .liveValue
#else
private let liveDebugAuthClient: DebugAuthClient = .previewValue
private let liveDebugLocalDataClient: DebugLocalDataClient = .previewValue
#endif

// ActivityKitはiOSにしか無いため、デバッグビルドかつiOSのときだけ実装を渡す
#if DEBUG && os(iOS)
private let liveDebugLiveActivityClient: DebugLiveActivityClient = .liveValue
#else
private let liveDebugLiveActivityClient: DebugLiveActivityClient = .previewValue
#endif
