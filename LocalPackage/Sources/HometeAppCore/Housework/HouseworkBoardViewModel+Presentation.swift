//
//  HouseworkBoardViewModel+Presentation.swift
//  LocalPackage
//

import Foundation
import HometeDomain

// MARK: - シート・全画面の画面

extension HouseworkBoardViewModel {

    /// シート・全画面の画面・エラー
    func handlePresentation(_ action: Action) {
        switch action {
        case .addTapped, .yearMonthTapped, .datePickerDateSelected, .datePickerStorageLimitTapped, .thanksFirstSent,
             .sheetDismissed, .sheetDisappeared:
            handleSheet(action)

        case .storageLimitTapped:
            presentFullScreen(.paywall(.boardStorageLimit))

        case .houseworkTemplateTapped:
            presentFullScreen(.houseworkTemplate)

        case .fullScreenDismissed:
            state.fullScreen = nil
            openPendingRoute()

        case .retryTapped:
            restartSubscription()

        case .errorDismissed:
            state.error = nil

        case .pendingRouteChanged:
            openPendingRoute()

        default:
            break
        }
    }

    func handleSheet(_ action: Action) {
        switch action {
        case .addTapped:
            presentSheet(.register)

        case .yearMonthTapped:
            presentSheet(.datePicker)

        case .datePickerDateSelected, .datePickerStorageLimitTapped:
            handleDatePicker(action)

        case .thanksFirstSent:
            guard case .thanks = state.sheet else { return }
            state.hasPendingThanksFeedback = true

        case .sheetDismissed:
            state.sheet = nil
            openPendingRoute()

        case let .sheetDisappeared(kind):
            sheetDisappeared(kind)

        default:
            break
        }
    }

    /// 日付を選ぶカレンダーのシート
    func handleDatePicker(_ action: Action) {
        guard state.sheet == .datePicker else { return }

        switch action {
        case let .datePickerDateSelected(date):
            selectDate(date)
            state.sheet = nil
            // 同じ日を選ぶと日付の変化から開き直されないため、閉じたここで待っていた遷移を開く
            openPendingRoute()

        case .datePickerStorageLimitTapped:
            state.hasPendingDatePickerPaywall = true
            state.sheet = nil

        default:
            break
        }
    }

    /// シートが閉じきってから、ありがとうの演出・ペイウォールを出す
    func sheetDisappeared(_ kind: SheetKind) {
        switch kind {
        case .thanks:
            guard state.hasPendingThanksFeedback else { return }
            state.hasPendingThanksFeedback = false
            state.thanksFeedbackCount += 1

        case .datePicker:
            // シートの上にペイウォールを重ねられないため、カレンダーを閉じきってから出す
            guard state.hasPendingDatePickerPaywall else { return }
            state.hasPendingDatePickerPaywall = false
            presentFullScreen(.paywall(.boardDatePicker))

        case .register, .addHelper:
            break
        }
    }

    func boardItem(id: String) -> HouseworkBoardItem? {
        boardList.items.first { $0.id == id }
    }

    func presentSheet(_ sheet: Sheet) {
        guard !isPresentingModal else { return }
        state.sheet = sheet
    }

    func presentFullScreen(_ fullScreen: FullScreen) {
        guard !isPresentingModal else { return }
        state.fullScreen = fullScreen
    }

}
