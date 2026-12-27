//
//  HouseworkRequestAnalyticsAction.swift
//  LocalPackage
//

/// 家事のお願いで何をしたか（`housework_request`イベントの`action`）
public enum HouseworkRequestAnalyticsKind: String, Equatable, Sendable {

    /// お願いしていない家事をお願いした
    case request
    /// お願い中の家事を、ほかの人にお願いし直した
    case reassign
    /// お願いを取り下げた
    case withdraw

}

/// 家事のお願いをした画面（`housework_request`イベントの`step`）
public enum HouseworkRequestAnalyticsStep: String, Equatable, Sendable {

    /// 家事を追加する画面
    case register
    /// ダッシュボード
    case dashboard
    /// 家事ボード（クイックアクション・まとめて選んだ操作）
    case board
    /// 家事の詳細
    case detail

}

/// 操作した人と、家事のお願いとの関係
public enum HouseworkRequestAnalyticsRole: String, Equatable, Sendable {

    /// お願いした人（新しくお願いしたときは、操作した人がお願いした人になる）
    case requester
    /// お願いされた人
    case requestee
    /// どちらでもないメンバー
    case other

    /// お願いし直す・取り下げる前のお願いと、操作した人から決める
    public init(request: HouseworkRequest, operatorId: String) {
        if request.requesteeId == operatorId {
            self = .requestee
        } else if request.isRequested(by: operatorId) {
            self = .requester
        } else {
            self = .other
        }
    }

}

/// 家事のお願いに関する行動
/// - Note: 家事の記録とは別の機能のまとまりなので、`housework`イベントとは分けて`housework_request`イベント1つにまとめ、
///         `action`で区別する（ADR-0009）
public struct HouseworkRequestAnalyticsAction: Equatable, Sendable {

    public let kind: HouseworkRequestAnalyticsKind
    public let step: HouseworkRequestAnalyticsStep
    public let role: HouseworkRequestAnalyticsRole
    public let isSuccess: Bool

    public init(
        kind: HouseworkRequestAnalyticsKind,
        step: HouseworkRequestAnalyticsStep,
        role: HouseworkRequestAnalyticsRole,
        isSuccess: Bool
    ) {
        self.kind = kind
        self.step = step
        self.role = role
        self.isSuccess = isSuccess
    }

}

extension HouseworkRequestAnalyticsAction {

    /// `housework_request`イベントに載せるパラメータ
    ///
    /// `has_message`は、お願い・お願いし直すときだけ載せる。メッセージはまだ添えられないので`false`にする
    var parameters: [String: String] {
        var parameters = [
            "action": kind.rawValue,
            "step": step.rawValue,
            "role": role.rawValue,
            "result": isSuccess ? "success" : "failure",
        ]
        if kind != .withdraw {
            parameters["has_message"] = "false"
        }
        return parameters
    }

}
