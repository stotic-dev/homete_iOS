//
//  HouseworkAnalyticsAction.swift
//  LocalPackage
//

/// 家事に関する行動の起点画面
public enum HouseworkAnalyticsStep: String, Equatable, Sendable {

    /// ダッシュボード（ホーム画面の今日の家事サマリー、未完了の家事一覧を含む）
    case dashboard
    /// 家事ボード
    case board
    /// 家事の詳細
    case detail
    /// ありがとうを伝える画面
    case thanks
    /// ダッシュボードの感謝の促しから開いた、ありがとうを伝えられる家事の一覧
    case commentPrompt = "comment_prompt"
    /// アプリを開かずに実行したApp Intent（Siri・Spotlight・ショートカットApp）
    case appIntent = "app_intent"

}

/// 家事を完了にしたときの担当者の組み合わせ
public enum HouseworkAnalyticsExecutorType: String, Equatable, Sendable {

    /// 操作した本人だけが担当者
    case ownOnly = "self"
    /// 操作した本人以外だけが担当者（代わりに記録した）
    case others
    /// 操作した本人を含む複数人が担当者（手分けした）
    case shared

    /// - Parameter executorIds: 担当者のユーザーID。空なら操作した本人だけが担当者（サーバーが決める）
    public init(executorIds: [String], reporterId: String) {
        let includesReporter = executorIds.isEmpty || executorIds.contains(reporterId)
        let includesOthers = executorIds.contains { $0 != reporterId }
        switch (includesReporter, includesOthers) {
        case (true, true):
            self = .shared

        case (false, true):
            self = .others

        case (_, false):
            self = .ownOnly
        }
    }

}

/// 登録した家事の入力元
public enum HouseworkRegisterSource: String, Equatable, Sendable {

    /// いつもの家事から選んだ
    case frequent
    /// 新しく入力した
    case manual

}

/// 家事に関する行動
/// - Note: GA4はプロパティごとに定義できるイベント名の数に上限があるため、行動ごとにイベント名を増やさず
///         `housework`イベント1つにまとめ、この型が生成するパラメータで区別する
public enum HouseworkAnalyticsAction: Equatable, Sendable {

    /// 家事を登録した
    /// - Note: まとめて登録した場合も、家事1件につき1イベント送る
    case register(step: HouseworkAnalyticsStep, source: HouseworkRegisterSource, isSuccess: Bool)
    /// 家事を完了にした
    /// - Parameter requestRole: お願いされていた家事なら、完了にした人がお願いされた人か（`requestee`）、
    ///   それ以外のメンバーか（`other`）。お願いされていない家事は`nil`（ADR-0087）
    case complete(
        step: HouseworkAnalyticsStep,
        executorType: HouseworkAnalyticsExecutorType,
        effort: HouseworkEffort,
        isSuccess: Bool,
        requestRole: HouseworkRequestAnalyticsRole? = nil
    )
    /// 完了した家事をもう一度やった
    case redo(step: HouseworkAnalyticsStep, isSuccess: Bool)
    /// 完了した家事に手伝った人を追加した
    case addHelper(step: HouseworkAnalyticsStep, isSuccess: Bool)
    /// 完了した家事にありがとうを伝えた
    case sendThanks(step: HouseworkAnalyticsStep, isSuccess: Bool)
    /// 送ったありがとうのメッセージを編集した
    case editThanks(step: HouseworkAnalyticsStep, isSuccess: Bool)
    /// 家事を未完了に戻した
    case returnIncomplete(step: HouseworkAnalyticsStep, isSuccess: Bool)
    /// 家事を削除した
    case delete(step: HouseworkAnalyticsStep, isSuccess: Bool)
    /// 家事のメモ（テキスト・チェックリストの項目）を編集した
    /// - Note: チェックの切り替えは頻度が高く、利用状況を見るには編集だけで足りるため送らない
    case editMemo(step: HouseworkAnalyticsStep, isSuccess: Bool)
    /// 家事に画像を添えた（家事詳細から追加した、または家事を追加する画面で画像を付けて登録した）
    /// - Note: 一度に何枚選んでも、操作1回につき1イベント送る
    case addImage(step: HouseworkAnalyticsStep, isSuccess: Bool)
    /// 家事に添えた画像を消した
    case removeImage(step: HouseworkAnalyticsStep, isSuccess: Bool)
    /// 未完了の家事を別の日へまわした
    case postpone(step: HouseworkAnalyticsStep, outcome: HouseworkPostponePlan.Outcome, isSuccess: Bool)

}

extension HouseworkAnalyticsAction {

