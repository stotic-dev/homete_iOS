//
//  PushNotificationContent.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/11/12.
//

import Foundation

/// 同居人へ送るプッシュ通知の内容
///
/// 文面は送る側の端末の言語で組み立てるが、受け取った端末では`message`から受け取った側の言語で組み立て直す
/// （Notification Service Extension）。そのため文面そのものではなく、通知の種類と差し込む値を持つ。
public struct PushNotificationContent: Equatable, Sendable {

    public let message: Message
    /// ふりかえり通知の予約用データ。付けないときは`nil`
    public let completedData: HouseworkCompletedNotificationData?
    /// 通知をタップしたときに、ありがとうが届いた家事の詳細画面を開くためのデータ。ありがとうの通知以外は`nil`
    public let thanksData: HouseworkThanksNotificationData?
    /// 通知をタップしたときに、お願いした・された家事の詳細画面を開くためのデータ。1件の家事のお願いの通知以外は`nil`
    public let requestData: HouseworkRequestNotificationData?

    public init(
        message: Message,
        completedData: HouseworkCompletedNotificationData? = nil,
        thanksData: HouseworkThanksNotificationData? = nil,
        requestData: HouseworkRequestNotificationData? = nil
    ) {
        self.message = message
        self.completedData = completedData
        self.thanksData = thanksData
        self.requestData = requestData
    }

}

public extension PushNotificationContent {

    /// 通知の種類と、文面に差し込む値
    enum Message: Equatable, Sendable, Codable {

        /// 自分で終えた家事の完了
        case completed(executorName: String, houseworkTitle: String, comment: String)
        /// 他の人が担当した家事を、代わりに完了にした
        /// - Parameters:
        ///   - reporterName: 完了にした人の名前
        ///   - executorNames: 担当者の名前（完了にした人が含まれることもある）
        case proxyCompleted(reporterName: String, executorNames: [String], houseworkTitle: String, comment: String)
        /// まとめて完了にした
        case completedBulk(executorName: String, count: Int)
        /// ありがとうが届いた
        case thanks(senderName: String, houseworkTitle: String, comment: String)
        /// 家事をお願いされた（お願いし直されて、新しくお願いされた人になったときも含む）
        case requested(requesterName: String, houseworkTitle: String)
        /// 家事をまとめてお願いされた
        case requestedBulk(requesterName: String, count: Int)
        /// お願いされていた・お願いしていた家事が、ほかの人にお願いし直された
        /// - Parameters:
        ///   - reassignerName: お願いし直した人の名前
        ///   - requesteeName: 新しくお願いされた人の名前
        case requestReassigned(reassignerName: String, requesteeName: String, houseworkTitle: String)
        /// お願いされていた・お願いしていた家事が、まとめてほかの人にお願いし直された
        case requestReassignedBulk(reassignerName: String, requesteeName: String, count: Int)
        /// お願いが取り下げられた
        /// - Parameter withdrawerName: 取り下げた人の名前
        case requestWithdrawn(withdrawerName: String, houseworkTitle: String)
        /// お願いがまとめて取り下げられた
        case requestWithdrawnBulk(withdrawerName: String, count: Int)
        /// お願いした家事が済んだ
        /// - Parameters:
        ///   - reporterName: 完了にした人の名前
        ///   - executorNames: 担当者の名前（完了にした人が含まれることもある）
        ///   - comment: 完了時に添えたコメント。空なら本文に付けない
        case requestCompleted(reporterName: String, executorNames: [String], houseworkTitle: String, comment: String)
        /// お願いした家事が、まとめて済んだ
        case requestCompletedBulk(reporterName: String, count: Int)

    }

