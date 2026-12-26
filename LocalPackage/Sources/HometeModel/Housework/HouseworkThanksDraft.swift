//
//  HouseworkThanksDraft.swift
//  LocalPackage
//

import Foundation

/// ありがとうに添えるメッセージの入力
///
/// 送れるかの判定を、ハーフモーダルの描画（`HouseworkThanksView`）と送る処理（`HouseworkThanksViewModel`）で揃えるために置く。
public struct HouseworkThanksDraft: Equatable, Sendable {

    /// 入力中のメッセージ（前後の空白・改行を含む）
    public var message: String
    /// すでに送ったありがとう。あればコメントの編集として開く
    public let sentThanks: HouseworkThanks?

    /// 入力欄には、送ったコメントがあればそれを入れておく
    public init(sentThanks: HouseworkThanks?) {
        self.init(message: sentThanks?.comment ?? "", sentThanks: sentThanks)
    }

    public init(message: String, sentThanks: HouseworkThanks?) {
        self.message = message
        self.sentThanks = sentThanks
    }

    /// すでに送ったメッセージを直すかどうか
    ///
    /// コメントなしで送ったありがとうに書き足す場合は、まだメッセージを送っていないので編集として扱わない。
    public var isEditingMessage: Bool {
        sentThanks?.comment != nil
    }

    /// 前後の空白・改行を除いた、送るメッセージ
    public var trimmedMessage: String {
        message.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// コメントが上限の文字数を超えているか
    ///
    /// 入力中に切り詰めると、日本語の変換中の文字まで消えてしまうため、超えた入力も受け付けた上で送れなくする。
    public var isOverCommentLimit: Bool {
        trimmedMessage.count > HouseworkThanks.commentMaxLength
    }

    /// 空のまま・上限を超えている・編集で内容を変えていないときは送れない
    public var canSubmit: Bool {
        !trimmedMessage.isEmpty && !isOverCommentLimit && trimmedMessage != sentThanks?.comment
    }

}
