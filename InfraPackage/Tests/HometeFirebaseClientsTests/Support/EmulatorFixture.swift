//
//  EmulatorFixture.swift
//  InfraPackage
//

import Foundation

/// テストで使う日時
///
/// Firestoreのタイムスタンプはマイクロ秒までなので、読み戻して比べる値は秒の単位で決めておく
enum EmulatorFixture {

    /// 2026-01-01 03:00:00 UTC
    static let now = Date(timeIntervalSince1970: 1_767_236_400)

    /// 家事の日付（`indexedDate`）。購読はこのMacのタイムゾーン（`.autoupdatingCurrent`）で日付を区切るので、それに合わせる
    static let today = Calendar.autoupdatingCurrent.startOfDay(for: now)

    /// `today`から`offset`日ずらした日付
    static func day(_ offset: Int) -> Date {
        Calendar.autoupdatingCurrent.date(byAdding: .day, value: offset, to: today) ?? today
    }

}
