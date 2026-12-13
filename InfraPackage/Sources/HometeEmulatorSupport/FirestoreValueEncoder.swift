//
//  FirestoreValueEncoder.swift
//  InfraPackage
//

import Foundation

/// `Encodable`な値を、FirestoreのREST APIの値に変える
///
/// アプリが書き込みに使う`Firestore.Encoder`（Firebase SDK）と同じ形にする。
/// - `Date`は日時（`timestampValue`）、`Data`はバイト列（`bytesValue`）
/// - `encodeIfPresent`で`nil`のキーは書かず、`encode(nil)`はnullにする
/// - 列挙型は`RawValue`の値、辞書と構造体はマップ
public struct FirestoreValueEncoder: Sendable {

    public init() {}

    public func encode(_ value: some Encodable) throws -> FirestoreValue {
        try FirestoreEncodingBox.box(value, codingPath: []).resolved()
    }

    /// ドキュメントのフィールドとして変える。マップにならない値（数値・文字列など）はエラーにする
    public func encodeFields(_ value: some Encodable) throws -> [String: FirestoreValue] {
        guard case let .map(fields) = try encode(value) else {
            throw EncodingError.invalidValue(value, .init(
                codingPath: [],
                debugDescription: "ドキュメントのフィールドにはマップになる値を渡す"
            ))
        }
        return fields
    }

}

// MARK: - 変換の途中の値

/// 入れ子のコンテナがあとから書き足せるよう、参照型で組み立て、最後に`FirestoreValue`にする
private final class FirestoreEncodingNode {

    enum Content {

        case empty
        case value(FirestoreValue)
        case map([String: FirestoreEncodingNode])
        case array([FirestoreEncodingNode])

    }

    var content: Content = .empty

    func resolved() -> FirestoreValue {
        switch content {
        case .empty:
            // 何も書かなかった値は、空のマップにする（Firestore.Encoderと同じ）
            .map([:])

        case let .value(value):
            value

        case let .map(nodes):
            .map(nodes.mapValues { $0.resolved() })

        case let .array(nodes):
            .array(nodes.map { $0.resolved() })
        }
    }

    func child(forKey key: String) -> FirestoreEncodingNode {
        let child = FirestoreEncodingNode()
        var nodes = mapNodes
        nodes[key] = child
        content = .map(nodes)
        return child
    }

    func appendChild() -> FirestoreEncodingNode {
        let child = FirestoreEncodingNode()
        var nodes = arrayNodes
        nodes.append(child)
        content = .array(nodes)
        return child
    }

    func makeMap() {
        content = .map(mapNodes)
    }

    func makeArray() {
        content = .array(arrayNodes)
    }

    var arrayCount: Int {
        arrayNodes.count
    }

    private var mapNodes: [String: FirestoreEncodingNode] {
        if case let .map(nodes) = content { nodes } else { [:] }
    }

    private var arrayNodes: [FirestoreEncodingNode] {
        if case let .array(nodes) = content { nodes } else { [] }
    }

}

private enum FirestoreEncodingBox {

    /// プリミティブはそのまま値にし、それ以外は`encode(to:)`を呼んで組み立てる
    static func box(_ value: some Encodable, codingPath: [any CodingKey]) throws -> FirestoreEncodingNode {
        let node = FirestoreEncodingNode()
        if let primitive = try primitive(value, codingPath: codingPath) {
            node.content = .value(primitive)
        } else {
            try value.encode(to: FirestoreNodeEncoder(node: node, codingPath: codingPath))
        }
        return node
    }

    private static func primitive(_ value: some Encodable, codingPath: [any CodingKey]) throws -> FirestoreValue? {
        switch value {
        case let value as Date:
            return .timestamp(value)

        case let value as Data:
            return .bytes(value)

        case let value as Bool:
            return .boolean(value)

        case let value as String:
            return .string(value)

        case let value as Double:
            return .double(value)

        case let value as Float:
            return .double(Double(value))

        case let value as any BinaryInteger:
            guard let integer = Int64(exactly: value) else {
                throw EncodingError.invalidValue(value, .init(
                    codingPath: codingPath,
                    debugDescription: "Firestoreの整数（64ビット）に収まらない"
                ))
            }
            return .integer(integer)

        default:
            return nil
        }
    }

}

// MARK: - Encoder

private struct FirestoreNodeEncoder: Encoder {

    let node: FirestoreEncodingNode
    let codingPath: [any CodingKey]
    let userInfo: [CodingUserInfoKey: Any] = [:]

