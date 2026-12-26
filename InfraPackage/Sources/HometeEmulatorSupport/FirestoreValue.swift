//
//  FirestoreValue.swift
//  InfraPackage
//

import Foundation

/// FirestoreのREST APIの値（`Value`）
///
/// JSONにするときはREST APIの形（`{"integerValue": "1"}`など）になる。
public indirect enum FirestoreValue: Equatable, Sendable {

    case null
    case boolean(Bool)
    case integer(Int64)
    case double(Double)
    case timestamp(Date)
    case string(String)
    case bytes(Data)
    case array([FirestoreValue])
    case map([String: FirestoreValue])

}

// MARK: - REST APIのJSON

extension FirestoreValue: Codable {

    fileprivate enum CodingKeys: String, CodingKey {

        case nullValue
        case booleanValue
        case integerValue
        case doubleValue
        case timestampValue
        case stringValue
        case bytesValue
        case arrayValue
        case mapValue

    }

    fileprivate struct ArrayValue: Codable {

        /// REST APIは空の配列のとき`values`を省く
        let values: [FirestoreValue]? // swiftlint:disable:this discouraged_optional_collection

    }

    fileprivate struct MapValue: Codable {

        /// REST APIは空のマップのとき`fields`を省く
        let fields: [String: FirestoreValue]? // swiftlint:disable:this discouraged_optional_collection

    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .null:
            try container.encodeNil(forKey: .nullValue)

        case let .boolean(value):
            try container.encode(value, forKey: .booleanValue)

        case let .integer(value):
            // REST APIは64ビットの整数を文字列で受け取る
            try container.encode(String(value), forKey: .integerValue)

        case let .double(value):
            try container.encode(value, forKey: .doubleValue)

        case let .timestamp(value):
            try container.encode(FirestoreTimestampFormat.string(from: value), forKey: .timestampValue)

        case let .string(value):
            try container.encode(value, forKey: .stringValue)

        case let .bytes(value):
            try container.encode(value.base64EncodedString(), forKey: .bytesValue)

        case let .array(values):
            try container.encode(ArrayValue(values: values), forKey: .arrayValue)

        case let .map(fields):
            try container.encode(MapValue(fields: fields), forKey: .mapValue)
        }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let value = try Self.decodeScalar(from: container) ?? Self.decodeComposite(from: container) {
            self = value
        } else {
            throw DecodingError.dataCorrupted(.init(
                codingPath: decoder.codingPath,
                debugDescription: "Firestoreの値の種類が分からない"
            ))
        }
    }

}

private extension FirestoreValue {

    static func decodeScalar(from container: KeyedDecodingContainer<CodingKeys>) throws -> Self? {
        if container.contains(.nullValue) {
            return .null
        }
        if let value = try container.decodeIfPresent(Bool.self, forKey: .booleanValue) {
            return .boolean(value)
        }
        if let value = try container.decodeIfPresent(String.self, forKey: .integerValue) {
            guard let integer = Int64(value) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .integerValue,
                    in: container,
                    debugDescription: "整数ではない: \(value)"
                )
            }
            return .integer(integer)
        }
        if let value = try container.decodeIfPresent(Double.self, forKey: .doubleValue) {
            return .double(value)
        }
        if let value = try container.decodeIfPresent(String.self, forKey: .stringValue) {
            return .string(value)
        }
        return nil
    }

    static func decodeComposite(from container: KeyedDecodingContainer<CodingKeys>) throws -> Self? {
        if let value = try container.decodeIfPresent(String.self, forKey: .timestampValue) {
            guard let date = FirestoreTimestampFormat.date(from: value) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .timestampValue,
                    in: container,
                    debugDescription: "日時ではない: \(value)"
                )
            }
            return .timestamp(date)
        }
        if let value = try container.decodeIfPresent(String.self, forKey: .bytesValue) {
            guard let data = Data(base64Encoded: value) else {
                throw DecodingError.dataCorruptedError(
                    forKey: .bytesValue,
                    in: container,
                    debugDescription: "Base64ではない"
                )
            }
            return .bytes(data)
        }
        if let value = try container.decodeIfPresent(ArrayValue.self, forKey: .arrayValue) {
            return .array(value.values ?? [])
        }
        if let value = try container.decodeIfPresent(MapValue.self, forKey: .mapValue) {
            return .map(value.fields ?? [:])
        }
        return nil
    }

}

/// REST APIの日時（RFC 3339、UTC）
enum FirestoreTimestampFormat {

    static func string(from date: Date) -> String {
        withFractionalSeconds().string(from: date)
    }

    /// エミュレーターは小数部の無い形と、ある形の両方を返す
    static func date(from string: String) -> Date? {
        withFractionalSeconds().date(from: string) ?? withoutFractionalSeconds().date(from: string)
    }

    /// ISO8601DateFormatterはSendableではないため、使うたびに作る
    private static func withFractionalSeconds() -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }

    private static func withoutFractionalSeconds() -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }

}
