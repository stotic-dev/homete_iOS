//
//  ThanksReminderProgress.swift
//  LocalPackage
//

/// ありがとうを促すLive Activityで、プログレスリングに出す進み具合
///
/// どちらの数も、その時点の家事のデータだけで決める。サーバー（homete_backend）も同じ定義で入れるため、変えるときはそろえる（doc/adr/0073）。
public struct ThanksReminderProgress: Codable, Hashable, Sendable {

    /// 分母。今日の完了済みの家事のうち、担当者に自分以外が含まれるものの数（すでにありがとうを送った分も含む）
    public let totalCount: Int
    /// そのうち、まだ自分がありがとうを送っていない家事の数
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
