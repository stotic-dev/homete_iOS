//
//  CohabitantMemberList.swift
//  homete
//
//  Created by 佐藤汰一 on 2026/01/04.
//

public struct CohabitantMemberList: Sendable, Equatable {

    private var _value: Set<CohabitantMember>
    public private(set) var ownId: String

    public var value: [CohabitantMember] {
        guard let own = _value.first(where: { $0.id == ownId }) else { return [] }
        return [own] + others
    }

    /// 自分以外のメンバー一覧（ユーザーID昇順）
    public var others: [CohabitantMember] {
        _value
            .filter { $0.id != ownId }
            .sorted { $0.id < $1.id }
    }

    public init(value: Set<CohabitantMember>, ownId: String) {
        _value = value
        self.ownId = ownId
    }

    /// メンバーを足す。同じユーザーIDのメンバーがいれば、名前・プロフィール画像を取り直したものに差し替える
    public mutating func insert(_ element: CohabitantMember) {
        _value = _value.filter { $0.id != element.id }
        _value.insert(element)
    }

    /// 自分のユーザーIDを設定する
    /// - Note: 生成時点ではログイン中のユーザーが決まっていないため、購読を開始する時点で設定する
    public mutating func update(ownId: String) {
        self.ownId = ownId
    }

    /// 与えられたユーザーID配列の中から、まだvalueに存在しないユーザーIDのみを返します。
    /// - Parameter userIds: 追加するユーザーIDの候補の配列
    /// - Returns: 追加が必要なユーザーIDの配列
    public func missingMemberIds(from userIds: Set<String>) -> Set<String> {
        let existingIds = _value.map(\.id)
        return userIds.filter { !existingIds.contains($0) }
    }

    /// 現在の家族グループの中から指定のユーザーIDの名前を取得する
    /// - Parameter id: ユーザーID
    /// - Returns: ユーザー名
    public func userName(_ id: String) -> String? {
        member(id)?.userName
    }

    /// 現在の家族グループの中から指定のユーザーIDのメンバーを取得する
    /// - Parameter id: ユーザーID
    /// - Returns: メンバー。グループを抜けたなどで見つからなければ`nil`
    public func member(_ id: String) -> CohabitantMember? {
        _value.first { $0.id == id }
    }

}
