//
//  CohabitantRegistrationPeerID.swift
//  LocalPackage
//

/// P2P登録で通信相手を識別するID
/// - Note: `MCPeerID`の`displayName`（`ユーザー名_UUID`）をそのまま値に持つ。
///         `MCPeerID`は`Sendable`でないため、状態遷移をドメイン層で扱えるよう値型に写している。
///         リーダー選出は`displayName`の辞書順で行うため`Comparable`にしている
public struct CohabitantRegistrationPeerID: Hashable, Comparable, Sendable {

    public let displayName: String

    /// 一覧に表示するユーザー名（`displayName`からUUIDを除いた部分）
    public var userName: String {
        displayName.split(separator: "_", maxSplits: 1).first.map(String.init) ?? displayName
    }

    public init(displayName: String) {
        self.displayName = displayName
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.displayName < rhs.displayName
    }

}

// MARK: - 自分のIDを作る

public extension CohabitantRegistrationPeerID {

    /// `MCPeerID`の`displayName`の上限（UTF-8のバイト数）
    ///
    /// 超えた値で`MCPeerID`を作ると`NSInvalidArgumentException`で落ち、Swiftの`do/catch`では捕まえられない（#591）。
    static let maxDisplayNameByteCount = 63

    /// 自分のIDを作る
    ///
    /// 形式は旧バージョンのアプリと同じ`ユーザー名_一意な値`にする。相手の一覧には`_`より前がユーザー名として出るため、
    /// 旧バージョンのアプリにも名前が出る。`displayName`が`maxDisplayNameByteCount`に収まらないときは、
    /// ユーザー名を文字（書記素）の境目で切り詰め、末尾に「…」を付ける。一意な値は切り詰めない。
    /// - Parameters:
    ///   - userName: 自分のユーザー名（ニックネーム）
    ///   - uniqueId: 端末ごとに一意な値（`UUID().uuidString`）。`_`を含まないこと
    static func make(userName: String, uniqueId: String) -> Self {
        .init(displayName: "\(truncatedUserName(userName, uniqueId: uniqueId))\(separator)\(uniqueId)")
    }

    /// このIDが、指定したユーザー名で作ったIDかどうか
    ///
    /// 保存しておいたIDを使い回せるかの判定に使う。ユーザー名を変えていたら作り直す。
    /// 一意な値（最後の`_`より後ろ）を取り出し、同じ一意な値で作り直したIDと一致するかで比べる。
    /// - Note: 修正前のアプリが保存したID（切り詰めの無い`ユーザー名_UUID`）も、同じユーザー名ならそのまま使える
    func isMade(byUserName userName: String) -> Bool {
        guard let separatorIndex = displayName.lastIndex(of: Self.separator) else { return false }

        let uniqueId = String(displayName[displayName.index(after: separatorIndex)...])
        return self == Self.make(userName: userName, uniqueId: uniqueId)
    }

}

private extension CohabitantRegistrationPeerID {

    /// ユーザー名と一意な値の区切り
    static let separator: Character = "_"

    /// ユーザー名を切り詰めたことを示す記号
    static let truncationMark = "…"

    /// `displayName`が上限に収まるよう切り詰めたユーザー名
    static func truncatedUserName(_ userName: String, uniqueId: String) -> String {
        let budget = maxDisplayNameByteCount - String(separator).utf8.count - uniqueId.utf8.count
        guard userName.utf8.count > budget else { return userName }

        let nameBudget = budget - truncationMark.utf8.count
        var truncated = ""
        var byteCount = 0
        for character in userName {
            let characterByteCount = String(character).utf8.count
            guard byteCount + characterByteCount <= nameBudget else { break }

            truncated.append(character)
            byteCount += characterByteCount
        }
        return truncated + truncationMark
    }

}