    /// 通知のタイトル
    /// - Parameter locale: 文面の言語。`nil`ならアプリが表示している言語
    func title(locale: Locale? = nil) -> String {
        switch message {
        case let .completed(executorName, _, _),
             let .completedBulk(executorName, _):
            LocalizedStringResource.localized("\(executorName)さんが家事を終えました").resolved(locale: locale)

        case let .proxyCompleted(reporterName, _, _, _):
            LocalizedStringResource.localized("\(reporterName)さんが家事の完了を記録しました").resolved(locale: locale)

        case let .thanks(senderName, houseworkTitle, _):
            LocalizedStringResource.localized(
                "\(senderName)さんから「\(houseworkTitle)」にありがとうが届きました",
                comment: "1つめは送った人の名前、2つめは家事の名前"
            )
            .resolved(locale: locale)

        case let .requested(requesterName, _),
             let .requestedBulk(requesterName, _):
            LocalizedStringResource.localized(
                "\(requesterName)さんからお願いが届きました",
                comment: "お願いした人の名前"
            )
            .resolved(locale: locale)

        case let .requestReassigned(reassignerName, _, _),
             let .requestReassignedBulk(reassignerName, _, _):
            LocalizedStringResource.localized(
                "\(reassignerName)さんがお願いし直しました",
                comment: "お願いし直した人の名前"
            )
            .resolved(locale: locale)

        case let .requestWithdrawn(withdrawerName, _),
             let .requestWithdrawnBulk(withdrawerName, _):
            LocalizedStringResource.localized(
                "\(withdrawerName)さんがお願いを取り下げました",
                comment: "取り下げた人の名前"
            )
            .resolved(locale: locale)

        case .requestCompleted, .requestCompletedBulk:
            LocalizedStringResource.localized("お願いした家事が終わりました").resolved(locale: locale)
        }
    }

    /// 通知の本文
    /// - Parameter locale: 文面の言語。`nil`ならアプリが表示している言語
    func body(locale: Locale? = nil) -> String {
        switch message {
        case let .completed(_, houseworkTitle, comment):
            Self.withComment(
                LocalizedStringResource.localized("「\(houseworkTitle)」が完了しました").resolved(locale: locale),
                comment: comment
            )

        case let .proxyCompleted(_, executorNames, houseworkTitle, comment):
            Self.withComment(
                LocalizedStringResource.localized(
                    "「\(houseworkTitle)」（担当：\(Self.executorsLabel(executorNames, locale: locale))）",
                    comment: "1つめは家事の名前、2つめは担当者の名前を並べたもの"
                )
                .resolved(locale: locale),
                comment: comment
            )

        case let .completedBulk(_, count):
            LocalizedStringResource.localized("\(count)件の家事が完了しました").resolved(locale: locale)

        case let .thanks(_, _, comment):
            comment

        case .requested, .requestedBulk, .requestReassigned, .requestReassignedBulk, .requestWithdrawn,
             .requestWithdrawnBulk, .requestCompleted, .requestCompletedBulk:
            requestBody(locale: locale)
        }
    }

    /// 通知のdataとして送る文字列の辞書
    var payload: [String: String] {
        var payload = [completedData?.payload, thanksData?.payload, requestData?.payload]
            .compactMap(\.self)
            .reduce(into: [String: String]()) { result, payload in
                result.merge(payload) { current, _ in current }
            }
        if let encoded = try? JSONEncoder().encode(message),
           let messageJSON = String(data: encoded, encoding: .utf8) {
            payload[Self.messageKey] = messageJSON
        }
        return payload
    }

    /// 受け取った通知の`userInfo`から、組み立て直すための内容を復元する
    /// - Returns: 種類を読み取れない場合（古いアプリから届いた通知など）は`nil`
    init?(userInfo: [AnyHashable: Any]) {
        guard let messageJSON = userInfo[Self.messageKey] as? String,
              let message = try? JSONDecoder().decode(Message.self, from: Data(messageJSON.utf8)) else { return nil }

        self.init(
            message: message,
            completedData: HouseworkCompletedNotificationData(userInfo: userInfo),
            thanksData: HouseworkThanksNotificationData(userInfo: userInfo),
            requestData: HouseworkRequestNotificationData(userInfo: userInfo)
        )
    }

    /// 自分で終えた家事の完了通知
    /// - Parameters:
    ///   - comment: 完了時に添えたコメント。空なら本文に付けない
    ///   - data: ふりかえり通知の予約用データ。付けないときは`nil`
    static func completedMessage(
        executorName: String,
        houseworkTitle: String,
        comment: String,
        data: HouseworkCompletedNotificationData?
    ) -> Self {
        .init(
            message: .completed(executorName: executorName, houseworkTitle: houseworkTitle, comment: comment),
            completedData: data
        )
    }

