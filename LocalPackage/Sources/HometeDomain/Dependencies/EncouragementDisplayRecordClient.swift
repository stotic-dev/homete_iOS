//
//  EncouragementDisplayRecordClient.swift
//  LocalPackage
//

import HometeModel

/// ダッシュボードの励ましのカードに、届いたありがとう・過去の促しを出した記録の読み書き
///
/// 1日に出す回数の上限と、×で隠した状態を、アプリを終了しても覚えておくために使う。
/// 端末内に同期的に保存するので、読み書きは待たない（画面の最初の描画から記録どおりに出すため）
public struct EncouragementDisplayRecordClient: Sendable {

    /// 届いたありがとうを出した記録を読み出す。記録が無ければ空の記録
    public let loadReceivedThanks: @Sendable () -> ReceivedThanksDisplayRecord
    /// 届いたありがとうを出した記録を保存する
    public let saveReceivedThanks: @Sendable (ReceivedThanksDisplayRecord) -> Void
    /// 過去の促しを出した記録を読み出す。記録が無ければ空の記録
    public let loadPastThanksPrompt: @Sendable () -> PastThanksPromptDisplayRecord
    /// 過去の促しを出した記録を保存する
    public let savePastThanksPrompt: @Sendable (PastThanksPromptDisplayRecord) -> Void

    public init(
        loadReceivedThanks: @Sendable @escaping () -> ReceivedThanksDisplayRecord,
        saveReceivedThanks: @Sendable @escaping (ReceivedThanksDisplayRecord) -> Void,
        loadPastThanksPrompt: @Sendable @escaping () -> PastThanksPromptDisplayRecord,
        savePastThanksPrompt: @Sendable @escaping (PastThanksPromptDisplayRecord) -> Void
    ) {
        self.loadReceivedThanks = loadReceivedThanks
        self.saveReceivedThanks = saveReceivedThanks
        self.loadPastThanksPrompt = loadPastThanksPrompt
        self.savePastThanksPrompt = savePastThanksPrompt
    }

}

public extension EncouragementDisplayRecordClient {

    /// Previewでは記録を残さず、毎回まだ出していない状態から始める
    static let previewValue = EncouragementDisplayRecordClient(
        loadReceivedThanks: { .init() },
        saveReceivedThanks: { _ in },
        loadPastThanksPrompt: { .init() },
        savePastThanksPrompt: { _ in }
    )

}
