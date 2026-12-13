//
//  LiveActivityTokenClient.swift
//  LocalPackage
//

/// ありがとうを促すLive Activityのトークンを、`Account/{uid}/Private/liveActivity`へ保存・削除するClient
///
/// 形はサーバー（homete_backend の ADR-0074・docs/api.md）が読む形に合わせる。
/// ルールで本人にも読み取りを開いていないため、読み返さずに書くだけにする。
/// 保存できたかで「受け取れる端末」かを決めるため、どれもサーバーに届くまで待つ（上限の時間は呼び出し側が決める）。
public struct LiveActivityTokenClient: Sendable {

    /// push-to-startのトークン（`pushToStartToken`）を保存する
    public let savePushToStartToken: @Sendable (_ accountId: String, _ token: String) async throws -> Void
    /// 開始されたLive Activityの更新用トークン（`updateToken`）を保存する
    public let saveUpdateToken: @Sendable (_ accountId: String, _ token: String) async throws -> Void
    /// 更新用トークン（`updateToken`）だけを消す。Live Activityを終了したときに使う
    public let deleteUpdateToken: @Sendable (_ accountId: String) async throws -> Void
    /// `Private/liveActivity`をドキュメントごと消す。受け取れなくなった端末・ログアウトで使う
    /// - Note: ログアウトでは`signOut()`の前に消しきる必要がある
    public let delete: @Sendable (_ accountId: String) async throws -> Void

    public init(
        savePushToStartToken: (@Sendable (_ accountId: String, _ token: String) async throws -> Void)? = nil,
        saveUpdateToken: (@Sendable (_ accountId: String, _ token: String) async throws -> Void)? = nil,
        deleteUpdateToken: (@Sendable (_ accountId: String) async throws -> Void)? = nil,
        delete: (@Sendable (_ accountId: String) async throws -> Void)? = nil
    ) {
        self.savePushToStartToken = savePushToStartToken ?? { _, _ in }
        self.saveUpdateToken = saveUpdateToken ?? { _, _ in }
        self.deleteUpdateToken = deleteUpdateToken ?? { _ in }
        self.delete = delete ?? { _ in }
    }

}

public extension LiveActivityTokenClient {

    static let previewValue = LiveActivityTokenClient()

}
