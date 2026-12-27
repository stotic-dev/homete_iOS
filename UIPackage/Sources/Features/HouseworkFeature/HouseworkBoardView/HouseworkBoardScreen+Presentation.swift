//
//  HouseworkBoardScreen+Presentation.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkFeatureUI
import SwiftUI

/// ボードの上に出すシート・全画面の画面
///
/// 出すかどうかは`HouseworkBoardViewModel`の`state.sheet`・`state.fullScreen`・`completion`・`request`が決める。
/// 閉じたことは`sheetDismissed`、閉じきったことは`sheetDisappeared`で伝え、
/// ありがとうの演出・ペイウォールは閉じきってからViewModelが出す（シートの上に重ねて出せないため）。
extension HouseworkBoardScreen {

    /// TabViewのページの中や、空表示と切り替わる一覧に置くと、完了にした家事が一覧から消えたときに
    /// シートを出しているビューごと作り直され、閉じたシートがもう一度出てしまうため、ボード全体に置く
    func presentingModals(_ content: some View) -> some View {
        content
            .sheet(
                isPresented: isPresented(.register),
                onDismiss: { sheetDisappeared(.register) },
                content: {
                    RegisterHouseworkScreen(
                        dailyHouseworkList: .makeInitialValue(
                            selectedDate: viewModel.state.dateList.selectedDate,
                            items: [],
                            calendar: calendar
                        ),
                        step: .board
                    )
                }
            )
            .sheet(item: completion) { completion in
                HouseworkCompleteSheet(viewModel: completion)
            }
            .sheet(item: request) { request in
                HouseworkRequestSheet(viewModel: request)
            }
            // モーダルの上ではなく、閉じた後のボードに演出を出す。モーダルを閉じるのを演出で待たせないため
            .sheet(
                item: sheetItem(.thanks),
                onDismiss: { sheetDisappeared(.thanks) },
                content: { item in
                    HouseworkThanksScreen(item: item) {
                        viewModel.send(.thanksFirstSent)
                    }
                }
            )
            .sheet(
                item: sheetItem(.addHelper),
                onDismiss: { sheetDisappeared(.addHelper) },
                content: { item in HouseworkAddHelperSheet(item: item, step: .board) }
            )
            .sheet(
                isPresented: isPresented(.datePicker),
                onDismiss: { sheetDisappeared(.datePicker) },
                content: { datePicker() }
            )
            .fullScreenCoverOnIOS(isPresented: isPresentedFullScreen(paywall: false)) {
                router.resolve(.houseworkTemplate)
            }
            .fullScreenCoverOnIOS(isPresented: isPresentedFullScreen(paywall: true)) {
                if let paywall {
                    router.resolve(.paywall(step: paywall))
                }
            }
    }

}

private extension HouseworkBoardScreen {

    /// 出しているペイウォールの起点
    var paywall: PaywallAnalyticsStep? {
        guard case let .paywall(step) = viewModel.state.fullScreen else { return nil }
        return step
    }

    /// 完了にするシートの表示状態。下へのスワイプで閉じたこともViewModelへ伝える
    var completion: Binding<HouseworkCompleteViewModel?> {
        .init(
            get: { viewModel.completion },
            set: { newValue in
                if newValue == nil {
                    viewModel.send(.completionDismissed)
                }
            }
        )
    }

    /// お願いする人を選ぶシートの表示状態。下へのスワイプで閉じたこともViewModelへ伝える
    var request: Binding<HouseworkRequestViewModel?> {
        .init(
            get: { viewModel.request },
            set: { newValue in
                if newValue == nil {
                    viewModel.send(.requestDismissed)
                }
            }
        )
    }

    /// 中身を持たないシートの表示状態
    func isPresented(_ kind: HouseworkBoardViewModel.SheetKind) -> Binding<Bool> {
        .init(
            get: { viewModel.state.sheet?.kind == kind },
            set: { newValue in
                if !newValue, viewModel.state.sheet?.kind == kind {
                    viewModel.send(.sheetDismissed)
                }
            }
        )
    }

    /// 家事を持つシート（ありがとう・手伝った人の追加）の表示状態
    func sheetItem(_ kind: HouseworkBoardViewModel.SheetKind) -> Binding<HouseworkBoardItem?> {
        .init(
            get: {
                switch viewModel.state.sheet {
                case let .thanks(item) where kind == .thanks: item
                case let .addHelper(item) where kind == .addHelper: item
                default: nil
                }
            },
            set: { newValue in
                if newValue == nil, viewModel.state.sheet?.kind == kind {
                    viewModel.send(.sheetDismissed)
                }
            }
        )
    }

    /// 全画面の画面の表示状態
    /// - Parameter paywall: ペイウォールの表示状態か。`false`なら家事テンプレートの表示状態
    func isPresentedFullScreen(paywall: Bool) -> Binding<Bool> {
        let isPresented = switch viewModel.state.fullScreen {
        case .paywall: paywall
        case .houseworkTemplate: !paywall
        case nil: false
        }
        return .init(
            get: { isPresented },
            set: { newValue in
                if !newValue, isPresented {
                    viewModel.send(.fullScreenDismissed)
                }
            }
        )
    }

    func sheetDisappeared(_ kind: HouseworkBoardViewModel.SheetKind) {
        viewModel.send(.sheetDisappeared(kind))
    }

}
