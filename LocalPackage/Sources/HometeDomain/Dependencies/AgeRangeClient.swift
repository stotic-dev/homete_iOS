//
//  AgeRangeClient.swift
//  LocalPackage
//

/// OS・ストアから利用者の年齢区分を受け取るClient（Declared Age Range）
/// - Note: 判定・リクエストに失敗したときは、求めない側（`false`・何もしない）に倒す
public struct AgeRangeClient: Sendable {

    /// 年齢に応じた機能の対象の利用者かどうか（`AgeRangeService.isEligibleForAgeFeatures`）
    public let isEligibleForAgeFeatures: @Sendable () async -> Bool
    /// 利用者の地域の法令が、年齢区分の共有を求めているかどうか
    /// （`AgeRangeService.requiredRegulatoryFeatures`に`.declaredAgeRangeRequired`が含まれるか）
    /// - Note: 判定のAPIが無いOSの版（iOS 26.2〜26.3）では、求めているとみなして`true`を返す。
    ///         その版では`isEligibleForAgeFeatures`だけで決めるため
    public let isDeclaredAgeRangeRequired: @Sendable () async -> Bool
    /// 年齢区分の共有を求める。区切りの年齢を小さい順に1〜3個渡す
    /// - Note: 返ってきた年齢区分は使い道が無いため、受け取らない
    public let requestAgeRange: @Sendable (_ ageGates: [Int]) async -> Void

    public init(
        isEligibleForAgeFeatures: @Sendable @escaping () async -> Bool = { false },
        isDeclaredAgeRangeRequired: @Sendable @escaping () async -> Bool = { false },
        requestAgeRange: @Sendable @escaping (_ ageGates: [Int]) async -> Void = { _ in }
    ) {
        self.isEligibleForAgeFeatures = isEligibleForAgeFeatures
        self.isDeclaredAgeRangeRequired = isDeclaredAgeRangeRequired
        self.requestAgeRange = requestAgeRange
    }

}

public extension AgeRangeClient {

    static let previewValue: AgeRangeClient = .init()

}
