//
//  ThanksReminderIslandView.swift
//  UIPackage
//

import HometeResources
import HometeUI
import SwiftUI

/// ありがとうを促すLive Activityの、Dynamic Islandに出すアイコン
///
/// コンパクト表示の左側と、ほかのLive Activityと並んだときの最小表示に使う。
/// Dynamic Islandは小さく、ほめっとの絵では潰れてしまうため、ハートの記号にする。
public struct ThanksReminderIslandIconView: View {

    public init() {}

    public var body: some View {
        Image(systemName: "heart.fill")
            .foregroundStyle(Color.fillThanks)
            .accessibilityHidden(true)
    }

}

/// ありがとうを促すLive Activityの、Dynamic Islandのコンパクト表示の右側に出すカウントダウン
public struct ThanksReminderIslandCompactTrailingView<Countdown: View>: View {

    let countdown: Countdown

    public init(@ViewBuilder countdown: () -> Countdown) {
        self.countdown = countdown()
    }

    public var body: some View {
        countdown
            .font(with: .boldCaption)
            .monospacedDigit()
            .foregroundStyle(Color.fillThanks)
    }

}

/// ありがとうを促すLive Activityの、Dynamic Islandを長押しして広げたときの見た目
/// - Note: Dynamic Islandの背景は常に黒いため、文字は白にする
public struct ThanksReminderIslandExpandedView<Countdown: View>: View {

    let countdown: Countdown

    public init(@ViewBuilder countdown: () -> Countdown) {
        self.countdown = countdown()
    }

    public var body: some View {
        HStack(alignment: .top, spacing: .space16) {
            ThanksReminderIslandIconView()
                .font(with: .headLineM)
            VStack(alignment: .leading, spacing: .space8) {
                ThanksReminderMessageContent(
                    titleColor: .white,
                    bodyColor: .white.opacity(0.7)
                )
                ThanksReminderCountdownContent(
                    labelColor: .white.opacity(0.7),
                    countdownColor: .fillThanks,
                    countdown: countdown
                )
            }
            Spacer(minLength: .zero)
        }
    }

}

#if DEBUG
// Dynamic Islandは黒い背景に描かれるため、プレビューも黒い背景で確かめる
#Preview("ThanksReminderIslandView_コンパクト", traits: .sizeThatFitsLayout) {
    HStack(spacing: .space32) {
        ThanksReminderIslandIconView()
        ThanksReminderIslandCompactTrailingView {
            Text(verbatim: "2:34:10")
        }
    }
    .padding(.space16)
    .background(Color.black)
}

#Preview("ThanksReminderIslandView_展開", traits: .sizeThatFitsLayout) {
    ThanksReminderIslandExpandedView {
        Text(verbatim: "2:34:10")
    }
    .padding(.space16)
    .background(Color.black)
}
#endif
