//
//  ThanksTargetListScreen.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkFeatureUI
import SwiftUI

/// ありがとうを伝えられる家事の一覧の画面
///
/// ダッシュボードの感謝の促しから開く。今日に同居人が終えた家事を並べ、
/// ハートのタップでありがとうだけを、行のタップでメッセージを添えて伝えられる。
/// 送った家事も一覧から消さず、送信済みの表示に切り替える（送った直後に行が消えて戸惑わないように）。
/// 選択モードでは、選んだ家事へ一括でありがとうを送れる。
/// 状態と操作は`TodayThanksTargetListViewModel`が持ち、このViewはつなぐだけにする。
public struct ThanksTargetListScreen: View {

    @Environment(\.now) var now
    @Environment(\.loginContext.account) var account
    @Environment(\.cohabitantMembers) var members

    @State var viewModel: TodayThanksTargetListViewModel
    /// 過去のありがとう漏れの一覧へのリンクをタップした
    let onTapPastList: () -> Void

    public static func make(onTapPastList: @escaping () -> Void) -> some View {
        ThanksTargetListLoader(onTapPastList: onTapPastList)
    }

    public var body: some View {
        ThanksTargetListView(
            summary: viewModel.summary,
            ownUserId: viewModel.context.account.id,
            members: viewModel.context.members,
            profileIcon: { storagePath, diameter in
                ProfileImageLoader(storagePath: storagePath, diameter: diameter) { image in
                    ProfileIcon(image: image, diameter: diameter)
                }
            },
            isSelecting: viewModel.isSelectingBinding,
            selectedIDs: viewModel.selectedIDsBinding,
            onTapRow: { viewModel.send(.rowTapped(itemId: $0.id)) },
            onTapThanks: { viewModel.send(.heartTapped(itemId: $0.id)) },
            onTapPastList: onTapPastList,
            onTapBulkThanks: { withAnimation { viewModel.send(.bulkThanksTapped) } }
        )
        .thanksTargetListSheet(viewModel)
        .onChange(of: context) { _, context in
            viewModel.send(.contextChanged(context))
        }
        .trackScreenView(.thanksTargetList)
    }

}

private extension ThanksTargetListScreen {

    var context: TodayThanksTargetListViewModel.Context {
        .init(now: now, members: members, account: account)
    }

}

/// 環境の値から`TodayThanksTargetListViewModel`を作って、`ThanksTargetListScreen`に渡す
private struct ThanksTargetListLoader: View {

    @Environment(HouseworkListStore.self) var houseworkListStore
    @Environment(\.now) var now
    @Environment(\.calendar) var calendar
    @Environment(\.loginContext.account) var account
    @Environment(\.cohabitantMembers) var members

    let onTapPastList: () -> Void

    var body: some View {
        ThanksTargetListScreen(
            viewModel: .init(
                context: .init(now: now, members: members, account: account),
                houseworkListStore: houseworkListStore,
                calendar: calendar
            ),
            onTapPastList: onTapPastList
        )
    }

}
