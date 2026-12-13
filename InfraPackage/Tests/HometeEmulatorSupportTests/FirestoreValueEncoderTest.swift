//
//  FirestoreValueEncoderTest.swift
//  InfraPackage
//

import Foundation
import HometeEmulatorSupport
import Testing

/// Codable → Firestoreの値の変換。アプリが書き込みに使う`Firestore.Encoder`と同じ形になること
struct FirestoreValueEncoderTest {

    private let encoder = FirestoreValueEncoder()

    @Test("構造体は、プリミティブ・日時・バイト列・入れ子・配列・辞書をそれぞれFirestoreの値にしたマップになる")
    func encodesStructToMap() throws {
        // Arrange

        let date = Date(timeIntervalSince1970: 1_767_236_400)
        let value = Sample(
            text: "洗濯",
            count: 10,
            ratio: 0.5,
            isDone: true,
            kind: .weekly,
            at: date,
            raw: Data([0x01, 0x02]),
            nested: .init(name: "はなこ"),
            tags: ["a", "b"],
            scores: ["own": 1],
            optionalPresent: "あり",
            optionalAbsent: nil
        )

        // Act

        let actual = try encoder.encode(value)

        // Assert

        let expected = FirestoreValue.map([
            "text": .string("洗濯"),
            "count": .integer(10),
            "ratio": .double(0.5),
            "isDone": .boolean(true),
            "kind": .string("weekly"),
            "at": .timestamp(date),
            "raw": .bytes(Data([0x01, 0x02])),
            "nested": .map(["name": .string("はなこ")]),
            "tags": .array([.string("a"), .string("b")]),
            "scores": .map(["own": .integer(1)]),
            "optionalPresent": .string("あり"),
        ])
        #expect(actual == expected)
    }

    @Test("encodeIfPresentでnilのキーは書かず、encodeでnilを書いたキーはnullになる")
    func encodesNilAsAbsentOrNull() throws {
        // Arrange

        let value = ExplicitNil(absent: nil, null: nil)

        // Act

        let actual = try encoder.encode(value)

        // Assert

        #expect(actual == .map(["null": .null]))
    }

    @Test("空の配列・空の辞書・何も書かない構造体は、空の配列・空のマップになる")
    func encodesEmptyValues() throws {
        // Arrange

        let value = EmptyCollections(list: [], dictionary: [:], empty: .init())

        // Act

        let actual = try encoder.encode(value)

        // Assert

        #expect(actual == .map(["list": .array([]), "dictionary": .map([:]), "empty": .map([:])]))
    }

    @Test("ドキュメントのフィールドにするとき、マップにならない値はエラーになる")
    func encodeFieldsRejectsNonMap() {
        #expect(throws: EncodingError.self) {
            try encoder.encodeFields("文字列")
        }
    }

    @Test("64ビットに収まらない整数はエラーになる")
    func rejectsOverflowingInteger() {
        #expect(throws: EncodingError.self) {
            try encoder.encode(UInt64.max)
        }
    }

}

private struct Sample: Encodable {

    enum Kind: String, Encodable {

        case weekly

    }

    struct Nested: Encodable {

        let name: String

    }

    let text: String
    let count: Int
    let ratio: Double
    let isDone: Bool
    let kind: Kind
    let at: Date
    let raw: Data
    let nested: Nested
    let tags: [String]
    let scores: [String: Int]
    let optionalPresent: String?
    let optionalAbsent: String?

}

private struct ExplicitNil: Encodable {

    let absent: String?
    let null: String?

    enum CodingKeys: CodingKey {

        case absent
        case null

    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(absent, forKey: .absent)
        try container.encode(null, forKey: .null)
    }

}

private struct EmptyCollections: Encodable {

    struct Empty: Encodable {

        func encode(to _: any Encoder) throws {}

    }

    let list: [String]
    let dictionary: [String: Int]
    let empty: Empty

}
