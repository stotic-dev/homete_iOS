//
//  HouseworkMemoEditScreen.swift
//  UIPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkMemoFeatureUI
import SwiftUI

/// 家事メモの編集シート
///
/// 家事・テンプレート・いつもの家事の各画面から開く。状態と判断は`HouseworkMemoEditViewModel`にあり、ここでは状態を読んで`send(_:)`するだけにする。
/// シートを出すかと保存は呼び出し側が持つ。購読の状態・ペイウォール・画面の計測はここで扱い、呼び出し側ごとに書かない
public struct HouseworkMemoEditScreen: View {

    @Environment(SubscriptionStore.self) var subscriptionStore
    @Environment(\.routeResolver) var router

    let viewModel: HouseworkMemoEditViewModel

    /// - Parameter viewModel: 呼び出し側が作り、シートを出している間持っておくViewModel
    public init(viewModel: HouseworkMemoEditViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        NavigationStack {
            HouseworkMemoEditView(
                draft: state.draft,
                limitPolicy: state.limitPolicy,
                onChangeText: { viewModel.send(.textChanged($0)) },
                onChangeItemTitle: { id, title in viewModel.send(.itemTitleChanged(id: id, title: title)) },
                onTapRemoveItem: { viewModel.send(.itemRemoveTapped(id: $0)) },
                onTapClose: { viewModel.send(.closeTapped) },
                onTapSave: { viewModel.send(.saveTapped) },
                onTapAddItem: { viewModel.send(.itemAddTapped) },
                onTapUpgrade: { viewModel.send(.upgradeTapped) }
            )
        }
        .presentationDetents([.large])
        // 書きかけのメモをスワイプで閉じて失わないようにする
        .interactiveDismissDisabled(!state.canDismiss)
        .confirmationDialog(
            Text("入力した内容を破棄しますか？", bundle: #bundle),
            isPresented: isPresentedDiscardConfirm,
            titleVisibility: .visible
        ) {
            Button(.localized("破棄する"), role: .destructive) {
                viewModel.send(.discardConfirmed)
            }
        }
        .fullScreenCoverOnIOS(
            isPresented: isPresentedPaywall,
            content: { router.resolve(.paywall(step: .houseworkMemoLimit)) }
        )
        // シートの上でプレミアムプランを購読したら、上限をその場で変える
        .onChange(of: subscriptionStore.isPremium, initial: true) { _, isPremium in
            viewModel.send(.planChanged(isPremium: isPremium))
        }
        .trackScreenView(.houseworkMemoEdit)
    }

}

// MARK: - 表示内容

private extension HouseworkMemoEditScreen {

    var state: HouseworkMemoEditViewModel.State {
        viewModel.state
    }

    var isPresentedDiscardConfirm: Binding<Bool> {
        .init(
            get: { state.isPresentedDiscardConfirm },
            set: { isPresented in
                if !isPresented {
                    viewModel.send(.discardConfirmDismissed)
                }
            }
        )
    }

    var isPresentedPaywall: Binding<Bool> {
        .init(
            get: { state.isPresentedPaywall },
            set: { isPresented in
                if !isPresented {
                    viewModel.send(.paywallDismissed)
                }
            }
        )
    }

}
