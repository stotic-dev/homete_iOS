//
//  LocalizedStringResource+Linux.swift
//  HometeModel
//

#if !canImport(Darwin)
import Foundation

// LinuxのFoundationには`LocalizedStringResource`・`String.LocalizationValue`・`#bundle`マクロが無い。
// CLI・行動テストをLinuxでビルドするための最小限の代わりで、訳は引かずにキー（日本語の文言）をそのまま返す（doc/adr/0080）。
// Appleのプラットフォームでは`LocalizedStringResource+Localized.swift`の本物を使う

public extension String {

    typealias LocalizationValue = StringLocalizationValue

}

/// `String.LocalizationValue`の代わり。文言のキーを持つ
/// - Note: SwiftLintの`nesting`に掛からないよう、`String`の中ではなく外に置いて`String.LocalizationValue`から指す
public struct StringLocalizationValue: Equatable, Hashable, Sendable, ExpressibleByStringInterpolation {

    public typealias StringInterpolation = LocalizationValueInterpolation

    public let key: String

    public init(_ key: String) {
        self.key = key
    }

    public init(stringLiteral value: String) {
        key = value
    }

    public init(stringInterpolation: StringInterpolation) {
        key = stringInterpolation.text
    }

}

/// `String.LocalizationValue`の補間。補間した値は文字列にしてつなげる
public struct LocalizationValueInterpolation: StringInterpolationProtocol {

    fileprivate var text = ""

    public init(literalCapacity: Int, interpolationCount _: Int) {
        text.reserveCapacity(literalCapacity)
    }

    public mutating func appendLiteral(_ literal: String) {
        text += literal
    }

    public mutating func appendInterpolation(_ value: some Any) {
        text += "\(value)"
    }

}

/// 訳を引く前の文言。Linuxではキーだけを持つ
public struct LocalizedStringResource: Equatable, Hashable, Sendable, ExpressibleByStringInterpolation {

    public let key: String

    public init(_ keyAndValue: String.LocalizationValue, bundle _: Bundle? = nil, comment _: StaticString? = nil) {
        key = keyAndValue.key
    }

    public init(stringLiteral value: String) {
        key = value
    }

    public init(stringInterpolation: String.LocalizationValue.StringInterpolation) {
        key = String.LocalizationValue(stringInterpolation: stringInterpolation).key
    }

}

public extension LocalizedStringResource {

    /// Appleのプラットフォームの`localized(_:comment:bundle:)`と同じ呼び方にそろえる。`bundle`は使わない
    static func localized(
        _ keyAndValue: String.LocalizationValue,
        comment: StaticString? = nil,
        bundle: Bundle? = nil
    ) -> Self {
        .init(keyAndValue, bundle: bundle, comment: comment)
    }

    /// 訳は引かず、キー（日本語の文言）を返す
    func resolved(locale _: Locale? = nil) -> String {
        key
    }

}
#endif
