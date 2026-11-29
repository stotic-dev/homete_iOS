//
//  ThanksReminderLockScreenView.swift
//  UIPackage
//

import HometeResources
import HometeUI
import SwiftUI

/// ありがとうを促すLive Activityの色
public enum ThanksReminderStyle {

    /// ロック画面の背景の色
    /// - Note: Widget Extensionの`activityBackgroundTint`にも同じ色を渡し、システムが取る余白や通知のバナーでも色をそろえる
    public static let backgroundColor: Color = .backgroundCard
    /// ロック画面でシステムが出すボタン（閉じるなど）の色
    public static let systemActionForegroundColor: Color = .textPrimary

}

/// ありがとうを促すLive Activityの、ロック画面（と通知のバナー）に出す見た目
///
/// 件数はアプリの外で更新できず表示がずれるため出さない。Widget Extensionの`ActivityConfiguration`から使う。
/// - Note: 今日が終わるまでのカウントダウンは、OSが時刻に合わせて描き直す`Text(timerInterval:)`をWidget Extensionから受け取る。
///         プレビューでは固定の文字を渡し、実行するたびにVRTの見た目が変わらないようにする
public struct ThanksReminderLockScreenView<Countdown: View>: View {

    let countdown: Countdown

    public init(@ViewBuilder countdown: () -> Countdown) {
        self.countdown = countdown()
    }

    public var body: some View {
        HStack(spacing: .space16) {
            // Live Activityは表示する大きさを超える画像を描けないため、表示サイズに合わせて縮めた画像を使う
            Image(HometeImage.homette_holdHeart_small)
                .resizable()
                .scaledToFit()
                .frame(height: .space64)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: .space8) {
                ThanksReminderMessageContent(
                    titleColor: .textPrimary,
                    bodyColor: .textSecondary
                )
                ThanksReminderCountdownContent(
                    labelColor: .textSecondary,
                    countdownColor: .textThanks,
                    countdown: countdown
                )
            }
            Spacer(minLength: .zero)
        }
        .padding(.space16)
        .background(ThanksReminderStyle.backgroundColor)
    }

}

/// ありがとうを促すLive Activityの見出しと本文
/// - Note: ロック画面とDynamic Islandの展開表示で背景の色が違うため、文字の色は呼び出し側で決める
struct ThanksReminderMessageContent: View {

    let titleColor: Color
    let bodyColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: .space4) {
            Text("ありがとうを伝えていない家事があります", bundle: #bundle)
                .font(with: .headLineS)
                .foregroundStyle(titleColor)
            Text("今日のうちに伝えませんか？", bundle: #bundle)
                .font(with: .body)
                .foregroundStyle(bodyColor)
        }
    }

}

/// 今日が終わるまでのカウントダウン
struct ThanksReminderCountdownContent<Countdown: View>: View {

    let labelColor: Color
    let countdownColor: Color
    let countdown: Countdown

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: .space8) {
            Text("今日が終わるまで", bundle: #bundle)
                .font(with: .caption)
                .foregroundStyle(labelColor)
            countdown
                .font(with: .number)
                .foregroundStyle(countdownColor)
        }
    }

}

#if DEBUG
#Preview(traits: .sizeThatFitsLayout) {
    ThanksReminderLockScreenView {
        Text(verbatim: "2:34:10")
    }
}
#endif
