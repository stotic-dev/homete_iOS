//
//  HouseworkExecutorAllocationContent.swift
//  LocalPackage
//

import HometeModel
import HometeResources
import HometeUI
import SwiftUI

/// 担当者ごとの割合を調整する入力欄
public struct HouseworkExecutorAllocationContent<ProfileIconContent: View>: View {

    public struct Entry: Equatable, Identifiable {

        public let member: CohabitantMember
        public let percentage: Int

        public init(
            member: CohabitantMember,
            percentage: Int
        ) {
            self.member = member
            self.percentage = percentage
        }

        public var id: String {
            member.id
        }

    }

    let entries: [Entry]
    let percentageRange: ClosedRange<Int>
    /// メンバーのプロフィール画像。保存先から読み込むため、ロジックを持つ側（`HouseworkFeature`）が渡す
    let profileIcon: (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent
    let onChangePercentage: (_ userId: String, _ percentage: Int) -> Void

    public init(
        entries: [Entry],
        percentageRange: ClosedRange<Int>,
        @ViewBuilder profileIcon: @escaping (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent,
        onChangePercentage: @escaping (_ userId: String, _ percentage: Int) -> Void
    ) {
        self.entries = entries
        self.percentageRange = percentageRange
        self.profileIcon = profileIcon
        self.onChangePercentage = onChangePercentage
    }

    public var body: some View {
        VStack(spacing: .space8) {
            ForEach(entries) { entry in
                HStack {
                    ProfileNameLabel(member: entry.member, size: .medium, icon: profileIcon)
                    Spacer(minLength: .space8)
                    PercentageWheelPickerField(
                        percentage: percentageBinding(entry),
                        range: percentageRange,
                        accessibilityName: entry.member.userName
                    )
                    .font(with: .body)
                }
            }
        }
    }

}

private extension HouseworkExecutorAllocationContent {

    func percentageBinding(_ entry: Entry) -> Binding<Int> {
        Binding(
            get: { entry.percentage },
            set: { onChangePercentage(entry.id, $0) }
        )
    }

}

#if DEBUG
#Preview("HouseworkExecutorAllocationContent_2人", traits: .sizeThatFitsLayout) {
    HouseworkExecutorAllocationContent(
        entries: [
            .init(member: .init(id: "own", userName: "たいち"), percentage: 60),
            .init(member: .init(id: "partner", userName: "はなこ"), percentage: 40),
        ],
        percentageRange: 1 ... 99,
        profileIcon: ProfileIcon.preview,
        onChangePercentage: { _, _ in }
    )
    .padding()
}

#Preview("HouseworkExecutorAllocationContent_3人", traits: .sizeThatFitsLayout) {
    HouseworkExecutorAllocationContent(
        entries: [
            .init(member: .init(id: "own", userName: "たいち"), percentage: 24),
            .init(member: .init(id: "partner", userName: "はなこ"), percentage: 33),
            .init(member: .init(id: "child", userName: "じろう"), percentage: 33),
        ],
        percentageRange: 1 ... 99,
        profileIcon: ProfileIcon.preview,
        onChangePercentage: { _, _ in }
    )
    .padding()
}
#endif
