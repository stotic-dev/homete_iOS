//
//  AnalyticsPeriodHeader.swift
//  LocalPackage
//
//  Created by Taichi Sato on 2026/05/01.
//

import HometeModel
import SwiftUI

public struct AnalyticsPeriodHeader: View {

    @Environment(\.locale) var locale
    @Environment(\.calendar) var calendar
    @Environment(\.timeZone) var timeZone

    let selectedPeriod: DisplayPointPeriod
    let isLatestPeriod: Bool
    let onSelectPeriodType: (DisplayPointPeriod.PeriodType) -> Void
    let onTapPrevious: () -> Void
    let onTapNext: () -> Void

    /// - Parameter isLatestPeriod: 表示している期間が、今日を基準日にした直近の期間か。次の期間へは進めない
    public init(
        selectedPeriod: DisplayPointPeriod,
        isLatestPeriod: Bool,
        onSelectPeriodType: @escaping (DisplayPointPeriod.PeriodType) -> Void,
        onTapPrevious: @escaping () -> Void,
        onTapNext: @escaping () -> Void
    ) {
        self.selectedPeriod = selectedPeriod
        self.isLatestPeriod = isLatestPeriod
        self.onSelectPeriodType = onSelectPeriodType
        self.onTapPrevious = onTapPrevious
        self.onTapNext = onTapNext
    }

    public var body: some View {
        VStack(spacing: .space16) {
            periodTypePicker()
            periodNavigationHeader()
        }
    }

}

private extension AnalyticsPeriodHeader {

    func periodTypePicker() -> some View {
        Picker(.localized("表示期間"), selection: periodType) {
            Text("週", bundle: #bundle).tag(DisplayPointPeriod.PeriodType.week)
            Text("月", bundle: #bundle).tag(DisplayPointPeriod.PeriodType.month)
            Text("年", bundle: #bundle).tag(DisplayPointPeriod.PeriodType.year)
        }
        .pickerStyle(.segmented)
    }

    func periodNavigationHeader() -> some View {
        HStack {
            Button {
                onTapPrevious()
            } label: {
                Image(systemName: "chevron.left")
                    .foregroundStyle(.textPrimary)
                    .padding(.space8)
            }
            Spacer()
            Text(periodTitle())
                .font(with: .headLineS)
                .foregroundStyle(.textPrimary)
            Spacer()
            Button {
                onTapNext()
            } label: {
                Image(systemName: "chevron.right")
                    .foregroundStyle(.textPrimary)
                    .padding(.space8)
            }
            // `foregroundStyle`でtintを上書きしているとdisabled時の自動ディムが効かず、
            // 押せないのに押せるように見えるため、無効状態はデザインシステムのボタンと同じ0.5で明示する
            .opacity(isLatestPeriod ? 0.5 : 1)
            .disabled(isLatestPeriod)
        }
    }

    /// 週・月・年の選択。選んだ種別は呼び出し側へ渡し、表示は`selectedPeriod`に従う
    var periodType: Binding<DisplayPointPeriod.PeriodType> {
        .init(
            get: { selectedPeriod.type },
            set: { onSelectPeriodType($0) }
        )
    }

    func periodTitle() -> LocalizedStringResource {
        guard !isLatestPeriod else {
            // 基準日が今日の場合は直近の表示にする
            return switch selectedPeriod.type {
            case .week: .localized("直近1週間")
            case .month: .localized("直近1ヶ月")
            case .year: .localized("直近1年")
            }
        }

        guard let dateRange = selectedPeriod.calcDateRange(calendar: calendar) else { return "" }
        var dateFormatStyle: Date.FormatStyle = switch selectedPeriod.type {
        case .week:
            .dateTime.month(.defaultDigits).day().locale(locale)

        case .month:
            .dateTime.month(.defaultDigits).day().locale(locale)

        case .year:
            .dateTime.year().month(.defaultDigits).locale(locale)
        }
        dateFormatStyle.timeZone = timeZone

        let start = dateRange.lowerBound.formatted(dateFormatStyle)
        let end = dateRange.upperBound.formatted(dateFormatStyle)
        return "\(start) 〜 \(end)"
    }

}

#if DEBUG
#Preview("AnalyticsPeriodHeader_直近1週間の表示", traits: .sizeThatFitsLayout) {
    let selectedPeriod = DisplayPointPeriod(
        type: .week,
        anchor: .previewDate(year: 2026, month: 4, day: 30)
    )
    AnalyticsPeriodHeader(
        selectedPeriod: selectedPeriod,
        isLatestPeriod: true,
        onSelectPeriodType: { _ in },
        onTapPrevious: {},
        onTapNext: {}
    )
    .setupEnvironmentForPreview()
}

#Preview("AnalyticsPeriodHeader_直近1ヶ月の表示", traits: .sizeThatFitsLayout) {
    let selectedPeriod = DisplayPointPeriod(
        type: .month,
        anchor: .previewDate(year: 2026, month: 4, day: 30)
    )
    AnalyticsPeriodHeader(
        selectedPeriod: selectedPeriod,
        isLatestPeriod: true,
        onSelectPeriodType: { _ in },
        onTapPrevious: {},
        onTapNext: {}
    )
    .setupEnvironmentForPreview()
}

#Preview("AnalyticsPeriodHeader_直近1年の表示", traits: .sizeThatFitsLayout) {
    let selectedPeriod = DisplayPointPeriod(
        type: .year,
        anchor: .previewDate(year: 2026, month: 4, day: 30)
    )
    AnalyticsPeriodHeader(
        selectedPeriod: selectedPeriod,
        isLatestPeriod: true,
        onSelectPeriodType: { _ in },
        onTapPrevious: {},
        onTapNext: {}
    )
    .setupEnvironmentForPreview()
}

#Preview("AnalyticsPeriodHeader_直近でない1週間の表示", traits: .sizeThatFitsLayout) {
    let selectedPeriod = DisplayPointPeriod(
        type: .week,
        anchor: .previewDate(year: 2026, month: 3, day: 30)
    )
    AnalyticsPeriodHeader(
        selectedPeriod: selectedPeriod,
        isLatestPeriod: false,
        onSelectPeriodType: { _ in },
        onTapPrevious: {},
        onTapNext: {}
    )
    .setupEnvironmentForPreview()
}

#Preview("AnalyticsPeriodHeader_直近でない1ヶ月の表示", traits: .sizeThatFitsLayout) {
    let selectedPeriod = DisplayPointPeriod(
        type: .month,
        anchor: .previewDate(year: 2026, month: 3, day: 30)
    )
    AnalyticsPeriodHeader(
        selectedPeriod: selectedPeriod,
        isLatestPeriod: false,
        onSelectPeriodType: { _ in },
        onTapPrevious: {},
        onTapNext: {}
    )
    .setupEnvironmentForPreview()
}

#Preview("AnalyticsPeriodHeader_直近でない1年の表示", traits: .sizeThatFitsLayout) {
    let selectedPeriod = DisplayPointPeriod(
        type: .year,
        anchor: .previewDate(year: 2026, month: 3, day: 30)
    )
    AnalyticsPeriodHeader(
        selectedPeriod: selectedPeriod,
        isLatestPeriod: false,
        onSelectPeriodType: { _ in },
        onTapPrevious: {},
        onTapNext: {}
    )
    .setupEnvironmentForPreview()
}
#endif
