//
//  HouseworkThanksScreen.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/11/23.
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkFeatureUI
import SwiftUI

/// 完了した家事にありがとうを伝えるハーフモーダル
///
/// 状態と操作は`HouseworkThanksViewModel`が持ち、このViewはつなぐだけにする。
public struct HouseworkThanksScreen: View {

    @Environment(HouseworkListStore.self) var houseworkListStore
    @Environment(\.loginContext.account) var account
    @Environment(\.dismiss) var dismiss

    let item: HouseworkBoardItem
    /// すでに送ったありがとう。あればコメントの編集として開く
    let sentThanks: HouseworkThanks?
    /// どの画面から開いたか。Analyticsで、ありがとうの経由を区別するために使う
    let step: HouseworkAnalyticsStep
    /// 初めてありがとうを伝えられた。閉じた後の画面で演出を出すために、開いた側へ伝える
    let onSentFirstThanks: () -> Void
    /// 出す側が持っているViewModel。`nil`ならこのシートの中で作る
    let viewModel: HouseworkThanksViewModel?

    init(
        item: HouseworkBoardItem,
        sentThanks: HouseworkThanks? = nil,
        step: HouseworkAnalyticsStep = .thanks,
        onSentFirstThanks: @escaping () -> Void
    ) {
        self.item = item
        self.sentThanks = sentThanks
        self.step = step
        self.onSentFirstThanks = onSentFirstThanks
        viewModel = nil
    }

    /// 出すかどうかを出す側のViewModelが持つときに使う
    init(viewModel: HouseworkThanksViewModel) {
        item = viewModel.item
        sentThanks = viewModel.state.draft.sentThanks
        step = .thanks
        onSentFirstThanks = {}
        self.viewModel = viewModel
    }

    public var body: some View {
        if let viewModel {
            HouseworkThanksSheetContent(viewModel: viewModel)
        } else {
            OwnedHouseworkThanksSheet(viewModel: .init(
                item: item,
                sentThanks: sentThanks,
                step: step,
                account: account,
                houseworkListStore: houseworkListStore,
                onFinish: { [dismiss, onSentFirstThanks] outcome in
                    if outcome == .sent(isFirstThanks: true) {
                        onSentFirstThanks()
                    }
                    dismiss()
                }
            ))
        }
    }

}

/// シートの中でViewModelを作って持つ
private struct OwnedHouseworkThanksSheet: View {

    @State var viewModel: HouseworkThanksViewModel

    var body: some View {
        HouseworkThanksSheetContent(viewModel: viewModel)
    }

}

private struct HouseworkThanksSheetContent: View {

    let viewModel: HouseworkThanksViewModel

    var body: some View {
        NavigationStack {
            HouseworkThanksView(
                draft: .init(
                    get: { viewModel.state.draft },
                    set: { viewModel.send(.messageChanged($0.message)) }
                ),
                onTapSend: { viewModel.send(.sendTapped) }
            )
        }
        // 中身の高さに合わせると、キーボードを出したときにシートが持ち上がりすぎてハーフモーダルに
        // ならないため、高さを決め打ちする
        .presentationDetents([.height(sheetHeight)])
        .presentationDragIndicator(.visible)
        // 送っている途中でシートだけ閉じると、結果を受け取れずに子のViewModelが残るため、下へのスワイプで閉じさせない
        .interactiveDismissDisabled(viewModel.state.isSending)
        .fullScreenLoadingIndicator(LoadingStateStore(isLoading: viewModel.state.isSending))
        .commonError(content: errorContent)
        .trackScreenView(.houseworkThanks)
    }

}

// MARK: プレゼンテーションロジック

private extension HouseworkThanksSheetContent {

    /// ハーフモーダルの高さ。3行の入力欄と文字数が収まる高さ
    var sheetHeight: CGFloat {
        250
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

}
