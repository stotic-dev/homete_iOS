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
    /// 担当者と、配分する割合。ポイントはサーバーが`effort`で上乗せして配分する
    ///
    /// `nil`ならサーバーが、呼び出した人だけを担当者にして満額を配分する（クイックアクション・まとめて完了・Siri）
    public let executors: [HouseworkExecutorShare]?
    public let effort: HouseworkEffort
    /// 完了通知に添えるコメント。空なら添えない
    /// - Note: 1件だけ完了にするときにしか付けられない（サーバーが`invalid-argument`で弾く）
    public let comment: String

    public init(
        item: HouseworkItem,
        isRegistered: Bool,
        executors: [HouseworkExecutorShare]?,
        effort: HouseworkEffort,
        comment: String = ""
    ) {
        self.item = item
        self.isRegistered = isRegistered
        self.executors = executors
        self.effort = effort
        self.comment = comment
    }

    /// 完了にする前の家事の状態として、呼び出し側が見ているもの（`expectedState`）
    ///
    /// サーバーは今の状態と違えば弾く（`DomainError.houseworkChangedByOther`）。古い画面から操作して、
    /// 同居人の完了（担当者・届いていたありがとう）を上書きしないため。まだ登録されていない家事は未完了として送る
    public var expectedState: HouseworkState {
        isRegistered ? item.state : .incomplete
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

    /// 「やらない」にする前の家事の状態として、呼び出し側が見ているもの（`expectedState`）
    /// - Note: 扱いは`HouseworkCompletionCommand.expectedState`と同じ
    public var expectedState: HouseworkState {
        isRegistered ? item.state : .incomplete
    }

}

/// 家事をお願いする1件分（`requesthouseworks`の`items`の1要素）
public struct HouseworkRequestCommand: Equatable, Sendable {

    /// お願いする家事。まだ登録されていない家事なら、サーバーがこの内容でドキュメントを作る
    public let item: HouseworkItem
    /// 登録済みの家事か。`false`なら`item`の内容を`housework`として送る
    public let isRegistered: Bool

    public init(item: HouseworkItem, isRegistered: Bool) {
        self.item = item
        self.isRegistered = isRegistered
    }

}

/// 家事を完了にした結果（`completehouseworks`のレスポンスの1要素）
public struct HouseworkCompletionResult: Equatable, Sendable {

    public let houseworkId: String
    /// サーバーが決めて書いた担当者（ポイントを含む）
    public let executors: [HouseworkExecutor]

    public init(houseworkId: String, executors: [HouseworkExecutor]) {
        self.houseworkId = houseworkId
        self.executors = executors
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
