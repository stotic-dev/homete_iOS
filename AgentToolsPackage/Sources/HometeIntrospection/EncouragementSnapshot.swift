//
//  EncouragementSnapshot.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

/// ダッシュボードの励ましのカード
public struct EncouragementSnapshot: Codable, Equatable, Sendable {

    /// 届いたありがとう
    public struct ReceivedThanks: Codable, Equatable, Sendable {

        /// 届いた件数。1つの家事に2人から届いたら2件
        public var count: Int
        /// 送ってくれた人の名前（メンバー一覧の順）
        public var senderNames: [String]

        public init(count: Int, senderNames: [String]) {
            self.count = count
            self.senderNames = senderNames
        }

    }

    /// 上の段に出すもの。`receivedRequest`（あなたへのお願い）・`thanksPrompt`（今日のありがとうの促し）・
    /// `pastThanksPrompt`（過去の促し）・`encouragement`（ねぎらい）
    public var lead: String
    /// 促しのとき、まだありがとうを伝えていない家事の件数。あなたへのお願いのとき、お願いされている家事の件数。ねぎらいなら`nil`
    public var promptCount: Int?
    /// ねぎらいのコメント。ねぎらいでないときと、生成を待っている間は`nil`
    public var comment: String?
    /// ねぎらいのコメントをAIが作ったか（AIのバッジを出す）。固定の文言なら`false`
    public var isGeneratedComment: Bool
    /// 下の段に出している、届いたありがとう。出していなければ`nil`
    public var receivedThanks: ReceivedThanks?

    public init(
        lead: String,
        promptCount: Int? = nil,
        comment: String? = nil,
        isGeneratedComment: Bool = false,
        receivedThanks: ReceivedThanks? = nil
    ) {
        self.lead = lead
        self.promptCount = promptCount
        self.comment = comment
        self.isGeneratedComment = isGeneratedComment
        self.receivedThanks = receivedThanks
    }

    @MainActor
    init(_ viewModel: EncouragementCommentViewModel) {
        let receivedThanks = viewModel.shownReceivedThanks.map {
            ReceivedThanks(count: $0.count, senderNames: $0.senderNames)
        }
        switch viewModel.leadMessage {
        case let .receivedRequest(request):
            self.init(lead: "receivedRequest", promptCount: request.count, receivedThanks: receivedThanks)

        case let .thanksPrompt(prompt):
            self.init(lead: "thanksPrompt", promptCount: prompt.notSentCount, receivedThanks: receivedThanks)

        case let .pastThanksPrompt(prompt):
            self.init(lead: "pastThanksPrompt", promptCount: prompt.notSentCount, receivedThanks: receivedThanks)

        case .encouragement:
            self.init(
                lead: "encouragement",
                comment: viewModel.comment?.text,
                isGeneratedComment: viewModel.comment?.source == .generated,
                receivedThanks: receivedThanks
            )
        }
    }

}
