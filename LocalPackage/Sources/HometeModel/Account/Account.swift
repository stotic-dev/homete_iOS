//
//  Account.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/08/03.
//

/// - Note: FCMトークンはここに持たない。同じグループのメンバーがAccountを読めるため、
///         本人だけが読める`Account/{uid}/Private/fcm`へ分けている（#241）
public struct Account: Equatable, Codable, Sendable {

    public let id: String
    public let userName: String
    public let cohabitantId: String?
    /// プレミアムプランに加入しているか
    /// - Note: RevenueCatのWebhookを受けたCloud Functionsだけが書き、アプリからは書かない（Firestoreルールで拒否される）。
    ///         家事データの保持期間をサーバー側で判定するための値で、機能の解放判定にはクライアントのエンタイトルメントを使う。
    public let isPremium: Bool
    /// プロフィール画像の保存先（Firebase Storageのパス）。未登録なら`nil`
    /// - Note: 画像を変えるたびに新しい保存先へ上げ、ここを書き換える（`ProfileImage`）
    public let profileImageStoragePath: String?

    public init(
        id: String,
        userName: String,
        cohabitantId: String?,
        isPremium: Bool = false,
        profileImageStoragePath: String? = nil
    ) {
        self.id = id
        self.userName = userName
        self.cohabitantId = cohabitantId
        self.isPremium = isPremium
        self.profileImageStoragePath = profileImageStoragePath
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        userName = try container.decode(String.self, forKey: .userName)
        cohabitantId = try container.decodeIfPresent(String.self, forKey: .cohabitantId)
        // isPremium 導入前に作成されたドキュメントにはフィールドが存在しないため、無い場合は無料プラン扱いにする
        isPremium = try container.decodeIfPresent(Bool.self, forKey: .isPremium) ?? false
        // プロフィール画像の導入前のドキュメントにはフィールドが無い。空文字も未登録として扱う
        profileImageStoragePath = try container.decodeIfPresent(String.self, forKey: .profileImageStoragePath)
            .flatMap { $0.isEmpty ? nil : $0 }
    }

    /// ユーザー名だけを差し替えたアカウント
    public func replacingUserName(_ userName: String) -> Self {
        .init(
            id: id,
            userName: userName,
            cohabitantId: cohabitantId,
            isPremium: isPremium,
            profileImageStoragePath: profileImageStoragePath
        )
    }

    /// プロフィール画像の保存先だけを差し替えたアカウント
    public func replacingProfileImageStoragePath(_ storagePath: String?) -> Self {
        .init(
            id: id,
            userName: userName,
            cohabitantId: cohabitantId,
            isPremium: isPremium,
            profileImageStoragePath: storagePath
        )
    }

}
