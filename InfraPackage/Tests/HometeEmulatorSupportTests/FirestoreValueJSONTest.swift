//
//  FirestoreValueJSONTest.swift
//  InfraPackage
//

import Foundation
import HometeEmulatorSupport
import Testing

/// FirestoreのREST APIのJSONとの変換
struct FirestoreValueJSONTest {

    @Test("REST APIの形のJSONになる（整数は文字列、日時はRFC 3339）")
    func encodesToRESTJSON() throws {
        // Arrange

        let value = FirestoreValue.map([
            "null": .null,
            "boolean": .boolean(true),
            "integer": .integer(9_007_199_254_740_993),
            "double": .double(0.5),
            "timestamp": .timestamp(Date(timeIntervalSince1970: 1_767_236_400)),
            "string": .string("洗濯"),
            "bytes": .bytes(Data([0x01, 0x02])),
            "array": .array([.string("a")]),
            "emptyArray": .array([]),
            "emptyMap": .map([:]),
        ])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]

        // Act

        let actual = try #require(String(bytes: encoder.encode(value), encoding: .utf8))

        // Assert

        let expected = #"{"mapValue":{"fields":{"#
            + #""array":{"arrayValue":{"values":[{"stringValue":"a"}]}},"#
            + #""boolean":{"booleanValue":true},"#
            + #""bytes":{"bytesValue":"AQI="},"#
            + #""double":{"doubleValue":0.5},"#
            + #""emptyArray":{"arrayValue":{"values":[]}},"#
            + #""emptyMap":{"mapValue":{"fields":{}}},"#
            + #""integer":{"integerValue":"9007199254740993"},"#
            + #""null":{"nullValue":null},"#
            + #""string":{"stringValue":"洗濯"},"#
            + #""timestamp":{"timestampValue":"2026-01-01T03:00:00.000Z"}"#
            + #"}}}"#
        #expect(actual == expected)
    }

    @Test("REST APIが返すJSONを読める（空の配列・マップはキーが省かれる。日時は小数部のある形・無い形のどちらも読める）")
    func decodesRESTJSON() throws {
        // Arrange

        let json = #"{"mapValue":{"fields":{"#
            + #""array":{"arrayValue":{}},"#
            + #""boolean":{"booleanValue":false},"#
            + #""integer":{"integerValue":"-3"},"#
            + #""null":{"nullValue":null},"#
            + #""map":{"mapValue":{}},"#
            + #""withFraction":{"timestampValue":"2026-01-01T03:00:00.500Z"},"#
            + #""withoutFraction":{"timestampValue":"2026-01-01T03:00:00Z"}"#
            + #"}}}"#

        // Act

        let actual = try JSONDecoder().decode(FirestoreValue.self, from: Data(json.utf8))

        // Assert

        let expected = FirestoreValue.map([
            "array": .array([]),
            "boolean": .boolean(false),
            "integer": .integer(-3),
            "null": .null,
            "map": .map([:]),
            "withFraction": .timestamp(Date(timeIntervalSince1970: 1_767_236_400.5)),
            "withoutFraction": .timestamp(Date(timeIntervalSince1970: 1_767_236_400)),
        ])
        #expect(actual == expected)
    }

}
