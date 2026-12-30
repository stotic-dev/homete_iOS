//
//  HouseworkCompleteSheet.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeResources
import HometeUI
import HouseworkFeatureUI
import SwiftUI

/// 家事を完了にするハーフモーダル
///
/// 頑張り度と、担当者（自分以外や複数人も選べる）・ポイントの配分を入力する。
/// 完了にしたら、中身をほめっとがほめる演出に切り替え、見せ終わったら完了の応答を待たずに閉じる。
/// 状態と操作は`HouseworkCompleteViewModel`が持ち、このViewはつなぐだけにする。
public struct HouseworkCompleteSheet: View {

    @Environment(HouseworkListStore.self) var houseworkListStore
    @Environment(\.cohabitantMembers) var members
    @Environment(\.loginContext.account) var account
    @Environment(\.dismiss) var dismiss

    let item: HouseworkBoardItem
    let step: HouseworkAnalyticsStep
    /// 出す側が持っているViewModel。`nil`ならこのシートの中で作る
    let viewModel: HouseworkCompleteViewModel?

    public init(item: HouseworkBoardItem, step: HouseworkAnalyticsStep) {
        self.item = item
        self.step = step
        viewModel = nil
    }

    /// 出すかどうかを出す側のViewModelが持つときに使う
    public init(viewModel: HouseworkCompleteViewModel) {
        item = viewModel.item
        step = .dashboard
        self.viewModel = viewModel
    }

    public var body: some View {
        if let viewModel {
            HouseworkCompleteSheetContent(viewModel: viewModel)
        } else {
            OwnedHouseworkCompleteSheet(viewModel: .init(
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
private struct OwnedHouseworkCompleteSheet: View {

    @State var viewModel: HouseworkCompleteViewModel

    var body: some View {
        HouseworkCompleteSheetContent(viewModel: viewModel)
    }

}

private struct HouseworkCompleteSheetContent: View {

    @State var praise: HometteCompletionPraise?

    let viewModel: HouseworkCompleteViewModel

    var body: some View {
        NavigationStack {
            HouseworkCompleteView(
                selectableMembers: viewModel.selectableMembers,
                allocation: .init(
                    get: { viewModel.state.allocation },
                    set: { viewModel.send(.allocationChanged($0)) }
                ),
                isExpandedAllocation: .init(
                    get: { viewModel.state.isExpandedAllocation },
                    set: { viewModel.send(.allocationExpandedChanged($0)) }
                ),
                praise: praise,
                canComplete: viewModel.state.canComplete,
                canClose: viewModel.state.canClose,
                profileIcon: { storagePath, diameter in
                    ProfileImageLoader(storagePath: storagePath, diameter: diameter) { image in
                        ProfileIcon(image: image, diameter: diameter)
                    }
                },
                onTapClose: { viewModel.send(.closeTapped) },
                onTapComplete: { viewModel.send(.completeTapped) },
                onFinishPraise: { viewModel.send(.praiseFinished) }
            )
        }
        .presentationDragIndicator(.visible)
        // 完了を押した後も、スワイプで閉じてよい。閉じた後に失敗したら、シートを出した画面でエラーを出す
        .commonError(content: errorContent)
        // ほめる文言は毎回ランダムに選ぶので、完了を押した時点で1回だけ決める。演出を見せ終わる前に失敗したら消して入力に戻す
        .onChange(of: viewModel.state.completedPoint, initial: true) { _, point in
            praise = point.map { .init(houseworkTitle: viewModel.item.originalItem.title, point: $0) }
        }
        .trackScreenView(.houseworkComplete)
    }

}

private extension HouseworkCompleteSheetContent {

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
