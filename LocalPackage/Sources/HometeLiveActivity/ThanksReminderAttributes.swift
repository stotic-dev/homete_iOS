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
    /// 件数は、開始時と同居人が家事の状態を変えたときはサーバーが入れ、ありがとうを伝えたときと前面に来たときはアプリが数えて`Activity.update`で入れる。
    /// 0:00の終了では、サーバーは空の`content-state`（`{}`）を送る。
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
