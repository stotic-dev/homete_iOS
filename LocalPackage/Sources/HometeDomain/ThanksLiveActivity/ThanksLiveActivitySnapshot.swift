//
//  ThanksLiveActivitySnapshot.swift
//  LocalPackage
//

import Foundation

/// 端末で表示中の、ありがとうを促すLive Activity
/// - Note: ActivityKitの`Activity`はmacOSのテストで扱えないため、判定に使う値だけを写す
public struct ThanksLiveActivitySnapshot: Equatable, Sendable {

    /// `Activity.id`
    public let id: String
    /// 表示する日（`ThanksReminderAttributes.day`。日本時間の`yyyy-MM-dd`）
    public let day: String
    /// いま表示している進み具合
    public let progress: ThanksReminderProgress?

    public init(id: String, day: String, progress: ThanksReminderProgress?) {
        self.id = id
        self.day = day
        self.progress = progress
    }

}

/// 開始されたLive Activityの更新用トークン
public struct ThanksLiveActivityUpdateToken: Equatable, Sendable {

    /// トークンを受け取ったLive Activity
    public let activity: ThanksLiveActivitySnapshot
    /// 更新用トークン（16進の文字列）
    public let token: String

    public init(activity: ThanksLiveActivitySnapshot, token: String) {
        self.activity = activity
        self.token = token
    }

}

/// Live Activityを終了したあと、いつロック画面から消すか
public enum ThanksLiveActivityDismissal: Equatable, Sendable {

    /// すぐに消す
    case immediate
    /// 指定した時刻まで残す
    case after(Date)

}
