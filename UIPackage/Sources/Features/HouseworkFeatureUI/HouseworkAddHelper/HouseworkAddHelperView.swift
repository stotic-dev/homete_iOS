//
//  HouseworkAddHelperView.swift
//  LocalPackage
//

import HometeModel
import HometeResources
import HometeUI
import SwiftUI

/// 完了した家事に手伝った人を追加するハーフモーダルの中身
/// - Note: 保存は`HouseworkAddHelperSheet`が受け持つ。`NavigationStack`の中に置かれる前提でツールバーの項目を並べる
public struct HouseworkAddHelperView<ProfileIconContent: View>: View {

    /// 担当者として選べるメンバー（メンバー一覧の並び順。自分が先頭）
    let selectableMembers: [CohabitantMember]
    @Binding var allocation: HouseworkExecutorAllocation
    @Binding var isExpandedAllocation: Bool
    /// 保存できるか（配分が確定でき、保存済みの担当者から変わっている）
    let canSave: Bool
    /// メンバーのプロフィール画像。保存先から読み込むため、ロジックを持つ側（`HouseworkFeature`）が渡す
    let profileIcon: (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent
    let onTapClose: () -> Void
    let onTapSave: () -> Void

    public init(
        selectableMembers: [CohabitantMember],
        allocation: Binding<HouseworkExecutorAllocation>,
        isExpandedAllocation: Binding<Bool>,
        canSave: Bool,
        @ViewBuilder profileIcon: @escaping (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent,
        onTapClose: @escaping () -> Void,
        onTapSave: @escaping () -> Void
    ) {
        self.selectableMembers = selectableMembers
        _allocation = allocation
        _isExpandedAllocation = isExpandedAllocation
        self.canSave = canSave
        self.profileIcon = profileIcon
        self.onTapClose = onTapClose
        self.onTapSave = onTapSave
    }

    public var body: some View {
        ContentFittingSheetScrollView {
            executorSection()
                .padding(.horizontal, .space16)
                .padding(.vertical, .space24)
        }
        .navigationTitle(.localized("手伝った人を追加"))
        .inlineNavigationBarTitleDisplayMode()
        .leadingToolbarItem {
            NavigationBarButton(label: .close) {
                onTapClose()
            }
        }
        .trailingToolbarItem {
            saveButton()
        }
    }

}

// MARK: - UI定義

private extension HouseworkAddHelperView {

    func executorSection() -> some View {
        HouseworkExecutorSectionContent(
            selectableMembers: selectableMembers,
            caption: .localized("手伝ってくれた人を選ぶと、この家事のポイントを分け合えます。もともとの担当者は外せません。"),
            allocation: $allocation,
            isExpandedAllocation: $isExpandedAllocation,
            profileIcon: profileIcon
        )
    }

    func saveButton() -> some View {
        NavigationBarPrimaryActionButton(systemImage: "checkmark") {
            onTapSave()
        }
        .foregroundStyle(.textOnAccent)
        .disabled(!canSave)
    }

}

#if DEBUG
#Preview("HouseworkAddHelperView_担当者が1人") {
    let item = HouseworkBoardItem.makeForPreview(
        title: "洗濯",
        point: 10,
        state: .completed,
        executorId: "own"
    )
    let members = CohabitantMemberList(
        value: [.init(id: "own", userName: "たいち"), .init(id: "partner", userName: "はなこ")],
        ownId: "own"
    )
    NavigationStack {
        HouseworkAddHelperView(
            selectableMembers: members.value,
            allocation: .constant(.forAddingExecutors(
                memberIds: members.value.map(\.id),
                executors: item.executors,
                earnedPoint: item.earnedPoint
            )),
            isExpandedAllocation: .constant(false),
            canSave: false,
            profileIcon: ProfileIcon.preview,
            onTapClose: {},
            onTapSave: {}
        )
    }
}

#Preview("HouseworkAddHelperView_配分の調整を開いた状態") {
    let item = HouseworkBoardItem.makeForPreview(
        title: "洗濯",
        point: 10,
        state: .completed,
        executors: [
            .init(userId: "own", percentage: 50, point: 5),
            .init(userId: "partner", percentage: 50, point: 5),
        ]
    )
    // メンバー一覧の並び順（自分が先頭）は`CohabitantMemberList`が決める
    let members = CohabitantMemberList(
        value: [
            .init(id: "own", userName: "たいち"),
            .init(id: "partner", userName: "はなこ"),
            .init(id: "child", userName: "じろう"),
        ],
        ownId: "own"
    )
    NavigationStack {
        HouseworkAddHelperView(
            selectableMembers: members.value,
            allocation: .constant(.forAddingExecutors(
                memberIds: members.value.map(\.id),
                executors: item.executors,
                earnedPoint: item.earnedPoint
            )),
            isExpandedAllocation: .constant(true),
            canSave: false,
            profileIcon: ProfileIcon.preview,
            onTapClose: {},
            onTapSave: {}
        )
    }
}
#endif
