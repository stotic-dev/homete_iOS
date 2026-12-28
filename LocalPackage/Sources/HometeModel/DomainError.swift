//
//  DomainError.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/08/09.
//

public enum DomainError: Error, Equatable, Sendable {

    case failAuth
    case noNetwork
    /// 端末がオフラインと分かっていたので、バックエンドの関数を呼ばなかった
    ///
    /// 呼んでから通信に失敗した`noNetwork`と分け、画面を変えずに「オフラインです」と伝えるのに使う
    case offline
    /// ログイン中にFirestore上のアカウントが見つからない（サーバ側で消えているなど）
    case accountNotFound
    /// 家事の状態が、操作したときに見ていた状態と違っていた（同居人が先に変えた）
    ///
    /// サーバーが`expectedState`と今の状態を比べて弾いたとき（`failed-precondition`）。
    /// 手伝った人の追加で、画面を開いている間に同居人が未完了に戻した・完了をやり直したときも含む
    case houseworkChangedByOther
    /// 同じ日・同じテンプレートの家事を、同居人が先に登録していた
    case houseworkAlreadyRegistered
    /// 「もう一度やる」で足した家事が、まだサーバーに保存されていない
    ///
    /// 応答を待たずに仮のIDで画面に出しているので、保存が届くまではほかの操作の関数を呼べない
    case houseworkNotSavedYet
    case other

}

public extension DomainError {

    static func make(_ error: (any Error)?) -> Self? {
        guard let error else { return nil }
        return error as? DomainError ?? .other
    }

}
