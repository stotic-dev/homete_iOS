//
//  HouseworkExecutorShare.swift
//  LocalPackage
//

/// 家事の担当者と、その人に配分する割合（ポイントを含まない）
///
/// 家事を完了にするとき・手伝った人を足すときに、バックエンドの関数へ送る担当者。
/// ポイントへの換算（頑張り度の上乗せと最大剰余方式の配り方）はサーバーが行い、決めた`HouseworkExecutor`を返す。
/// 画面が見込みとして出すポイント（`HouseworkExecutorAllocation.points`）は、保存には使わない。
public struct HouseworkExecutorShare: Equatable, Hashable, Sendable {

    /// 担当者のユーザーID
    public let userId: String
    /// 配分する割合。担当者全員の合計が100
    public let percentage: Int

    public init(userId: String, percentage: Int) {
        self.userId = userId
        self.percentage = percentage
    }

}

extension HouseworkExecutorShare {

    /// 割合を、配るポイントに換算する（`percentages`と同じ順）
    ///
    /// サーバーと同じ最大剰余方式で換算する（homete_backendの`docs/api.md`の`HouseworkExecutor`）。全員分を切り捨ててから、
    /// 余ったポイントを小数部分が大きい人から順に1ptずつ配る。小数部分が同じなら、並びが早い人を優先する。
    /// 割合の合計が100でないときも、合計に対する比で配り、ポイントの合計を`totalPoint`と一致させる。
    static func points(percentages: [Int], totalPoint: Int) -> [Int] {
        let totalPercentage = percentages.reduce(0, +)
        guard totalPercentage > 0 else { return percentages.map { _ in 0 } }

        let products = percentages.map { totalPoint * $0 }
        var points = products.map { $0 / totalPercentage }
        let leftover = totalPoint - points.reduce(0, +)
        let priority = products.indices.sorted { lhs, rhs in
            let lhsRemainder = products[lhs] % totalPercentage
            let rhsRemainder = products[rhs] % totalPercentage
            return lhsRemainder == rhsRemainder ? lhs < rhs : lhsRemainder > rhsRemainder
        }
        for index in priority.prefix(leftover) {
            points[index] += 1
        }
        return points
    }

}
