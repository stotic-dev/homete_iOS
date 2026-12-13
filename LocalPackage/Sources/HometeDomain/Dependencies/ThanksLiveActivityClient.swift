//
//  ThanksLiveActivityClient.swift
//  LocalPackage
//

/// ありがとうを促すLive Activity（ActivityKit）を扱うClient
///
/// 開始はサーバーがpush-to-startで行う（doc/adr/0073）。アプリはトークンを受け取り、表示中のものの更新・終了だけをする。
/// - Note: live実装はActivityKitに依存するため、`HometeLiveActivity`に置く
public struct ThanksLiveActivityClient: Sendable {

    /// push-to-startのトークンを取れる端末か（iOS 17.2以上）
    public let isSupported: @Sendable () -> Bool
    /// OSの設定でLive Activityが許可されているか
    public let areActivitiesEnabled: @Sendable () -> Bool
    /// push-to-startのトークン（16進の文字列）を、変わるたびに流す
    public let pushToStartTokens: @Sendable () -> AsyncStream<String>
    /// 開始されたLive Activityの更新用トークンを、受け取るたびに流す
    public let updateTokens: @Sendable () -> AsyncStream<ThanksLiveActivityUpdateToken>
    /// 表示中のLive Activity
    public let activities: @Sendable () async -> [ThanksLiveActivitySnapshot]
    /// 表示中のLive Activityの進み具合を変える
    public let update: @Sendable (_ id: String, _ progress: ThanksReminderProgress) async -> Void
    /// 表示中のLive Activityを終了する
    /// - Parameter progress: 終了するときに出す進み具合。`nil`なら今の表示のまま終える
    public let end: @Sendable (
        _ id: String,
        _ progress: ThanksReminderProgress?,
        _ dismissal: ThanksLiveActivityDismissal
    ) async -> Void

    public init(
        isSupported: (@Sendable () -> Bool)? = nil,
        areActivitiesEnabled: (@Sendable () -> Bool)? = nil,
        pushToStartTokens: (@Sendable () -> AsyncStream<String>)? = nil,
        updateTokens: (@Sendable () -> AsyncStream<ThanksLiveActivityUpdateToken>)? = nil,
        activities: (@Sendable () async -> [ThanksLiveActivitySnapshot])? = nil,
        update: (@Sendable (_ id: String, _ progress: ThanksReminderProgress) async -> Void)? = nil,
        end: (@Sendable (
            _ id: String,
            _ progress: ThanksReminderProgress?,
            _ dismissal: ThanksLiveActivityDismissal
        ) async -> Void)? = nil
    ) {
        // デフォルト引数にクロージャを書くと、Xcode 26系のビルドで並列に呼ばれたときにクラッシュするため、
        // デフォルト値はnilにして既定の実装は本体で代入する（AccountAuthClientと同じ）
        self.isSupported = isSupported ?? { false }
        self.areActivitiesEnabled = areActivitiesEnabled ?? { false }
        self.pushToStartTokens = pushToStartTokens ?? { AsyncStream { $0.finish() } }
        self.updateTokens = updateTokens ?? { AsyncStream { $0.finish() } }
        self.activities = activities ?? { [] }
        self.update = update ?? { _, _ in }
        self.end = end ?? { _, _, _ in }
    }

}

public extension ThanksLiveActivityClient {

    static let previewValue = ThanksLiveActivityClient()

}
