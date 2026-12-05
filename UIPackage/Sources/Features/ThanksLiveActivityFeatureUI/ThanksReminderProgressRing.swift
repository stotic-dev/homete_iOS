//
//  ThanksReminderProgressRing.swift
//  UIPackage
//

import HometeModel
import HometeResources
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

/// ロック画面とDynamic Islandの展開表示の左側に出す、ほめっとと、それを囲むリングと残りの件数
///
/// リングを文字の横に並べると文字の幅が足りず、Live Activityでは1行で切れてしまうため、ほめっとを囲む形にする。
/// アプリがまだ件数を数えていなければ、リングと件数を出さずにほめっとだけを出す。
/// - Note: Live Activityは表示する大きさを超える画像を描けないため、表示サイズに合わせて縮めた画像を使う。
///         HEICは実機のWidget Extensionで読み込めない（ハードウェアデコーダを使えない）ため、PNGで入れている
struct ThanksReminderHometteProgressView: View {

    let progress: ThanksReminderProgress?
    /// リング（件数が無いときはほめっと）の大きさ
    let size: CGFloat
    let trackColor: Color
    let labelColor: Color

    var body: some View {
        VStack(spacing: .space4) {
            if let progress {
                ThanksReminderProgressRing(
                    fraction: progress.fraction,
                    trackColor: trackColor,
                    lineWidth: 4
                ) {
                    hometteImage
                        .padding(.space8)
                }
                .frame(width: size, height: size)
                Group {
                    if progress.isCompleted {
                        Text("完了", bundle: #bundle)
                    } else {
                        Text("あと\(progress.displayRemainingCount)件", bundle: #bundle)
                    }
                }
                .font(with: .boldCaption)
                .foregroundStyle(labelColor)
                .lineLimit(1)
                .fixedSize()
            } else {
                hometteImage
                    .frame(height: size)
            }
        }
    }

    private var hometteImage: some View {
        Image(HometeImage.homette_holdHeart_small)
            .resizable()
            .scaledToFit()
            .accessibilityHidden(true)
    }

}
