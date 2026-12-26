//
//  AnnouncementListScreen.swift
//  LocalPackage
//

import HomeFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SwiftUI

/// お知らせの一覧画面（ダッシュボードのベルから開くシート）
///
/// ベルのバッジと同じ`AnnouncementStore`を使い、開いたら先頭のお知らせまでを既読にする。
/// 未読のドット・開いている詳細・取り直しと既読は`AnnouncementListViewModel`が持ち（doc/adr/0072）、
/// ここでは詳細へのpushとシートを閉じることを受け持つ。見た目は`AnnouncementListView`に任せる。
struct AnnouncementListScreen: View {

    @Environment(AnnouncementStore.self) var announcementStore

    @State var viewModel: AnnouncementListViewModel

    static func make() -> some View {
        AnnouncementListLoader()
    }

    var body: some View {
        NavigationStack(path: navigationPath) {
            AnnouncementListView(
                state: viewModel.announcementState,
                unreadIds: viewModel.state.unreadIds,
                onTapAnnouncement: { viewModel.send(.announcementTapped(id: $0.id)) },
                onRefresh: { await viewModel.pullToRefresh() },
                onTapRetry: { viewModel.send(.retryTapped) },
                onTapClose: { viewModel.send(.closeTapped) }
            )
            .navigationDestination(for: AnnouncementRoute.self) { route in
                navigationHandler(route)
            }
        }
        .task {
            viewModel.send(.appeared)
        }
        // 下へスワイプして閉じたあとに取得が終わっても、既読にしない。
        // 詳細をpushしたときなど、一時的に覆われただけでは閉じない（`onDisappear`で閉じると、戻っても一覧が反応しなくなる）
        .onDismantle {
            viewModel.send(.dismissed)
        }
        // 開いている間に新しいお知らせが届いたら、それも既読にする
        .onChange(of: announcementStore.state.announcements) {
            viewModel.send(.announcementsChanged)
        }
        .trackScreenView(.announcementList)
    }

}

private extension AnnouncementListScreen {

    @ViewBuilder
    func navigationHandler(_ route: AnnouncementRoute) -> some View {
        switch route {
        case let .detail(announcement):
            AnnouncementDetailScreen(announcement: announcement)
        }
    }

    /// 詳細へのpushの状態。ViewModelの`state.detail`とRouteを変換し、戻る操作で閉じたこともViewModelへ伝える
    var navigationPath: Binding<[AnnouncementRoute]> {
        .init(
            get: { viewModel.state.detail.map { [.detail($0)] } ?? [] },
            set: { path in
                if path.isEmpty {
                    viewModel.send(.detailDismissed)
                }
            }
        )
    }

}

/// 環境の値から`AnnouncementListViewModel`を作って、`AnnouncementListScreen`に渡す
private struct AnnouncementListLoader: View {

    @Environment(AnnouncementStore.self) var announcementStore
    @Environment(\.dismiss) var dismiss

    var body: some View {
        AnnouncementListScreen(viewModel: .init(
            announcementStore: announcementStore,
            tasks: TaskTracker(),
            onClose: { dismiss() }
        ))
    }

}
