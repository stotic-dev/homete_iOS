//
//  ThanksReminderLockScreenView.swift
//  UIPackage
//

import HometeModel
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
/// Widget Extensionの`ActivityConfiguration`から使う。
/// - Note: 今日が終わるまでのカウントダウンは、OSが時刻に合わせて描き直す`Text(timerInterval:)`をWidget Extensionから受け取る。
///         プレビューでは固定の文字を渡し、実行するたびにVRTの見た目が変わらないようにする
public struct ThanksReminderLockScreenView<Countdown: View>: View {

    /// プログレスリングに出す進み具合。アプリがまだ数えていなければ`nil`で、リングを出さない
    let progress: ThanksReminderProgress?
    let countdown: Countdown

    public init(progress: ThanksReminderProgress?, @ViewBuilder countdown: () -> Countdown) {
        self.progress = progress
        self.countdown = countdown()
    }

    public var body: some View {
        HStack(spacing: .space16) {
            // Live Activityは表示する大きさを超える画像を描けないため、表示サイズに合わせて縮めた画像を使う。
            // HEICは実機のWidget Extensionで読み込めない（ハードウェアデコーダを使えない）ため、PNGで入れている
            Image(HometeImage.homette_holdHeart_small)
                .resizable()
                .scaledToFit()
                .frame(height: .space64)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: .space8) {
                ThanksReminderMessageContent(
                    isCompleted: isCompleted,
                    titleColor: .textPrimary,
                    bodyColor: .textSecondary
                )
                if !isCompleted {
                    ThanksReminderCountdownContent(
                        labelColor: .textSecondary,
                        countdownColor: .textThanks,
                        countdown: countdown
                    )
                }
            }
            Spacer(minLength: .zero)
            if let progress {
                ThanksReminderProgressBadge(
                    progress: progress,
                    trackColor: .fillThanks.opacity(0.2),
                    labelColor: .textThanks
                )
            }
        }
        .padding(.space16)
        .background(ThanksReminderStyle.backgroundColor)
    }

    /// すべての家事にありがとうを伝え終えたか
    private var isCompleted: Bool {
        progress?.isCompleted ?? false
    }

}

/// ありがとうを促すLive Activityの見出しと本文
/// - Note: ロック画面とDynamic Islandの展開表示で背景の色が違うため、文字の色は呼び出し側で決める
struct ThanksReminderMessageContent: View {

    /// すべての家事にありがとうを伝え終えたか。伝え終えたら、ねぎらう文言にする
    let isCompleted: Bool
    let titleColor: Color
    let bodyColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: .space4) {
            Group {
                if isCompleted {
                    Text("今日のありがとうを伝えきりました", bundle: #bundle)
                } else {
                    Text("ありがとうを伝えていない家事があります", bundle: #bundle)
                }
            }
            .font(with: .headLineS)
            .foregroundStyle(titleColor)
            Group {
                if isCompleted {
                    Text("おつかれさまでした", bundle: #bundle)
                } else {
                    Text("今日のうちに伝えませんか？", bundle: #bundle)
                }
            }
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
#Preview("ThanksReminderLockScreenView_件数なし", traits: .sizeThatFitsLayout) {
    ThanksReminderLockScreenView(progress: nil) {
        Text(verbatim: "2:34:10")
    }
}

#Preview("ThanksReminderLockScreenView_途中", traits: .sizeThatFitsLayout) {
    ThanksReminderLockScreenView(progress: .init(totalCount: 5, remainingCount: 3)) {
        Text(verbatim: "2:34:10")
    }
}

#Preview("ThanksReminderLockScreenView_完了", traits: .sizeThatFitsLayout) {
    ThanksReminderLockScreenView(progress: .init(totalCount: 5, remainingCount: 0)) {
        Text(verbatim: "2:34:10")
    }
}
#endif
