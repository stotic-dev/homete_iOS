//
//  HouseworkCommand.swift
//  LocalPackage
//

import Foundation

/// 家事を完了にする1件分（`completehouseworks`の`items`の1要素）
public struct HouseworkCompletionCommand: Equatable, Sendable {

    /// 完了にする家事。まだ登録されていない（テンプレートから出している）家事なら、サーバーがこの内容でドキュメントを作る
    public let item: HouseworkItem
    /// 登録済みの家事か。`false`なら`item`の内容を`housework`として送る
    public let isRegistered: Bool
    /// 担当者と、配分した割合・ポイント（`effort`で上乗せした後のポイントを配分したもの）
    public let executors: [HouseworkExecutor]
    public let effort: HouseworkEffort
    /// 完了通知に添えるコメント。空なら添えない
    /// - Note: 1件だけ完了にするときにしか付けられない（サーバーが`invalid-argument`で弾く）
    public let comment: String

    public init(
        item: HouseworkItem,
        isRegistered: Bool,
        executors: [HouseworkExecutor],
        effort: HouseworkEffort,
        comment: String = ""
    ) {
        self.item = item
        self.isRegistered = isRegistered
        self.executors = executors
        self.effort = effort
        self.comment = comment
    }

}

/// 家事を「やらない」にする1件分（`skiphousework`の`items`の1要素）
public struct HouseworkSkipCommand: Equatable, Sendable {

    /// 「やらない」にする家事。まだ登録されていない家事なら、サーバーがこの内容でドキュメントを作る
    public let item: HouseworkItem
    /// 登録済みの家事か。`false`なら`item`の内容を`housework`として送る
    public let isRegistered: Bool

    public init(item: HouseworkItem, isRegistered: Bool) {
        self.item = item
        self.isRegistered = isRegistered
    }

}

/// ありがとうを記録した結果（`sendhouseworkthanks`のレスポンスの1要素）
public enum HouseworkThanksCommandResult: String, Equatable, Sendable {

    /// 初めて記録した
    case recorded
    /// 送った家事のコメントを書き足した・直した
    case updated
    /// 何もしなかった（完了済みでない・担当者に自分以外がいない・送った家事にコメントなしで送った）
    case skipped

}

/// 家事の状態を変える関数の失敗のうち、呼び出し側で扱いを分けるもの
public enum HouseworkCommandError: Error, Equatable, Sendable {

    /// 家事の状態が操作の前提と合わない（`failed-precondition`）
    ///
    /// 画面を開いている間に同居人が未完了に戻した・完了をやり直して合計ポイントが変わったときなど
    case stateChanged

}
