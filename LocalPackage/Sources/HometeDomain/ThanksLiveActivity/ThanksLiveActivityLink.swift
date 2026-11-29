//
//  ThanksLiveActivityLink.swift
//  LocalPackage
//

import Foundation

/// ありがとうを促すLive Activityをタップしたときに開くURLの生成・解析を行う
///
/// Live Activityは`widgetURL`で渡したURLでアプリを開く。招待リンクと同じカスタムURLスキームを使い、
/// `<customScheme>://thanks-target-list`で、ありがとうを伝えられる今日の家事の一覧を開く。
public enum ThanksLiveActivityLink {

    /// URLのホスト
    static let host = "thanks-target-list"

    /// Live Activityのタップで開くURL
    public static var url: URL {
        var components = URLComponents()
        components.scheme = CohabitantInvitationLink.customScheme
        components.host = host
        // スキームとホストは固定の値なので、組み立てに失敗することはない
        // swiftlint:disable:next force_unwrapping
        return components.url!
    }

    /// OSから渡されたURLが、Live Activityのタップで開いたものかどうか
    public static func matches(_ url: URL) -> Bool {
        url.scheme == CohabitantInvitationLink.customScheme && url.host() == host
    }

}
