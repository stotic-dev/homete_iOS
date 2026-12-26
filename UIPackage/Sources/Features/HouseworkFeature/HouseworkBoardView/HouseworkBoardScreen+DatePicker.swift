//
//  HouseworkBoardScreen+DatePicker.swift
//  LocalPackage
//

import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkFeatureUI
import SwiftUI

/// 年月ラベルのタップで開く、日付を選ぶカレンダー
extension HouseworkBoardScreen {

    func datePicker() -> some View {
        let dateList = viewModel.state.dateList
        return NavigationStack {
            HouseworkDatePickerView(
                selectedDate: dateList.selectedDate,
                selectableRange: dateList.selectableRange(calendar: calendar),
                hasStorageLimit: dateList.hasStorageLimit,
                onSelect: { date in
                    withAnimation {
                        viewModel.send(.datePickerDateSelected(date))
                    }
                },
                onTapClose: { viewModel.send(.sheetDismissed) },
                onTapStorageLimit: { viewModel.send(.datePickerStorageLimitTapped) }
            )
        }
        .presentationDragIndicator(.visible)
        .trackScreenView(.houseworkDatePicker)
    }

}
