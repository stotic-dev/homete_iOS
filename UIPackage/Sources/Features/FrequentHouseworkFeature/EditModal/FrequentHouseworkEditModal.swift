//
//  FrequentHouseworkEditModal.swift
//  LocalPackage
//

import FrequentHouseworkFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkMemoFeature
import SwiftUI

/// いつもの家事の追加・編集モーダル（ハーフモーダル / 新規・編集兼用）
///
/// 状態と判断は`FrequentHouseworkEditViewModel`にあり、ここでは状態を読んで`send(_:)`するだけにする。
/// モーダルを出すかと、確定した入力の保存は呼び出し側が持つ
struct FrequentHouseworkEditModal: View {

    @Environment(SubscriptionStore.self) var subscriptionStore

    let viewModel: FrequentHouseworkEditViewModel

    var body: some View {
        NavigationStack {
            FrequentHouseworkEditView(
                input: input,
                target: state.target,
                context: viewModel.editingContext,
                addedCategories: state.addedCategories,
                onTapClose: { viewModel.send(.closeTapped) },
                onTapConfirm: { viewModel.send(.confirmTapped) },
                onTapMemo: { viewModel.send(.memoTapped) },
                onConfirmNewCategory: { viewModel.send(.newCategoryConfirmed(name: $0)) }
            )
        }
        .presentationDetents([.medium, .large])
        .houseworkMemoEditSheet(memoEdit)
        .commonError(content: errorContent)
        .fullScreenLoadingIndicator(LoadingStateStore(isLoading: state.isCreatingCategory))
        .trackScreenView(.frequentHouseworkEdit)
        // 次に開くメモの編集シートの上限に使う
        .onChange(of: subscriptionStore.isPremium) { _, isPremium in
            viewModel.send(.planChanged(isPremium: isPremium))
        }
    }

}

// MARK: - 表示内容

private extension FrequentHouseworkEditModal {

    var state: FrequentHouseworkEditViewModel.State {
        viewModel.state
    }

    /// 入力欄。変わった項目ごとにActionで送る（メモはメモの編集シートから受け取る）
    var input: Binding<FrequentHouseworkEditInput> {
        .init(
            get: { state.input },
            set: { newValue in
                let current = state.input
                if newValue.title != current.title {
                    viewModel.send(.titleChanged(newValue.title))
                }
                if newValue.point != current.point {
                    viewModel.send(.pointChanged(newValue.point))
                }
                if newValue.categoryId != current.categoryId {
                    viewModel.send(.categorySelected(newValue.categoryId))
                }
            }
        )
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

    var errorContent: Binding<DomainErrorAlertContent> {
        .init(
            get: { .init(isPresenting: state.error != nil, error: state.error) },
            set: { newValue in
                if !newValue.isPresenting {
                    viewModel.send(.errorDismissed)
                }
            }
        )
    }

}

// MARK: - モーダルの表示

extension View {

    /// いつもの家事を追加・編集するモーダルを出す
    ///
    /// モーダルを出しているかは、`FrequentHouseworkManagementViewModel`が持つ子のViewModelの有無で決める。
    /// 下へのスワイプで閉じたら、ViewModelを閉じてから`nil`にする（`nil`にするBindingで、閉じたことをActionとして送る）。
    /// - Parameter viewModel: 出しているモーダルのViewModel。出していなければ`nil`
    func frequentHouseworkEditSheet(_ viewModel: Binding<FrequentHouseworkEditViewModel?>) -> some View {
        sheet(item: closingOnDismiss(viewModel)) { presented in
            FrequentHouseworkEditModal(viewModel: presented)
        }
    }

}

private extension View {

    func closingOnDismiss(
        _ viewModel: Binding<FrequentHouseworkEditViewModel?>
    ) -> Binding<FrequentHouseworkEditViewModel?> {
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
