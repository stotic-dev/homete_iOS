//
//  ThanksLiveActivitySettingState.swift
//  LocalPackage
//

/// 通知設定画面に出す、ありがとうを促すLive Activityの設定の状態
public struct ThanksLiveActivitySettingState: Equatable, Sendable {

    /// 設定の項目を出すかどうか
    /// - Note: push-to-startのトークンを取れない端末（iOS 17.2未満）と、タイムゾーンが日本時間でない端末には出さない
    public let isAvailable: Bool
    /// Live Activityを受け取る設定か（アプリの設定）
    public let isEnabled: Bool
    /// OSの設定でLive Activityが許可されているか
    public let areActivitiesEnabled: Bool

    public init(isAvailable: Bool, isEnabled: Bool, areActivitiesEnabled: Bool) {
        self.isAvailable = isAvailable
        self.isEnabled = isEnabled
        self.areActivitiesEnabled = areActivitiesEnabled
    }

    /// 読み込む前・項目を出さない端末の状態
    public static let unavailable = Self(isAvailable: false, isEnabled: false, areActivitiesEnabled: false)

    /// Live Activityが出るため、ふりかえり通知が届かないことを知らせるかどうか
    public var suppressesDailyCompletionReminder: Bool {
        isAvailable && isEnabled && areActivitiesEnabled
    }

    /// OSの設定で許可されていないことを知らせるかどうか
    public var needsSystemPermission: Bool {
        isAvailable && isEnabled && !areActivitiesEnabled
    }

}
