//
//  ThanksReminderLockScreenView.swift
//  UIPackage
//

import HometeResources
import HometeUI
import SwiftUI

/// ありがとうを促すLive Activityの、ロック画面（と通知のバナー）に出す見た目
///
/// 件数はアプリの外で更新できず表示がずれるため出さない。Widget Extensionの`ActivityConfiguration`から使う。
public struct ThanksReminderLockScreenView: View {

    /// ロック画面の背景の色
    /// - Note: Widget Extensionの`activityBackgroundTint`にも同じ色を渡し、システムが取る余白や通知のバナーでも色をそろえる
    public static let backgroundColor: Color = .backgroundCard
    /// ロック画面でシステムが出すボタン（閉じるなど）の色
    public static let systemActionForegroundColor: Color = .textPrimary

    public init() {}

    public var body: some View {
        HStack(spacing: .space16) {
            HometteView(.holdHeart, size: .small)
            ThanksReminderMessageContent(
                titleColor: .textPrimary,
                bodyColor: .textSecondary
            )
            Spacer(minLength: .zero)
        }
        .padding(.space16)
        .background(Self.backgroundColor)
    }

}

/// ありがとうを促すLive Activityの見出しと本文
/// - Note: ロック画面とDynamic Islandの展開表示で背景の色が違うため、文字の色は呼び出し側で決める
struct ThanksReminderMessageContent: View {

    let titleColor: Color
    let bodyColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: .space4) {
            Text("今日もおつかれさまでした", bundle: #bundle)
                .font(with: .headLineS)
                .foregroundStyle(titleColor)
            Text("パートナーにありがとうを伝えませんか？", bundle: #bundle)
                .font(with: .body)
                .foregroundStyle(bodyColor)
        }
    }

}

#if DEBUG
#Preview(traits: .sizeThatFitsLayout) {
    ThanksReminderLockScreenView()
}
#endif
