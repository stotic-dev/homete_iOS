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
