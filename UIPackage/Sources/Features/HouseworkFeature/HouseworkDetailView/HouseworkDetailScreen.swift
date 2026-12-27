//
//  HouseworkDetailScreen.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/11/08.
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkFeatureUI
import HouseworkMemoFeature
import SwiftUI

/// 家事の詳細画面
///
/// 状態と操作は`HouseworkDetailViewModel`が持ち（doc/adr/0072）、ここではシート・アラートの表示をつなぐ。
/// 見た目は`HouseworkDetailView`に任せる。画像の欄の表示は`HouseworkDetailImageComponent`が受け持つ。
public struct HouseworkDetailScreen: View {

    @Environment(\.houseworkTemplateContext) var templateContext
    @Environment(\.loginContext.account) var account
    @Environment(CohabitantStore.self) var cohabitantStore
    @Environment(SubscriptionStore.self) var subscriptionStore

    @State var viewModel: HouseworkDetailViewModel

    public static func make(item: HouseworkBoardItem) -> some View {
        HouseworkDetailLoader(item: item)
    }

    public var body: some View {
        HouseworkDetailView(
            item: viewModel.state.item,
            cohabitantMemberList: viewModel.context.members,
            profileIcon: { storagePath, diameter in
                ProfileImageLoader(storagePath: storagePath, diameter: diameter) { image in
                    ProfileIcon(image: image, diameter: diameter)
                }
            },
            primaryAction: viewModel.primaryAction,
            menuActions: viewModel.menuActions,
            isSavingMemoCheck: viewModel.state.isSavingMemoCheck,
            isLoading: isLoading,
            onTapAction: { viewModel.send(.actionTapped($0)) },
            onTapEditMemo: { viewModel.send(.editMemoTapped) },
            onToggleMemoChecklistItem: { viewModel.send(.memoChecklistItemToggled($0)) },
            imageSection: {
                HouseworkDetailImageComponent(viewModel: viewModel.image)
            }
        )
        // 一覧の変化で家事が変わったときだけアニメーションを付ける
        .animation(.default, value: viewModel.storeSyncCount)
        .fullScreenLoadingIndicator(isLoading: isLoading)
        .sheet(item: completion) { completion in
            HouseworkCompleteSheet(viewModel: completion)
        }
        // シートの上ではなく、閉じきった後の詳細画面に演出を出す
        .sheet(
            item: thanks,
            onDismiss: { viewModel.send(.thanksDisappeared) },
            content: { thanks in
                HouseworkThanksScreen(viewModel: thanks)
            }
        )
        .sheet(item: addHelper) { addHelper in
            HouseworkAddHelperSheet(viewModel: addHelper)
        }
        .sheet(item: request) { request in
            HouseworkRequestSheet(viewModel: request)
        }
        // 確認のアラートを出すことがあるため、カレンダーが閉じきってからまわす
        .sheet(
            isPresented: isPresented(.postponeDatePicker),
            onDismiss: { viewModel.send(.sheetDisappeared(.postponeDatePicker)) },
            content: { postponeDatePicker() }
        )
        .houseworkPostponeConfirmation(
            viewModel.state.postponeConfirmation,
            onConfirm: { viewModel.send(.postponeConfirmed($0)) },
            onDismiss: { viewModel.send(.postponeConfirmationDismissed) }
        )
        .commonError(content: errorContent)
        .commonError(content: imageErrorContent)
        .houseworkMemoEditSheet(viewModel.memoEdit, onDismiss: { viewModel.send(.memoEditDismissed) })
        .alert(.localized("メモを保存できませんでした"), isPresented: isPresentedMemoNotEditableAlert) {
            Button(.localized("閉じる"), role: .cancel) {}
        } message: {
            Text("この家事は完了または「やらない」になったため、メモを編集できません。", bundle: #bundle)
        }
        .onChange(of: context) { _, context in
            viewModel.send(.contextChanged(context))
        }
        .thanksFeedback(trigger: viewModel.state.thanksFeedbackCount)
        .trackScreenView(.houseworkDetail)
    }

}

// MARK: - 表示内容

private extension HouseworkDetailScreen {

    /// 画面の外から決まる値
    var context: HouseworkDetailViewModel.Context {
        .init(
            account: account,
            members: cohabitantStore.members,
            isPremium: subscriptionStore.isPremium,
            templateContext: templateContext
        )
    }

    /// 通信中か。画像の欄で画像を上げている途中も含める
    var isLoading: Bool {
        viewModel.state.isProcessing || viewModel.image.state.isUploading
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

    /// ありがとうを伝えるシートの表示状態。下へのスワイプで閉じたこともViewModelへ伝える
    var thanks: Binding<HouseworkThanksViewModel?> {
        .init(
            get: { viewModel.thanks },
            set: { newValue in
                if newValue == nil {
                    viewModel.send(.thanksDismissed)
                }
            }
        )
    }

    /// 手伝った人を足すシートの表示状態。下へのスワイプで閉じたこともViewModelへ伝える
    var addHelper: Binding<HouseworkAddHelperViewModel?> {
        .init(
            get: { viewModel.addHelper },
            set: { newValue in
                if newValue == nil {
                    viewModel.send(.addHelperDismissed)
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

    /// カレンダーのシートの表示状態。閉じ始めたことをViewModelへ伝える
    func isPresented(_ sheet: HouseworkDetailViewModel.Sheet) -> Binding<Bool> {
        .init(
            get: { viewModel.state.presentedSheet == sheet },
            set: { isPresented in
                if !isPresented, viewModel.state.presentedSheet == sheet {
                    viewModel.send(.sheetDismissed)
                }
            }
        )
    }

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

    /// 画像の欄で、通信などで失敗したときのエラー
    var imageErrorContent: Binding<DomainErrorAlertContent> {
        .init(
            get: { viewModel.image.state.error.map { .init(isPresenting: true, error: $0) } ?? .initial },
            set: { content in
                if !content.isPresenting {
                    viewModel.image.send(.errorDismissed)
                }
            }
        )
    }

    var isPresentedMemoNotEditableAlert: Binding<Bool> {
        .init(
            get: { viewModel.state.isPresentedMemoNotEditableAlert },
            set: { isPresented in
                if !isPresented {
                    viewModel.send(.memoNotEditableAlertDismissed)
                }
            }
        )
    }

}

/// 環境の値から`HouseworkDetailViewModel`を作って、`HouseworkDetailScreen`に渡す
private struct HouseworkDetailLoader: View {

    @Environment(\.dismiss) var dismiss
    @Environment(\.houseworkTemplateContext) var templateContext
    @Environment(\.loginContext.account) var account
    @Environment(HouseworkListStore.self) var houseworkListStore
    @Environment(CohabitantStore.self) var cohabitantStore
    @Environment(SubscriptionStore.self) var subscriptionStore

    let item: HouseworkBoardItem

    var body: some View {
        HouseworkDetailScreen(viewModel: .init(
            item: item,
            context: .init(
                account: account,
                members: cohabitantStore.members,
                isPremium: subscriptionStore.isPremium,
                templateContext: templateContext
            ),
            houseworkListStore: houseworkListStore,
            makeMemoItemId: { UUID().uuidString },
            makeImageId: { UUID().uuidString },
            // 「やらない」にした・別の日へまわした家事はこの日の一覧から消えるため、詳細を閉じて元の画面へ戻る
            onFinish: { [dismiss] _ in dismiss() }
        ))
    }

}
