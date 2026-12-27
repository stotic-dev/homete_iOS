//
//  HouseworkErrorCode.swift
//  LocalPackage
//

/// 家事の状態を変える関数が`failed-precondition`で返す理由のコード
///
/// homete_backendが`details`の`houseworkErrorCode`に載せる（homete_backendの`docs/api.md`）。
public enum HouseworkErrorCode: String, Sendable, CaseIterable {

    /// 同じ日・同じテンプレートの家事が、別のIDですでにある
    case templateHouseworkAlreadyExists = "template-housework-already-exists"
    /// 家事の今の状態が`expectedState`と違う（同居人が先に変更した）
    case houseworkStateMismatch = "housework-state-mismatch"
    /// 未完了の家事にしかできない操作（お願い・お願いの取り下げ）で、家事が未完了でない（ADR-0087）
    case houseworkNotIncomplete = "housework-not-incomplete"
    /// 完了済みの家事にしかできない操作で、家事が完了済みでない
    case houseworkNotCompleted = "housework-not-completed"
    /// 担当者のポイントの合計が、家事の今の合計ポイントと合わない
    case executorPointTotalMismatch = "executor-point-total-mismatch"
    /// 家事のポイントが読めない（保存されたデータが不正）
    case invalidHouseworkPoint = "invalid-housework-point"

}

public extension HouseworkErrorCode {

    /// Functionsが`details`に載せる理由のコードのキー
    static let serverCodeKey = "houseworkErrorCode"

    /// 理由のコードが無いときに、同じテンプレートの家事の重複を見分けるサーバーのメッセージの書き出し
    ///
    /// - Note: homete_backend #49（`details.houseworkErrorCode`）が本番に出る前のサーバーはコードを返さないため、
    ///         それまでのフォールバックとして残す。本番に出て、コードを返さないサーバーが無くなったら外す
    static let legacyTemplateDuplicateMessagePrefix = "Template housework "

}

public extension DomainError {

    /// 家事の状態を変える関数の`failed-precondition`を、画面で伝えるエラーにする
    ///
    /// 同じテンプレートの家事の重複だけ「登録済み」、それ以外（知らないコード・コードが無いときも含む）は
    /// 「同居人が先に変更した」にする。コードが無いときだけ、メッセージの書き出しで重複を見分ける。
    /// - Parameters:
    ///   - serverCode: `details`の`houseworkErrorCode`の値
    ///   - message: サーバーのエラーメッセージ
    static func houseworkPreconditionFailed(serverCode: String?, message: String) -> Self {
        guard let serverCode else {
            return message.hasPrefix(HouseworkErrorCode.legacyTemplateDuplicateMessagePrefix)
                ? .houseworkAlreadyRegistered
                : .houseworkChangedByOther
        }
        return HouseworkErrorCode(rawValue: serverCode) == .templateHouseworkAlreadyExists
            ? .houseworkAlreadyRegistered
            : .houseworkChangedByOther
    }

}
