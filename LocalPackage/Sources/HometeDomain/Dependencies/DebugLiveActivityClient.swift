//
//  DebugLiveActivityClient.swift
//  LocalPackage
//

/// デバッグメニューから、ありがとうを促すLive Activityを端末だけで開始・終了するためのクライアント
///
/// 本番ではサーバーがpush-to-startで開始するが、実機での見た目の確認のためにアプリから直接開始する。
/// - Note: リリースビルドでは`AppDependencies.liveValue`が`previewValue`（何もしない実装）を渡す
public struct DebugLiveActivityClient: Sendable {

    /// 今日（日本時間）の日付で、Live Activityを開始する
    /// - Throws: OSの設定でLive Activityが許可されていないなど、開始できなかったとき
    public let start: @Sendable () async throws -> Void
    /// 表示中のLive Activityを、すべてすぐに終了する
    public let endAll: @Sendable () async -> Void

    public init(
        start: @Sendable @escaping () async throws -> Void = {},
        endAll: @Sendable @escaping () async -> Void = {}
    ) {
        self.start = start
        self.endAll = endAll
    }

}

public extension DebugLiveActivityClient {

    static let previewValue = DebugLiveActivityClient()

}
