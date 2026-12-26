//
//  CohabitantRegistrationMessageSender.swift
//  LocalPackage
//

/// P2Pセッションへメッセージを送る口
/// - Note: セッションは画面ごとに張るため、張ったセッションごとにStoreへ注入する。
///         実装は`P2PRegistrationMessageSender`（`P2PSessionClient`で張ったセッションで送る）
@MainActor
public protocol CohabitantRegistrationMessageSender {

    /// メッセージを送信する
    /// - Note: 送信に失敗した場合はエラーを投げる。呼び出し側は`CohabitantRegistrationEvent.sendFailed`として扱う
    func send(_ message: CohabitantRegistrationMessage, to peers: Set<CohabitantRegistrationPeerID>) throws

}