    func container<Key: CodingKey>(keyedBy _: Key.Type) -> KeyedEncodingContainer<Key> {
        node.makeMap()
        return .init(FirestoreKeyedContainer<Key>(node: node, codingPath: codingPath))
    }

    func unkeyedContainer() -> any UnkeyedEncodingContainer {
        node.makeArray()
        return FirestoreUnkeyedContainer(node: node, codingPath: codingPath)
    }

    func singleValueContainer() -> any SingleValueEncodingContainer {
        FirestoreSingleValueContainer(node: node, codingPath: codingPath)
    }

}

private struct FirestoreKeyedContainer<Key: CodingKey>: KeyedEncodingContainerProtocol {

    let node: FirestoreEncodingNode
    let codingPath: [any CodingKey]

    mutating func encodeNil(forKey key: Key) throws {
        node.child(forKey: key.stringValue).content = .value(.null)
    }

    mutating func encode(_ value: some Encodable, forKey key: Key) throws {
        let boxed = try FirestoreEncodingBox.box(value, codingPath: codingPath + [key])
        node.child(forKey: key.stringValue).content = boxed.content
    }

    mutating func nestedContainer<NestedKey: CodingKey>(
        keyedBy _: NestedKey.Type,
        forKey key: Key
    ) -> KeyedEncodingContainer<NestedKey> {
        let child = node.child(forKey: key.stringValue)
        child.makeMap()
        return .init(FirestoreKeyedContainer<NestedKey>(node: child, codingPath: codingPath + [key]))
    }

    mutating func nestedUnkeyedContainer(forKey key: Key) -> any UnkeyedEncodingContainer {
        let child = node.child(forKey: key.stringValue)
        child.makeArray()
        return FirestoreUnkeyedContainer(node: child, codingPath: codingPath + [key])
    }

    mutating func superEncoder() -> any Encoder {
        let key = SuperKey()
        return FirestoreNodeEncoder(node: node.child(forKey: key.stringValue), codingPath: codingPath + [key])
    }

    mutating func superEncoder(forKey key: Key) -> any Encoder {
        FirestoreNodeEncoder(node: node.child(forKey: key.stringValue), codingPath: codingPath + [key])
    }

}

private struct FirestoreUnkeyedContainer: UnkeyedEncodingContainer {

    let node: FirestoreEncodingNode
    let codingPath: [any CodingKey]

    var count: Int {
        node.arrayCount
    }

    mutating func encodeNil() throws {
        node.appendChild().content = .value(.null)
    }

    mutating func encode(_ value: some Encodable) throws {
        let boxed = try FirestoreEncodingBox.box(value, codingPath: codingPath + [IndexKey(intValue: count)])
        node.appendChild().content = boxed.content
    }

    mutating func nestedContainer<NestedKey: CodingKey>(
        keyedBy _: NestedKey.Type
    ) -> KeyedEncodingContainer<NestedKey> {
        let key = IndexKey(intValue: count)
        let child = node.appendChild()
        child.makeMap()
        return .init(FirestoreKeyedContainer<NestedKey>(node: child, codingPath: codingPath + [key]))
    }

    mutating func nestedUnkeyedContainer() -> any UnkeyedEncodingContainer {
        let key = IndexKey(intValue: count)
        let child = node.appendChild()
        child.makeArray()
        return FirestoreUnkeyedContainer(node: child, codingPath: codingPath + [key])
    }

    mutating func superEncoder() -> any Encoder {
        let key = IndexKey(intValue: count)
        return FirestoreNodeEncoder(node: node.appendChild(), codingPath: codingPath + [key])
    }

}

private struct FirestoreSingleValueContainer: SingleValueEncodingContainer {

    let node: FirestoreEncodingNode
    let codingPath: [any CodingKey]

    mutating func encodeNil() throws {
        node.content = .value(.null)
    }

    mutating func encode(_ value: some Encodable) throws {
        node.content = try FirestoreEncodingBox.box(value, codingPath: codingPath).content
    }

}

private struct IndexKey: CodingKey {

    let stringValue: String
    let intValue: Int?

    init(intValue: Int) {
        stringValue = "Index \(intValue)"
        self.intValue = intValue
    }

    init?(stringValue _: String) {
        nil
    }

}

/// `superEncoder()`が書くキー（Swiftの標準と同じ`super`）
private struct SuperKey: CodingKey {

    let stringValue = "super"
    let intValue: Int? = nil

    init() {}

    init?(stringValue _: String) {
        nil
    }

    init?(intValue _: Int) {
        nil
    }

}