    /// `housework`イベントに載せるパラメータ
    /// - Note: `action`は全ケースで送り、`step`・`executor_type`・`effort`・`source`・`kind`・`role`・`result`は
    ///         それぞれ意味を持つケースのみ追加する
    var parameters: [String: String] {
        var parameters = ["action": action]
        if let step {
            parameters["step"] = step
        }
        if let executorType {
            parameters["executor_type"] = executorType
        }
        if let effort {
            parameters["effort"] = effort
        }
        if let source {
            parameters["source"] = source
        }
        if let kind {
            parameters["kind"] = kind
        }
        if case let .complete(_, _, _, _, requestRole?) = self {
            parameters["role"] = requestRole.rawValue
        }
        if let result {
            parameters["result"] = result
        }
        return parameters
    }

}

private extension HouseworkAnalyticsAction {

    /// どの画面での行動かを示す
    var step: String? {
        switch self {
        case let .register(step, _, _),
             let .complete(step, _, _, _, _),
             let .redo(step, _),
             let .addHelper(step, _),
             let .sendThanks(step, _),
             let .editThanks(step, _),
             let .returnIncomplete(step, _),
             let .delete(step, _),
             let .editMemo(step, _),
             let .addImage(step, _),
             let .removeImage(step, _),
             let .postpone(step, _, _):
            step.rawValue
        }
    }

    /// 完了にしたときの担当者の組み合わせ
    var executorType: String? {
        switch self {
        case let .complete(_, executorType, _, _, _):
            executorType.rawValue

        case .register,
             .redo,
             .addHelper,
             .sendThanks,
             .editThanks,
             .returnIncomplete,
             .delete,
             .editMemo,
             .addImage,
             .removeImage,
             .postpone:
            nil
        }
    }

    /// 完了にしたときの頑張り度
    var effort: String? {
        switch self {
        case let .complete(_, _, effort, _, _):
            switch effort {
            case .normal:
                "normal"

            case .hard:
                "hard"

            case .veryHard:
                "very_hard"
            }

        case .register,
             .redo,
             .addHelper,
             .sendThanks,
             .editThanks,
             .returnIncomplete,
             .delete,
             .editMemo,
             .addImage,
             .removeImage,
             .postpone:
            nil
        }
    }

    /// どの行動かを示す
    var action: String {
        switch self {
        case .register:
            "register"

        case .complete:
            "complete"

        case .redo:
            "redo"

        case .addHelper:
            "add_helper"

        case .sendThanks:
            "send_thanks"

        case .editThanks:
            "edit_thanks"

        case .returnIncomplete:
            "return_incomplete"

        case .delete:
            "delete"

        case .editMemo:
            "edit_memo"

        case .addImage:
            "add_image"

        case .removeImage:
            "remove_image"

        case .postpone:
            "postpone"
        }
    }

    /// いつもの家事から選んだか、新しく入力したか。登録にだけ意味を持つ
    var source: String? {
        switch self {
        case let .register(_, source, _):
            source.rawValue

        case .complete,
             .redo,
             .addHelper,
             .sendThanks,
             .editThanks,
             .returnIncomplete,
             .delete,
             .editMemo,
             .addImage,
             .removeImage,
             .postpone:
            nil
        }
    }

    /// 別の日へまわしたときに、単発の家事として移したか、まわす先の家事にまとめたか
    /// - Note: カスタムディメンションを増やさないため、`encouragement_comment`の`kind`と同じキーを使い回す
    var kind: String? {
        switch self {
        case let .postpone(_, outcome, _):
            switch outcome {
            case .moved:
                "moved"

            case .merged:
                "merged"
            }

        case .register,
             .complete,
             .redo,
             .addHelper,
             .sendThanks,
             .editThanks,
             .returnIncomplete,
             .delete,
             .editMemo,
             .addImage,
             .removeImage:
            nil
        }
    }

    /// 行動の結果。GA上でそのまま読める値にするため、真偽値ではなく意味のある文字列にする
    var result: String? {
        switch self {
        case let .register(_, _, isSuccess),
             let .complete(_, _, _, isSuccess, _),
             let .redo(_, isSuccess),
             let .addHelper(_, isSuccess),
             let .sendThanks(_, isSuccess),
             let .editThanks(_, isSuccess),
             let .returnIncomplete(_, isSuccess),
             let .delete(_, isSuccess),
             let .editMemo(_, isSuccess),
             let .addImage(_, isSuccess),
             let .removeImage(_, isSuccess),
             let .postpone(_, _, isSuccess):
            isSuccess ? "success" : "failure"
        }
    }

}
