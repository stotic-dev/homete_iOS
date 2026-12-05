//
//  ThanksReminderIslandView.swift
//  UIPackage
//

import HometeModel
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

/// ありがとうを促すLive Activityの、Dynamic Islandのコンパクト表示の右側に出すプログレスリング
/// - Note: コンパクト表示は中身の幅に合わせて横に伸びるため、左のほめっとと同じ高さの小さいリングにして伸びを最小限にする。
///         アプリがまだ数えていなければ、下地だけのリングにする
public struct ThanksReminderIslandCompactTrailingView: View {

    let progress: ThanksReminderProgress?

    public init(progress: ThanksReminderProgress?) {
        self.progress = progress
    }

    public var body: some View {
        ThanksReminderProgressRing(
            fraction: progress?.fraction ?? .zero,
            trackColor: .white.opacity(0.25),
            lineWidth: 3
        ) {
            Image(systemName: "heart.fill")
                .font(with: .caption)
                .imageScale(.small)
                .foregroundStyle(Color.fillThanks)
        }
        .frame(width: .space24, height: .space24)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: Text {
        guard let progress else {
            return Text("ありがとうを伝えていない家事があります", bundle: #bundle)
        }
        if progress.isCompleted {
            return Text("今日のありがとうを伝えきりました", bundle: #bundle)
        }
        return Text("あと\(progress.displayRemainingCount)件", bundle: #bundle)
    }

}

/// ありがとうを促すLive Activityの、Dynamic Islandを長押しして広げたときの見た目
/// - Note: Dynamic Islandの背景は常に黒いため、文字は白にする
public struct ThanksReminderIslandExpandedView<Countdown: View>: View {

    let progress: ThanksReminderProgress?
    let countdown: Countdown

    public init(progress: ThanksReminderProgress?, @ViewBuilder countdown: () -> Countdown) {
        self.progress = progress
        self.countdown = countdown()
    }

    public var body: some View {
        HStack(alignment: .top, spacing: .space16) {
            ThanksReminderIslandIconView(height: .space48)
            VStack(alignment: .leading, spacing: .space8) {
                ThanksReminderMessageContent(
                    isCompleted: isCompleted,
                    titleColor: .white,
                    bodyColor: .white.opacity(0.7)
                )
                if !isCompleted {
                    ThanksReminderCountdownContent(
                        labelColor: .white.opacity(0.7),
                        countdownColor: .fillThanks,
                        countdown: countdown
                    )
                }
            }
            Spacer(minLength: .zero)
            if let progress {
                ThanksReminderProgressBadge(
                    progress: progress,
                    trackColor: .white.opacity(0.25),
                    labelColor: .fillThanks
                )
            }
        }
    }

    /// すべての家事にありがとうを伝え終えたか
    private var isCompleted: Bool {
        progress?.isCompleted ?? false
    }

}

#if DEBUG
// Dynamic Islandは黒い背景に描かれるため、プレビューも黒い背景で確かめる
#Preview("ThanksReminderIslandView_コンパクト", traits: .sizeThatFitsLayout) {
    VStack(spacing: .space16) {
        ForEach([nil, 5, 3, 0] as [Int?], id: \.self) { remaining in
            HStack(spacing: .space32) {
                ThanksReminderIslandIconView()
                ThanksReminderIslandCompactTrailingView(
                    progress: remaining.map { .init(totalCount: 5, remainingCount: $0) }
                )
            }
        }
    }
    .padding(.space16)
    .background(Color.black)
}

#Preview("ThanksReminderIslandView_展開", traits: .sizeThatFitsLayout) {
    VStack(spacing: .space32) {
        ThanksReminderIslandExpandedView(progress: .init(totalCount: 5, remainingCount: 3)) {
            Text(verbatim: "2:34:10")
        }
        ThanksReminderIslandExpandedView(progress: .init(totalCount: 5, remainingCount: 0)) {
            Text(verbatim: "2:34:10")
        }
    }
    .padding(.space16)
    .background(Color.black)
}
#endif
