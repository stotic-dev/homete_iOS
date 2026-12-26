//
//  InquiryListScreen.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SettingFeatureUI
import SwiftUI

/// 問い合わせの一覧画面
///
/// 設定画面と同じ`InquiryListStore`を使い、ここでの取得結果を導線のバッジにも反映する。
struct InquiryListScreen: View {

    @Environment(InquiryListStore.self) var inquiryListStore
    @Environment(\.pushSettingDestination) var pushDestination
    @Environment(\.appDependencies.inquiryClient) var inquiryClient

    var body: some View {
        InquiryListContentScreen(viewModel: InquiryListViewModel(
            inquiryListStore: inquiryListStore,
            makeCreationStore: { [inquiryClient] in InquiryCreationStore(inquiryClient: inquiryClient) },
            openDetail: { [pushDestination] inquiryId in pushDestination(.inquiryDetail(inquiryId: inquiryId)) },
            tasks: TaskTracker()
        ))
    }

}

/// ViewModelを持ち、問い合わせの一覧を描く
private struct InquiryListContentScreen: View {

    @State var viewModel: InquiryListViewModel

    var body: some View {
        InquiryListView(
            state: viewModel.state.list,
            onTapCreate: { viewModel.send(.createTapped) },
            onTapInquiry: { inquiry in viewModel.send(.inquiryTapped(id: inquiry.id)) },
            onReachEnd: { viewModel.send(.endReached) },
            onRefresh: { await viewModel.pullToRefresh() },
            onTapRetry: { viewModel.send(.retryTapped) }
        )
        .onAppear {
            viewModel.send(.appeared)
        }
        .sheet(item: creation) { creation in
            InquiryCreationScreen(viewModel: creation)
        }
        .trackScreenView(.inquiryList)
    }

    var creation: Binding<InquiryCreationViewModel?> {
        Binding {
            viewModel.creation
        } set: { creation in
            if creation == nil {
                viewModel.send(.creationDismissed)
            }
        }
    }

}
