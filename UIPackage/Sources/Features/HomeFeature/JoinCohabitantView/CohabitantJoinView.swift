//
//  CohabitantJoinView.swift
//  LocalPackage
//

import HomeFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SwiftUI

/// 招待リンクから同居人グループに参加する画面
///
/// Storeの生成と招待情報の取得を担い、見た目は `CohabitantJoinContent` に状態を渡して描画する。
/// 表示直後に取得を始めるため、この画面自体はPreview（VRT）の対象にしない（常に取得中の見た目になる）。
/// 招待リンクからグループに参加する画面（シート）
///
/// 招待の概要の取得・参加・閉じることは`CohabitantJoinViewModel`が持ち（doc/adr/0072）、見た目は`CohabitantJoinContent`に任せる。
public struct CohabitantJoinView: View {

    @Environment(\.dismiss) var dismiss
    @Environment(\.appDependencies.cohabitantInvitationClient) var cohabitantInvitationClient
    @Environment(\.appDependencies.analyticsClient) var analyticsClient
    @Environment(AccountStore.self) var accountStore

    @State var viewModel: CohabitantJoinViewModel?

    let token: String

    public init(token: String) {
        self.token = token
    }

    public var body: some View {
        NavigationStack {
            CohabitantJoinContent(
                state: viewModel?.state ?? .loading,
                onTapJoin: { viewModel?.send(.joinTapped) },
                onTapClose: { viewModel?.send(.closeTapped) ?? dismiss() }
            )
            // 参加を終えた演出を出したことを、画面の表示として送る
            .overlay {
                if case .completed = viewModel?.state {
                    Color.clear
                        .trackScreenView(.cohabitantCompletion)
                }
            }
        }
        // 参加している途中は、下へスワイプして閉じさせない（閉じるボタンでは閉じられる）
        .interactiveDismissDisabled(viewModel?.state == .processing)
        .task {
            await setupViewModelAndAppear()
        }
        .trackScreenView(.cohabitantJoin)
    }

}

private extension CohabitantJoinView {

    func setupViewModelAndAppear() async {
        if viewModel == nil {
            viewModel = .init(
                token: token,
                cohabitantInvitationClient: cohabitantInvitationClient,
                analyticsClient: analyticsClient,
                accountStore: accountStore,
                tasks: TaskTracker(),
                onClose: { dismiss() }
            )
        }
        await viewModel?.appear()
    }

}
