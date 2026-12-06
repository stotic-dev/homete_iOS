//
//  HouseworkDetailScreen+Postpone.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkFeatureUI
import SwiftUI

/// 「別の日にまわす…」から開く、まわす日を選ぶカレンダー
extension HouseworkDetailScreen {

    func postponeDatePicker() -> some View {
        HouseworkDetailPostponeDatePicker(
            itemDate: viewModel.state.item.originalItem.indexedDate.value,
            onSelect: { viewModel.send(.postponeDateSelected($0)) },
            onTapClose: { viewModel.send(.sheetDismissed) }
        )
    }

}

/// まわせる日の範囲を、今日の日付から決めて出す
private struct HouseworkDetailPostponeDatePicker: View {

    @Environment(\.now) var now
    @Environment(\.calendar) var calendar

    let itemDate: Date
    let onSelect: (Date) -> Void
    let onTapClose: () -> Void

    var body: some View {
        NavigationStack {
            HouseworkPostponeDatePickerView(
                dateRange: .init(itemDate: itemDate, now: now, calendar: calendar),
                onSelect: onSelect,
                onTapClose: onTapClose
            )
        }
        .presentationDragIndicator(.visible)
        .trackScreenView(.houseworkPostponeDatePicker)
    }

}
