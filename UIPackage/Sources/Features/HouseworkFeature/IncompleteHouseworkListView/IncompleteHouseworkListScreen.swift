//
//  IncompleteHouseworkListScreen.swift
//  homete
//
//  Created by 佐藤汰一 on 2026/05/18.
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkFeatureUI
import SwiftUI

/// 今日の未完了の家事の一覧の画面
///
/// 一覧・完了にするシート・行のクイックアクションの状態は`IncompleteHouseworkListViewModel`が持つ（doc/adr/0072）。
/// 見た目は`IncompleteHouseworkListView`に任せる。
public struct IncompleteHouseworkListScreen: View {

    @Environment(\.calendar) var calendar
    @Environment(\.now) var now
    @Environment(\.houseworkTemplateContext) var templateContext
    @Environment(\.cohabitantMembers) var members
    @Environment(\.loginContext.account) var account

    @State var viewModel: IncompleteHouseworkListViewModel

    /// 行をタップしたときの処理。家事詳細への遷移は、ナビゲーションを持つ呼び出し元に任せる
    let onSelectItem: (HouseworkBoardItem) -> Void

    public static func make(onSelectItem: @escaping (HouseworkBoardItem) -> Void) -> some View {
        IncompleteHouseworkListLoader(onSelectItem: onSelectItem)
    }

    public var body: some View {
        IncompleteHouseworkListView(
            summary: viewModel.summary,
            onSelectItem: onSelectItem,
            onTapComplete: { viewModel.send(.completeTapped(id: $0.id)) },
            rowMenu: { item in
                // 長押しのメニューと、その他ボタンのメニューで同じ中身を出す
                HouseworkQuickActionMenuContent(actions: viewModel.menuActions(for: item)) {
                    viewModel.send(.menuActionSelected($0, id: item.id))
                }
            }
        )
        .sheet(item: completion) { completion in
            HouseworkCompleteSheet(viewModel: completion)
        }
        .onChange(of: context) { _, context in
            viewModel.send(.contextChanged(context))
        }
        .houseworkPostponeConfirmation(
            viewModel.quickActions.state.postponeConfirmation,
            onConfirm: { viewModel.quickActions.send(.postponeConfirmed($0)) },
            onDismiss: { viewModel.quickActions.send(.postponeConfirmationDismissed) }
        )
        .commonError(content: errorContent)
        .trackScreenView(.incompleteHouseworkList)
    }

}

private extension IncompleteHouseworkListScreen {

    /// 一覧を組み立て、書き込むのに使う、画面の外から決まる値
    var context: IncompleteHouseworkListViewModel.Context {
        .init(now: now, account: account, members: members, templateContext: templateContext)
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

    var errorContent: Binding<DomainErrorAlertContent> {
        let error = viewModel.quickActions.state.error
        return .init(
            get: { .init(isPresenting: error != nil, error: error) },
            set: { newValue in
                if !newValue.isPresenting {
                    viewModel.quickActions.send(.errorDismissed)
                }
            }
        )
    }

}

/// 環境の値から`IncompleteHouseworkListViewModel`を作って、`IncompleteHouseworkListScreen`に渡す
private struct IncompleteHouseworkListLoader: View {

    @Environment(HouseworkListStore.self) var houseworkListStore
    @Environment(\.now) var now
    @Environment(\.calendar) var calendar
    @Environment(\.houseworkTemplateContext) var templateContext
    @Environment(\.cohabitantMembers) var members
    @Environment(\.loginContext.account) var account

    let onSelectItem: (HouseworkBoardItem) -> Void

    var body: some View {
        IncompleteHouseworkListScreen(
            viewModel: .init(
                context: .init(now: now, account: account, members: members, templateContext: templateContext),
                houseworkListStore: houseworkListStore,
                calendar: calendar,
                tasks: TaskTracker()
            ),
            onSelectItem: onSelectItem
        )
        // グループが変わるとAppTabViewがStoreを作り直す。ViewModelは@Stateで最初のStoreを持ち続けるため、画面ごと作り直す
        .id(ObjectIdentifier(houseworkListStore))
    }

}
