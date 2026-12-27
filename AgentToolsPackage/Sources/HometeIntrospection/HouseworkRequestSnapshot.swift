//
//  HouseworkRequestSnapshot.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// 家事をお願いする人を選ぶシートの状態（ADR-0087）
public struct HouseworkRequestSnapshot: Codable, Equatable, Sendable {

    /// お願いする家事のID
    public var houseworkIds: [String]
    /// お願いする人として選べるメンバーのユーザーID（メンバー一覧の並び順）
    public var selectableMemberIds: [String]
    /// 選んでいるメンバーのユーザーID
    public var selectedMemberId: String?
    /// お願いし直すか（お願いする家事が、どれもお願い中）
    public var isReassigning: Bool
    /// お願いできるか（メンバーを選んでいる）
    public var canRequest: Bool
    public var isSaving: Bool
    /// `DomainError`の名前
    public var error: String?

    public init(
        houseworkIds: [String],
        selectableMemberIds: [String],
        selectedMemberId: String?,
        isReassigning: Bool,
        canRequest: Bool,
        isSaving: Bool = false,
        error: String? = nil
    ) {
        self.houseworkIds = houseworkIds
        self.selectableMemberIds = selectableMemberIds
        self.selectedMemberId = selectedMemberId
        self.isReassigning = isReassigning
        self.canRequest = canRequest
        self.isSaving = isSaving
        self.error = error
    }

    @MainActor
    init(_ viewModel: HouseworkRequestViewModel) {
        let state = viewModel.state
        self.init(
            houseworkIds: viewModel.items.map(\.id),
            selectableMemberIds: viewModel.selectableMembers.map(\.id),
            selectedMemberId: state.selectedMemberId,
            isReassigning: viewModel.isReassigning,
            canRequest: viewModel.canRequest,
            isSaving: state.isSaving,
            error: state.error.map(SnapshotName.error)
        )
    }

}