    /// 他の人が担当した家事を、代わりに完了にしたときの通知
    /// - Parameters:
    ///   - reporterName: 完了にした人の名前
    ///   - executorNames: 担当者の名前（完了にした人が含まれることもある）
    ///   - comment: 完了時に添えたコメント。空なら本文に付けない
    ///   - data: ふりかえり通知の予約用データ。付けないときは`nil`
    static func proxyCompletedMessage(
        reporterName: String,
        executorNames: [String],
        houseworkTitle: String,
        comment: String,
        data: HouseworkCompletedNotificationData?
    ) -> Self {
        .init(
            message: .proxyCompleted(
                reporterName: reporterName,
                executorNames: executorNames,
                houseworkTitle: houseworkTitle,
                comment: comment
            ),
            completedData: data
        )
    }

    static func completedBulkMessage(
        executorName: String,
        count: Int,
        data: HouseworkCompletedNotificationData
    ) -> Self {
        .init(message: .completedBulk(executorName: executorName, count: count), completedData: data)
    }

    /// 完了した家事に届いたありがとうの通知
    /// - Parameter houseworkId: ありがとうが届いた家事のID。通知をタップしたときに、この家事の詳細画面を開く
    static func thanksMessage(
        senderName: String,
        houseworkTitle: String,
        houseworkId: String,
        comment: String
    ) -> Self {
        .init(
            message: .thanks(senderName: senderName, houseworkTitle: houseworkTitle, comment: comment),
            thanksData: .init(houseworkId: houseworkId)
        )
    }

}

private extension PushNotificationContent {

    static let messageKey = "message"

    /// お願いの通知の本文（ADR-0087）。文面はhomete_backendの予備の文面にそろえる
    func requestBody(locale: Locale?) -> String {
        switch message {
        case let .requested(_, houseworkTitle):
            LocalizedStringResource.localized(
                "「\(houseworkTitle)」をお願いされました",
                comment: "家事の名前"
            )
            .resolved(locale: locale)

        case let .requestedBulk(_, count):
            LocalizedStringResource.localized("\(count)件の家事をお願いされました").resolved(locale: locale)

        case let .requestReassigned(_, requesteeName, houseworkTitle):
            LocalizedStringResource.localized(
                "「\(houseworkTitle)」を\(requesteeName)さんにお願いし直しました",
                comment: "1つめは家事の名前、2つめは新しくお願いされた人の名前"
            )
            .resolved(locale: locale)

        case let .requestReassignedBulk(_, requesteeName, count):
            LocalizedStringResource.localized(
                "\(count)件の家事を\(requesteeName)さんにお願いし直しました",
                comment: "1つめは家事の件数、2つめは新しくお願いされた人の名前"
            )
            .resolved(locale: locale)

        case let .requestWithdrawn(_, houseworkTitle):
            LocalizedStringResource.localized(
                "「\(houseworkTitle)」のお願いが取り下げられました",
                comment: "家事の名前"
            )
            .resolved(locale: locale)

        case let .requestWithdrawnBulk(_, count):
            LocalizedStringResource.localized("\(count)件の家事のお願いが取り下げられました").resolved(locale: locale)

        case let .requestCompleted(_, executorNames, houseworkTitle, comment):
            Self.withComment(
                LocalizedStringResource.localized(
                    "\(Self.executorsLabel(executorNames, locale: locale))が「\(houseworkTitle)」を済ませました",
                    comment: "1つめは担当者の名前を並べたもの（例: Aさん・Bさん）、2つめは家事の名前"
                )
                .resolved(locale: locale),
                comment: comment
            )

        case let .requestCompletedBulk(reporterName, count):
            LocalizedStringResource.localized(
                "\(reporterName)さんがお願いした家事を\(count)件済ませました",
                comment: "1つめは完了にした人の名前、2つめは家事の件数"
            )
            .resolved(locale: locale)

        case .completed, .proxyCompleted, .completedBulk, .thanks:
            ""
        }
    }

    static func withComment(_ message: String, comment: String) -> String {
        comment.isEmpty ? message : "\(message)\n\(comment)"
    }

    /// 担当者の名前を「Aさん・Bさん」のように並べる
    static func executorsLabel(_ names: [String], locale: Locale?) -> String {
        names
            .map { LocalizedStringResource.localized("\($0)さん", comment: "担当者の名前に付ける敬称").resolved(locale: locale) }
            .joined(
                separator: LocalizedStringResource.localized("・", comment: "名前を並べるときの区切り（例: Aさん・Bさん、月曜日・木曜日）")
                    .resolved(locale: locale)
            )
    }

}
