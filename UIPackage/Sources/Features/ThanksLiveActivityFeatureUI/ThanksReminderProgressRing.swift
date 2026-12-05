//
//  ThanksReminderProgressRing.swift
//  UIPackage
//

import HometeModel
import HometeUI
import SwiftUI

/// ありがとうを伝え終えた割合を示すプログレスリング
struct ThanksReminderProgressRing<Center: View>: View {

    /// 伝え終えた割合（0〜1）
    let fraction: Double
    /// リングの下地の色。ロック画面とDynamic Islandで背景の色が違うため、呼び出し側で決める
    let trackColor: Color
    let lineWidth: CGFloat
    @ViewBuilder let center: Center

    var body: some View {
        ZStack {
            Circle()
                .stroke(trackColor, lineWidth: lineWidth)
            Circle()
                .trim(from: .zero, to: fraction)
                .stroke(Color.fillThanks, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            center
        }
        .padding(lineWidth / 2)
    }

}

/// ロック画面とDynamic Islandの展開表示の右側に出す、リングと残りの件数
/// - Note: 伝え終えたら、リングを一周させてチェックを出す
struct ThanksReminderProgressBadge: View {

    let progress: ThanksReminderProgress
    let trackColor: Color
    let labelColor: Color

    var body: some View {
        VStack(spacing: .space4) {
            ThanksReminderProgressRing(
                fraction: progress.fraction,
                trackColor: trackColor,
                lineWidth: 5
            ) {
                if progress.isCompleted {
                    Image(systemName: "checkmark")
                        .font(with: .headLineS)
                        .foregroundStyle(Color.fillThanks)
                }
            }
            .frame(width: .space40, height: .space40)
            .accessibilityHidden(true)
            Group {
                if progress.isCompleted {
                    Text("完了", bundle: #bundle)
                } else {
                    Text("あと\(progress.displayRemainingCount)件", bundle: #bundle)
                }
            }
            .font(with: .boldCaption)
            .foregroundStyle(labelColor)
        }
    }

}
