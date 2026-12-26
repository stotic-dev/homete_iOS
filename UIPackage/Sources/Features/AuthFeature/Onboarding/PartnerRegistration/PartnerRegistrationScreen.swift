//
//  PartnerRegistrationScreen.swift
//  LocalPackage
//

import AuthFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SwiftUI

/// オンボーディングでパートナーを登録する画面
///
/// 状態と招待の発行・共有・クリップボードの読み取りは`PartnerRegistrationViewModel`が持ち、このViewはつなぐだけにする。
/// 招待リンクから来た人（未処理の招待トークンがある人）には、選択肢を出さずに参加確認を出す。
/// 参加確認・P2Pでの登録は別のFeatureの画面なので、`RouteResolver`経由で出す。
struct PartnerRegistrationScreen: View {

    @Environment(\.routeResolver) var router

    let viewModel: PartnerRegistrationViewModel

    var body: some View {
        PartnerRegistrationView(
            isInvitationAvailable: viewModel.isInvitationAvailable,
            isInvitationNotFound: viewModel.state.isInvitationNotFound,
            invitationShareState: invitationShareState,
            onTapInvite: { viewModel.send(.inviteTapped) },
            onTapSentInvitation: { viewModel.send(.sentInvitationTapped) },
            onTapNextAfterShare: { viewModel.send(.nextAfterShareTapped) },
            onTapNearby: { viewModel.send(.nearbyTapped) },
            onTapInvited: { viewModel.send(.invitedTapped) },
            onTapLater: { viewModel.send(.laterTapped) }
        )
        .shareSheet(
            item: sharingInvitation,
            text: CohabitantInvitation.shareMessage,
            url: \.url,
            onFinish: { invitation, isCompleted in
                viewModel.send(.shareSheetFinished(invitation, isCompleted: isCompleted))
            }
        )
        .fullScreenCoverOnIOS(
            isPresented: isPresentedCohabitantRegistration,
            onDismiss: { viewModel.send(.cohabitantRegistrationDismissed) },
            content: { router.resolve(.cohabitantRegistration) }
        )
        // 招待リンクから来た人と、この画面にいる間にリンクを開いた人には、選択肢の代わりに参加確認を出す
        .fullScreenCoverOnIOS(
            isPresented: isPresentedCohabitantJoin,
            onDismiss: { viewModel.send(.cohabitantJoinDismissed) },
            content: {
                if let token = viewModel.pendingInvitationToken {
                    router.resolve(.cohabitantJoin(token: token))
                }
            }
        )
        .fullScreenLoadingIndicator(isLoading: viewModel.state.isLoading)
        .commonError(content: errorContent)
        .trackScreenView(.onboardingPartnerRegistration)
    }

}

// MARK: プレゼンテーションロジック

private extension PartnerRegistrationScreen {

    var invitationShareState: PartnerInvitationShareState {
        if viewModel.state.unconfirmedInvitation != nil {
            .unconfirmed
        } else if viewModel.state.hasSharedInvitation {
            .shared
        } else {
            .notShared
        }
    }

    var sharingInvitation: Binding<CohabitantInvitation?> {
        .init(
            get: { viewModel.state.sharingInvitation },
            set: { invitation in
                if invitation == nil {
                    viewModel.send(.shareSheetClosed)
                }
            }
        )
    }

    var isPresentedCohabitantRegistration: Binding<Bool> {
        .init(
            get: { viewModel.state.isPresentingCohabitantRegistration },
            set: { isPresented in
                if !isPresented {
                    viewModel.send(.cohabitantRegistrationClosed)
                }
            }
        )
    }

    /// 閉じたら未処理のトークンを破棄して、同じ招待で出し直さないようにする
    var isPresentedCohabitantJoin: Binding<Bool> {
        .init(
            get: { viewModel.pendingInvitationToken != nil },
            set: { isPresented in
                if !isPresented {
                    viewModel.send(.cohabitantJoinClosed)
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

}
