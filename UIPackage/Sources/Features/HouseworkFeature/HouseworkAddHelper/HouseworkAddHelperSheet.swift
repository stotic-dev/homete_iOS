//
//  HouseworkAddHelperSheet.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkFeatureUI
import SwiftUI

/// 完了した家事に手伝った人を追加するハーフモーダル
///
/// もともとの担当者はそのままにして、手伝ってくれたメンバーを足す。家事の合計ポイントは変えず、
/// 追加後の担当者で配り直す。
/// 状態と操作は`HouseworkAddHelperViewModel`が持ち、このViewはつなぐだけにする。
struct HouseworkAddHelperSheet: View {

    @Environment(HouseworkListStore.self) var houseworkListStore
    @Environment(\.cohabitantMembers) var members
    @Environment(\.loginContext.account) var account
    @Environment(\.dismiss) var dismiss

    let item: HouseworkBoardItem
    let step: HouseworkAnalyticsStep
    /// 出す側が持っているViewModel。`nil`ならこのシートの中で作る
    let viewModel: HouseworkAddHelperViewModel?

    init(item: HouseworkBoardItem, step: HouseworkAnalyticsStep) {
        self.item = item
        self.step = step
        viewModel = nil
    }

    /// 出すかどうかを出す側のViewModelが持つときに使う
    init(viewModel: HouseworkAddHelperViewModel) {
        item = viewModel.item
        step = .detail
        self.viewModel = viewModel
    }

    var body: some View {
        if let viewModel {
            HouseworkAddHelperSheetContent(viewModel: viewModel)
        } else {
            OwnedHouseworkAddHelperSheet(viewModel: .init(
                item: item,
                step: step,
                members: members,
                account: account,
                houseworkListStore: houseworkListStore,
                onFinish: { [dismiss] _ in dismiss() }
            ))
        }
    }

}

/// シートの中でViewModelを作って持つ
private struct OwnedHouseworkAddHelperSheet: View {

    @State var viewModel: HouseworkAddHelperViewModel

    var body: some View {
        HouseworkAddHelperSheetContent(viewModel: viewModel)
    }

}

private struct HouseworkAddHelperSheetContent: View {

    let viewModel: HouseworkAddHelperViewModel

    var body: some View {
        NavigationStack {
            HouseworkAddHelperView(
                selectableMembers: viewModel.selectableMembers,
                allocation: .init(
                    get: { viewModel.state.allocation },
                    set: { viewModel.send(.allocationChanged($0)) }
                ),
                isExpandedAllocation: .init(
                    get: { viewModel.state.isExpandedAllocation },
                    set: { viewModel.send(.allocationExpandedChanged($0)) }
                ),
                canSave: viewModel.canSave,
                profileIcon: { storagePath, diameter in
                    ProfileImageLoader(storagePath: storagePath, diameter: diameter) { image in
                        ProfileIcon(image: image, diameter: diameter)
                    }
                },
                onTapClose: { viewModel.send(.closeTapped) },
                onTapSave: { viewModel.send(.saveTapped) }
            )
        }
        .presentationDragIndicator(.visible)
        // 保存の途中でシートだけ閉じると、結果を受け取れずに子のViewModelが残るため、下へのスワイプで閉じさせない
        .interactiveDismissDisabled(viewModel.state.isSaving)
        .fullScreenLoadingIndicator(LoadingStateStore(isLoading: viewModel.state.isSaving))
        .commonError(content: errorContent)
        .trackScreenView(.houseworkAddHelper)
    }

}

private extension HouseworkAddHelperSheetContent {

    var errorContent: Binding<DomainErrorAlertContent> {
        .init(
            get: { viewModel.state.error.map { .init(isPresenting: true, error: $0) } ?? .initial },
            set: { content in
                if !content.isPresenting {
                    viewModel.send(.errorDismissed)
                }
            }
        )
    }

}
