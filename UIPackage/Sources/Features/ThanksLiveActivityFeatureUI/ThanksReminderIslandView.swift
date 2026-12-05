//
//  ThanksReminderIslandView.swift
//  UIPackage
//

import HometeResources
import HometeUI
import SwiftUI

/// ありがとうを促すLive Activityの、Dynamic Islandに出すほめっと
///
/// コンパクト表示の左側、ほかのLive Activityと並んだときの最小表示、広げたときの左側に使う。
public struct ThanksReminderIslandIconView: View {

    let height: CGFloat

    /// - Parameter height: 表示する高さ。コンパクト表示と最小表示は既定の大きさ、広げたときは大きくする
    public init(height: CGFloat = .space24) {
        self.height = height
    }

    public var body: some View {
        // Live Activityは表示する大きさを超える画像を描けないため、表示サイズに合わせて縮めた画像を使う
        Image(HometeImage.homette_holdHeart_small)
            .resizable()
            .scaledToFit()
            .frame(height: height)
            .accessibilityHidden(true)
    }

}

/// ありがとうを促すLive Activityの、Dynamic Islandのコンパクト表示の右側に出すメッセージ
/// - Note: コンパクト表示の右側は狭く、8文字ほどで切れるため、短いメッセージにする。
///         カウントダウン（`Text(timerInterval:)`）は桁が変わっても幅が変わらないよう最大幅を取り、右に余白ができるため使わない
public struct ThanksReminderIslandCompactTrailingView: View {

    public init() {}

    public var body: some View {
        Text("感謝を伝えよう", bundle: #bundle)
            .font(with: .boldCaption)
            .foregroundStyle(Color.fillThanks)
            .lineLimit(1)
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
            ThanksReminderIslandIconView(height: .space48)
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
        ThanksReminderIslandCompactTrailingView()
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
