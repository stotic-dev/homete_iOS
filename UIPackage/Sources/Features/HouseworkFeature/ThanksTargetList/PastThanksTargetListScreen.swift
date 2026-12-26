//
//  PastThanksTargetListScreen.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkFeatureUI
import SwiftUI

/// 過去のありがとう漏れの一覧の画面
///
/// ダッシュボードの過去の促しと、今日のありがとう一覧の末尾のリンクから開く。
/// ハートのタップでありがとうだけを、行のタップでメッセージを添えて伝えられる。
/// 開いてから送った家事は一覧から消さず、送信済みの表示に切り替える（送った直後に行が消えて戸惑わないように）。
/// 選択モードでは、選んだ家事へ一括でありがとうを送れる。
/// 状態と操作は`PastThanksTargetListViewModel`が持ち、このViewはつなぐだけにする。
public struct PastThanksTargetListScreen: View {

    @Environment(\.now) var now
    @Environment(\.loginContext.account) var account
    @Environment(\.cohabitantMembers) var members

    @State var viewModel: PastThanksTargetListViewModel

    public static func make() -> some View {
        PastThanksTargetListLoader()
    }

    public var body: some View {
        PastThanksTargetListView(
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
            onTapBulkThanks: { withAnimation { viewModel.send(.bulkThanksTapped) } }
        )
        .thanksTargetListSheet(viewModel)
        .onChange(of: context) { _, context in
            viewModel.send(.contextChanged(context))
        }
        .trackScreenView(.pastThanksTargetList)
    }

}

private extension PastThanksTargetListScreen {

    var context: PastThanksTargetListViewModel.Context {
        .init(now: now, members: members, account: account)
    }

}

/// 環境の値から`PastThanksTargetListViewModel`を作って、`PastThanksTargetListScreen`に渡す
///
/// 一覧を開いた日時は、ViewModelを作った時点の日時にする
private struct PastThanksTargetListLoader: View {

    @Environment(HouseworkListStore.self) var houseworkListStore
    @Environment(\.now) var now
    @Environment(\.calendar) var calendar
    @Environment(\.loginContext.account) var account
    @Environment(\.cohabitantMembers) var members

    var body: some View {
        PastThanksTargetListScreen(viewModel: .init(
            context: .init(now: now, members: members, account: account),
            houseworkListStore: houseworkListStore,
            calendar: calendar
        ))
    }

}
