//
//  HouseworkRequestNotificationData.swift
//  LocalPackage
//

import Foundation

/// 家事のお願い（お願いした・お願いし直した・取り下げた・済んだ）を知らせる通知に載せる付加情報
///
/// 通知をタップして開いたときに、その家事の詳細画面を開くために使う。まとめてお願いした通知には付けない（開く家事が1つに決まらないため）。
/// FCMのdataは文字列の値しか持てないため、文字列の辞書との相互変換を持つ。
public struct HouseworkRequestNotificationData: Equatable, Sendable {

    /// お願いした・された家事のID
    public let houseworkId: String

    public init(houseworkId: String) {
        self.houseworkId = houseworkId
    }

}

public extension HouseworkRequestNotificationData {

    /// 通知のdataとして送る文字列の辞書
    var payload: [String: String] {
        [
            Self.typeKey: Self.typeValue,
            Self.houseworkIdKey: houseworkId,
        ]
    }

    /// 受け取った通知の`userInfo`から復元する
    /// - Returns: 家事のお願いの通知でない場合、または家事のIDが読み取れない場合は`nil`
    init?(userInfo: [AnyHashable: Any]) {
        guard userInfo[Self.typeKey] as? String == Self.typeValue,
              let houseworkId = userInfo[Self.houseworkIdKey] as? String,
              !houseworkId.isEmpty else { return nil }

        self.init(houseworkId: houseworkId)
    }

}

private extension HouseworkRequestNotificationData {

    static let typeKey = "type"
    static let typeValue = "houseworkRequest"
    static let houseworkIdKey = "houseworkId"

}
