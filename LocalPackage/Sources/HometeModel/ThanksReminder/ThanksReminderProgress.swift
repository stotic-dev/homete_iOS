//
//  ThanksReminderProgress.swift
//  LocalPackage
//

/// ありがとうを促すLive Activityで、プログレスリングに出す進み具合
///
/// 分母は、Live Activityを表示し始めたときにありがとうを伝えていなかった、同居人が完了した今日の家事の数。
/// 表示中に同居人が家事を追加で完了したら分母が増え、ありがとうを伝えると残りが減る（doc/adr/0073）。
public struct ThanksReminderProgress: Codable, Hashable, Sendable {

    /// 分母（ありがとうを伝える対象になった家事の数）
    public let totalCount: Int
    /// まだありがとうを伝えていない家事の数
    public let remainingCount: Int

    public init(totalCount: Int, remainingCount: Int) {
        self.totalCount = totalCount
        self.remainingCount = remainingCount
    }

    /// 画面に出す残りの数。分母を超えたり負になったりした値は、分母の範囲に収める
    public var displayRemainingCount: Int {
        min(max(remainingCount, 0), max(totalCount, 0))
    }

    /// プログレスリングの進み具合（0〜1）。伝え終えた割合
    /// - Note: 分母が0なら伝える家事が無いので、伝え終えたものとして1にする
    public var fraction: Double {
        guard totalCount > 0 else { return 1 }
        return Double(totalCount - displayRemainingCount) / Double(totalCount)
    }

    /// すべての家事にありがとうを伝え終えたか
    public var isCompleted: Bool {
        displayRemainingCount == 0
    }

}
