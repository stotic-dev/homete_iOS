//
//  CohabitantRegistrationScanningStateView.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/08/17.
//

import CohabitantRegistrationFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SwiftUI

/// 相手を探している間の画面。見つかった相手の一覧と、招待リンクの共有を出す
/// - Note: この画面を出している間だけ相手を探す
struct CohabitantRegistrationScanningStateView: View {

    /// メンバーを探している間の状態
    let scanning: CohabitantRegistrationState.Scanning
    let viewModel: CohabitantRegistrationViewModel

    /// 招待リンクの共有アクション
    /// - Note: 招待リンクを利用できない環境では導線ごと出さないためnilにする
    var inviteAction: (() -> Void)? {
        guard viewModel.isInvitationAvailable else { return nil }
        return { viewModel.send(.inviteTapped) }
    }

    var body: some View {
        let connectedPeers = viewModel.state.registration?.connectedPeers ?? []
        ZStack {
            if connectedPeers.isEmpty {
                CohabitantRegistrationInitialStateView(onTapInvite: inviteAction)
                    .transition(.opacity)
            } else {
                CohabitantRegistrationPeersListView(
                    connectedPeers: connectedPeers,
                    confirmedPeers: scanning.confirmedPeers,
                    isConfirmed: scanning.isConfirmed
                ) { isOK in
                    viewModel.send(.membersConfirmed(isOK: isOK))
                }
                .transition(.opacity)
            }
        }
        .animation(.spring, value: connectedPeers.isEmpty)
        .shareSheet(
            item: sharingInvitation,
            text: CohabitantInvitation.shareMessage,
            url: \.url
        ) { invitation, isCompleted in
            viewModel.send(.shareSheetFinished(invitation, isCompleted: isCompleted))
        }
        .onAppear {
            viewModel.send(.scanningAppeared)
        }
        .onDisappear {
            viewModel.send(.scanningDisappeared)
        }
    }

    var sharingInvitation: Binding<CohabitantInvitation?> {
        .init(
            get: { viewModel.state.sharingInvitation },
            set: { newValue in
                guard newValue == nil else { return }
                viewModel.send(.shareSheetClosed)
            }
        )
    }

}
