//
//  ThanksReminderAttributes.swift
//  LocalPackage
//

#if os(iOS)
import ActivityKit

/// ありがとうを促すLive Activityの属性
///
/// 21:00（日本時間）にサーバー（homete_backend）がpush-to-startで開始し、0:00に終了する（doc/adr/0073）。
/// アプリ本体とWidget Extensionで同じ型を使う。
/// - Important: push-to-startのペイロードの`attributes-type`には、この型の名前をそのまま指定する。
///              型名やプロパティ名を変えると、サーバーから開始できなくなる
public struct ThanksReminderAttributes: ActivityAttributes, Sendable {

    /// 表示中に変わる値
    /// - Note: 件数はアプリの外で更新できず表示がずれるため、今は何も持たない
    public struct ContentState: Codable, Hashable, Sendable {

        public init() {}

    }

    /// 表示する日（日本時間の`yyyy-MM-dd`）
    /// - Note: 0:00の終了が届かなかった場合に、アプリが前日以前のものを見分けて終了するために使う
    public let day: String

    public init(day: String) {
        self.day = day
    }

}
#endif
