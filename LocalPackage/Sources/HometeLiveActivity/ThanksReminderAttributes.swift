//
//  ThanksReminderAttributes.swift
//  LocalPackage
//

#if os(iOS)
import ActivityKit
import HometeDomain

/// ありがとうを促すLive Activityの属性
///
/// 21:00（日本時間）にサーバー（homete_backend）がpush-to-startで開始し、0:00に終了する（doc/adr/0073）。
/// アプリ本体とWidget Extensionで同じ型を使う。
/// - Important: push-to-startのペイロードの`attributes-type`には、この型の名前をそのまま指定する。
///              型名やプロパティ名を変えると、サーバーから開始できなくなる
public struct ThanksReminderAttributes: ActivityAttributes, Sendable {

    /// 表示中に変わる値
    ///
    /// サーバーはpush-to-startで空の`content-state`（`{}`）を送り、件数はアプリが数えて`Activity.update`で入れる。
    /// アプリが数えるのは、開始したときにシステムがアプリをバックグラウンドで起こしたとき、
    /// 同居人の家事の完了通知（`content-available`付き）で起こされたとき、アプリでありがとうを伝えたとき。
    public struct ContentState: Codable, Hashable, Sendable {

        /// プログレスリングに出す進み具合。アプリがまだ数えていなければ`nil`
        /// - Note: サーバーが送る`{}`をデコードできるよう、Optionalにしておく
        public var progress: ThanksReminderProgress?

        public init(progress: ThanksReminderProgress? = nil) {
            self.progress = progress
        }

    }

    /// 表示する日（日本時間の`yyyy-MM-dd`）
    /// - Note: 0:00の終了が届かなかった場合に、アプリが前日以前のものを見分けて終了するために使う
    public let day: String

    public init(day: String) {
        self.day = day
    }

}
#endif
