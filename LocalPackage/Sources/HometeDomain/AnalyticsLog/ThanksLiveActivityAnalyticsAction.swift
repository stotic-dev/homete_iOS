//
//  ThanksLiveActivityAnalyticsAction.swift
//  LocalPackage
//

/// ありがとうを促すLive Activityに関する行動
/// - Note: 行動ごとにイベント名を増やさず、`thanks_live_activity`イベント1つにまとめて`action`で区別する（ADR-0009）。
///         表示した回数はサーバーの送信件数（homete_backend のログ）で見る
public enum ThanksLiveActivityAnalyticsAction: Equatable, Sendable {

    /// Live Activityをタップしてアプリを開いた
    case opened
    /// 通知設定画面で、Live Activityを受け取るかどうかを切り替えた
    case settingChanged(isEnabled: Bool)

}

extension ThanksLiveActivityAnalyticsAction {

    /// `thanks_live_activity`イベントに載せるパラメータ
    var parameters: [String: String] {
        switch self {
        case .opened:
            ["action": "open"]

        case let .settingChanged(isEnabled):
            ["action": "setting_change", "is_enabled": isEnabled ? "true" : "false"]
        }
    }

}
