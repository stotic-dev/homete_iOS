//
//  TodayHouseworkSummaryComponent.swift
//  homete
//
//  Created by 佐藤汰一 on 2026/05/20.
//

import HomeFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeModel
import HometeResources
import HometeUI
import HouseworkFeature
import HouseworkFeatureUI
import SwiftUI

/// ダッシュボードの「今日の家事サマリー」
///
/// 一覧と完了にするシートの状態は`TodayHouseworkViewModel`が、行のクイックアクションは`DashboardViewModel`が持ち（doc/adr/0072）、
/// ここでは登録のシートと画面遷移を受け持つ。見た目は`TodayHouseworkSummaryContent`に任せる。
struct TodayHouseworkSummaryComponent: View {

    @Environment(\.now) var now
    @Environment(\.calendar) var calendar
    @Environment(\.registeredContentNavigationPath) var navigationPath
    @Environment(\.cohabitantMembers) var members

    /// ダッシュボードのViewModel（`DashboardViewModel.today`）。画面の外から決まる値はダッシュボードが渡す
    let viewModel: TodayHouseworkViewModel
    /// 行のメニューに出す操作（`DashboardViewModel.menuActions(for:)`）
    let menuActions: (HouseworkBoardItem) -> [HouseworkQuickAction]
    /// 行のメニューで操作を選んだことを、ダッシュボードへ伝える
    let onSelectMenuAction: (HouseworkQuickAction, HouseworkBoardItem) -> Void
    @State var isPresentingRegister = false

    var body: some View {
        TodayHouseworkSummaryContent(
            summary: viewModel.summary,
            members: members,
            onTapRegister: { isPresentingRegister = true },
            onTapItem: { navigationPath.push(.houseworkDetail($0)) },
            onTapComplete: { viewModel.send(.completeTapped(itemId: $0.id)) },
            onTapShowMore: { navigationPath.push(.incompleteHouseworkList) },
            rowMenu: { item in
                // 長押しのメニューと、その他ボタンのメニューで同じ中身を出す
                HouseworkQuickActionMenuContent(actions: menuActions(item)) {
                    onSelectMenuAction($0, item)
                }
            },
            profileIcon: { storagePath, diameter in
                ProfileImageLoader(storagePath: storagePath, diameter: diameter) { image in
                    ProfileIcon(image: image, diameter: diameter)
                }
            }
        )
        .sheet(isPresented: $isPresentingRegister) {
            RegisterHouseworkScreen.make(
                dailyHouseworkList: .makeInitialValue(
                    selectedDate: now,
                    items: [],
                    calendar: calendar
                ),
                step: .dashboard
            )
        }
        .sheet(item: completion) { completion in
            HouseworkCompleteSheet(viewModel: completion)
        }
    }

}

private extension TodayHouseworkSummaryComponent {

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

}
