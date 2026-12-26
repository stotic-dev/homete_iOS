//
//  FrequentHouseworkCategoryScreen.swift
//  LocalPackage
//

import FrequentHouseworkFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SwiftUI

/// いつもの家事のカテゴリ管理画面（管理画面からpushで開く）
///
/// 状態と判断は`FrequentHouseworkCategoryViewModel`にあり、ここでは状態を読んで`send(_:)`するだけにする
struct FrequentHouseworkCategoryScreen: View {

    let viewModel: FrequentHouseworkCategoryViewModel

    var body: some View {
        FrequentHouseworkCategoryView(
            customCategories: viewModel.customCategories,
            onTapAdd: { viewModel.send(.addTapped) },
            onTapCategory: { viewModel.send(.categoryTapped(id: $0.id)) },
            onDelete: { viewModel.send(.deleteTapped(id: $0.id)) },
            onMove: { viewModel.send(.categoriesMoved(orderedIds: $0)) }
        )
        .alert(
            state.editTarget?.title ?? "",
            isPresented: isPresentedEdit,
            presenting: state.editTarget
        ) { target in
            TextField(text: editingName) {
                Text("カテゴリの名前", bundle: #bundle)
            }
            Button(.localized("キャンセル"), role: .cancel) {}
            Button(target.confirmLabel) {
                viewModel.send(.nameConfirmed(target))
            }
            .disabled(!viewModel.nameValidation.isValid)
        } message: { _ in
            Text(nameValidationMessage)
        }
        .alert(
            .localized("このカテゴリを削除しますか？"),
            isPresented: isPresentedDelete,
            presenting: state.deleteTarget
        ) { category in
            Button(.localized("削除"), role: .destructive) {
                viewModel.send(.deleteConfirmed(category))
            }
            Button(.localized("キャンセル"), role: .cancel) {}
        } message: { _ in
            Text("このカテゴリのいつもの家事は「その他」に表示されます。", bundle: #bundle)
        }
        .commonError(content: errorContent)
        .fullScreenLoadingIndicator(LoadingStateStore(isLoading: state.isSaving))
        .trackScreenView(.frequentHouseworkCategory)
    }

}

// MARK: - 表示内容

private extension FrequentHouseworkCategoryScreen {

    var state: FrequentHouseworkCategoryViewModel.State {
        viewModel.state
    }

    var editingName: Binding<String> {
        .init(
            get: { state.editingName },
            set: { viewModel.send(.nameChanged($0)) }
        )
    }

    /// 名前を入力するアラートの表示状態
    var isPresentedEdit: Binding<Bool> {
        .init(
            get: { state.editTarget != nil },
            set: { isPresenting in
                if !isPresenting {
                    viewModel.send(.nameAlertDismissed)
                }
            }
        )
    }

    /// 削除を確認するアラートの表示状態
    var isPresentedDelete: Binding<Bool> {
        .init(
            get: { state.deleteTarget != nil },
            set: { isPresenting in
                if !isPresenting {
                    viewModel.send(.deleteAlertDismissed)
                }
            }
        )
    }

    var nameValidationMessage: LocalizedStringResource {
        switch viewModel.nameValidation {
        case .valid, .emptyName:
            .localized("いつもの家事をまとめる名前を入力してください。")

        case .duplicatedName:
            .localized("同じ名前のカテゴリがあります。")
        }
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
