//
//  PendingRoute.swift
//  LocalPackage
//

import Foundation

/// 通知のタップやApp Intentでアプリを開いたときに表示する画面
public enum PendingRoute: Equatable, Sendable {

    /// 家事の詳細画面（ありがとう・家事のお願いの通知のタップ）
    case houseworkDetail(houseworkId: String)
    /// 今日の家事の完了シート（App Intent）
    /// - Note: 家事は日ごとに別のIDになるため、日をまたいでも変わらない家事の名前で指定する
    case houseworkComplete(houseworkTitle: String)
    /// がんばりの分析画面（App Intent）
    case contributionAnalytics
    /// 問い合わせの詳細画面（運営の返信の通知のタップ）
    case inquiryDetail(inquiryId: String)
    /// お知らせの一覧（運営からのお知らせの通知のタップ）
    case announcementList
    /// ありがとうを伝えられる今日の家事の一覧（ありがとうを促すLive Activityのタップ）
    case thanksTargetList

}

public extension PendingRoute {

    /// タップされた通知の`userInfo`から開く画面を決める
    /// - Returns: 開く画面が決まっていない通知の場合は`nil`
    init?(userInfo: [AnyHashable: Any]) {
        if let data = HouseworkThanksNotificationData(userInfo: userInfo) {
            self = .houseworkDetail(houseworkId: data.houseworkId)
        } else if let data = HouseworkRequestNotificationData(userInfo: userInfo) {
            self = .houseworkDetail(houseworkId: data.houseworkId)
        } else if let data = InquiryReplyNotificationData(userInfo: userInfo) {
            self = .inquiryDetail(inquiryId: data.inquiryId)
        } else if AnnouncementNotificationData(userInfo: userInfo) != nil {
            self = .announcementList
        } else {
            return nil
        }
    }

    /// OSから渡されたURLから開く画面を決める
    /// - Returns: 開く画面が決まっていないURL（招待リンクなど）の場合は`nil`
    init?(url: URL) {
        guard ThanksLiveActivityLink.matches(url) else { return nil }
        self = .thanksTargetList
    }

}
