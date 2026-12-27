//
//  HouseworkAddHelperSnapshot.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// 手伝った人を足すシートの状態
public struct HouseworkAddHelperSnapshot: Codable, Equatable, Sendable {

    public var houseworkId: String
    public var title: String
    /// 担当者として選べるメンバー（メンバー一覧の並び順）。名前とプロフィール画像を並べて出す
    public var selectableMembers: [MemberSnapshot]
    /// もともとの担当者。選択を外せない
    public var lockedMemberIds: [String]
    /// 選んでいる担当者と、ポイントの割合
    public var executors: [HouseworkCompleteSnapshot.Executor]
    /// 担当者に配り直す、家事の合計ポイント
    public var totalPoint: Int
    /// 保存できるか（配分が確定でき、もともとの担当者から変わっている）
    public var canSave: Bool
    public var isSaving: Bool
    /// `DomainError`の名前
    public var error: String?

    public init(
        houseworkId: String,
        title: String,
        selectableMembers: [MemberSnapshot],
        lockedMemberIds: [String],
        executors: [HouseworkCompleteSnapshot.Executor],
        totalPoint: Int,
        canSave: Bool,
        isSaving: Bool = false,
        error: String? = nil
    ) {
        self.houseworkId = houseworkId
        self.title = title
        self.selectableMembers = selectableMembers
        self.lockedMemberIds = lockedMemberIds
        self.executors = executors
        self.totalPoint = totalPoint
        self.canSave = canSave
        self.isSaving = isSaving
        self.error = error
    }

    @MainActor
    init(_ viewModel: HouseworkAddHelperViewModel) {
        let state = viewModel.state
        self.init(
            houseworkId: viewModel.item.id,
            title: viewModel.item.title,
            selectableMembers: viewModel.selectableMembers.map(MemberSnapshot.init),
            lockedMemberIds: state.allocation.lockedIds,
            executors: state.allocation.entries.map { .init(userId: $0.userId, percentage: $0.percentage) },
            totalPoint: state.allocation.totalPoint,
            canSave: viewModel.canSave,
            isSaving: state.isSaving,
            error: state.error.map(SnapshotName.error)
        )
    }

}
