//
//  ThanksLiveActivityPreferenceClient.swift
//  LocalPackage
//

/// ありがとうを促すLive Activityの設定と、受け取れる端末かどうかを端末に保存するClient
///
/// 受け取れるかどうかは、Notification Service Extensionでふりかえり通知を予約するときにも読むため、App Groupに置く。
/// - Note: live実装は`HometeLocalNotification`に置く
public struct ThanksLiveActivityPreferenceClient: Sendable {

    /// Live Activityを受け取る設定かを読み出す。未設定なら`true`
    public let loadIsEnabled: @Sendable () async -> Bool
    /// Live Activityを受け取る設定かを保存する
    public let saveIsEnabled: @Sendable (Bool) async -> Void
    /// この端末でLive Activityを受け取れるか（トークンを登録済み）を読み出す。未設定なら`false`
    public let loadIsReceivable: @Sendable () async -> Bool
    /// この端末でLive Activityを受け取れるかを保存する
    public let saveIsReceivable: @Sendable (Bool) async -> Void
    /// サーバーにトークンが残っているかもしれないか（書き込もうとした後、まだ消していない）を読み出す。未設定なら`false`
    /// - Note: 書き込みは待ちきれずに諦めても取り消されず、通信が戻ると届く（アプリを終了しても、Firestoreが端末に溜めて送る）。
    ///         保存できたと分かったかに関係なく、受け取らなくなったときに消すために持つ
    public let loadMayHaveStoredTokens: @Sendable () async -> Bool
    /// サーバーにトークンが残っているかもしれないかを保存する
    public let saveMayHaveStoredTokens: @Sendable (Bool) async -> Void

    public init(
        loadIsEnabled: (@Sendable () async -> Bool)? = nil,
        saveIsEnabled: (@Sendable (Bool) async -> Void)? = nil,
        loadIsReceivable: (@Sendable () async -> Bool)? = nil,
        saveIsReceivable: (@Sendable (Bool) async -> Void)? = nil,
        loadMayHaveStoredTokens: (@Sendable () async -> Bool)? = nil,
        saveMayHaveStoredTokens: (@Sendable (Bool) async -> Void)? = nil
    ) {
        self.loadIsEnabled = loadIsEnabled ?? { true }
        self.saveIsEnabled = saveIsEnabled ?? { _ in }
        self.loadIsReceivable = loadIsReceivable ?? { false }
        self.saveIsReceivable = saveIsReceivable ?? { _ in }
        self.loadMayHaveStoredTokens = loadMayHaveStoredTokens ?? { false }
        self.saveMayHaveStoredTokens = saveMayHaveStoredTokens ?? { _ in }
    }

}

public extension ThanksLiveActivityPreferenceClient {

    static let previewValue = ThanksLiveActivityPreferenceClient()

}
