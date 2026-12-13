//
//  HouseworkTemplateItemEditModal.swift
//  LocalPackage
//
//  Created by Taichi Sato on 2026/05/15.
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkMemoFeature
import HouseworkTemplateFeatureUI
import SwiftUI

/// 家事追加・編集モーダル（ハーフモーダル / 新規・編集兼用）
///
/// 状態と判断は`HouseworkTemplateItemEditViewModel`にあり、ここでは状態を読んで`send(_:)`するだけにする。
/// モーダルを出すかと、確定した入力の反映は呼び出し側が持つ
struct HouseworkTemplateItemEditModalScreen: View {

    @Environment(SubscriptionStore.self) var subscriptionStore

    @FocusState var isShowingKeyboard: Bool

    let viewModel: HouseworkTemplateItemEditViewModel

    var body: some View {
        NavigationStack {
            HouseworkTemplateItemEditView(
                input: state.input,
                canConfirm: state.canConfirm,
                mode: state.mode,
                isShowingKeyboard: _isShowingKeyboard,
                onChangeTitle: { viewModel.send(.titleChanged($0)) },
                onChangePoint: { viewModel.send(.pointChanged($0)) },
                onChangeRecurrence: { viewModel.send(.recurrenceChanged($0)) },
                onTapClose: { viewModel.send(.closeTapped) },
                onTapMemo: { viewModel.send(.memoTapped) },
                onTapConfirm: { viewModel.send(.confirmTapped) }
            )
            .houseworkMemoEditSheet(memoEdit)
            .trackScreenView(.houseworkTemplateEdit)
        }
        .background {
            if isShowingKeyboard {
                Color.clear
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture {
                        tappedBackgroundArea()
                    }
            }
        }
        .presentationDetents([.medium, .large])
        // 次に開くメモの編集シートの上限に使う
        .onChange(of: subscriptionStore.isPremium) { _, isPremium in
            viewModel.send(.planChanged(isPremium: isPremium))
        }
        .onAppear {
            onAppear()
        }
    }

}

// MARK: - 表示内容

private extension HouseworkTemplateItemEditModalScreen {

    var state: HouseworkTemplateItemEditViewModel.State {
        viewModel.state
    }

    /// メモの編集シート。下へスワイプして閉じたことはActionで送り、閉じるかはViewModelが決める
    var memoEdit: Binding<HouseworkMemoEditViewModel?> {
        .init(
            get: { viewModel.memoEdit },
            set: { newValue in
                if newValue == nil {
                    viewModel.send(.memoDismissed)
                }
            }
        )
    }

}

// MARK: - プレゼンテーションロジック

private extension HouseworkTemplateItemEditModalScreen {

    func onAppear() {
        // 新規作成時はテキストフィールドを最初から表示しておく
        if state.mode == .create {
            isShowingKeyboard = true
        }
    }

    func tappedBackgroundArea() {
        isShowingKeyboard = false
    }

}

// MARK: - モーダルの表示

extension HouseworkTemplateItemEditViewModel {

    /// iOSの画面からモーダルを開くときに作る。追加する家事とメモの項目のIDはUUIDにする
    /// - Parameters:
    ///   - mode: 新しく追加するか、既にある家事を編集するか
    ///   - isPremium: プレミアムプランを購読中か
    ///   - onFinish: 確定・キャンセルの結果。呼び出し側はモーダルを閉じ（`nil`にする）、確定なら下書きへ反映する
    static func make(
        mode: HouseworkTemplateEditMode,
        isPremium: Bool,
        onFinish: @escaping @MainActor (Outcome) -> Void
    ) -> HouseworkTemplateItemEditViewModel {
        HouseworkTemplateItemEditViewModel(
            mode: mode,
            newItemId: .init(id: UUID().uuidString),
            isPremium: isPremium,
            makeMemoItemId: { UUID().uuidString },
            onFinish: onFinish
        )
    }

}

extension View {

    /// テンプレートの家事を追加・編集するモーダルを出す
    ///
    /// モーダルを出しているかは、呼び出し側が持つViewModelの有無で決める。下へのスワイプで閉じたら、ViewModelを閉じてから`nil`にする。
    /// - Parameter viewModel: 出しているモーダルのViewModel。出していなければ`nil`
    func houseworkTemplateItemEditSheet(_ viewModel: Binding<HouseworkTemplateItemEditViewModel?>) -> some View {
        sheet(item: closingOnDismiss(viewModel)) { presented in
            HouseworkTemplateItemEditModalScreen(viewModel: presented)
        }
    }

}

private extension View {

    func closingOnDismiss(
        _ viewModel: Binding<HouseworkTemplateItemEditViewModel?>
    ) -> Binding<HouseworkTemplateItemEditViewModel?> {
        .init(
            get: { viewModel.wrappedValue },
            set: { newValue in
                if newValue == nil {
                    viewModel.wrappedValue?.close()
                }
                viewModel.wrappedValue = newValue
            }
        )
    }

}
