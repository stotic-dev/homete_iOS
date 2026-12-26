//
//  EncouragementCommentComponent.swift
//  LocalPackage
//

import HomeFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeModel
import HometeUI
import HouseworkFeature
import HouseworkFeatureUI
import SwiftUI

/// ダッシュボードの励ましのカード
///
/// 出すもの・出した回数の記録は`EncouragementCommentViewModel`が持つ。
/// ホームが出た・アプリに戻った・出すものが変わったことをViewModelへ伝え、ありがとうの一覧へのpushだけをここで行う
struct EncouragementCommentComponent: View {

    @Environment(\.registeredContentNavigationPath) var navigationPath
    @Environment(\.scenePhase) var scenePhase

    /// ダッシュボードのViewModel（`DashboardViewModel.encouragement`）。画面の外から決まる値はダッシュボードが渡す
    let viewModel: EncouragementCommentViewModel

    var body: some View {
        EncouragementCommentCard(
            leadMessage: viewModel.leadMessage,
            comment: viewModel.comment,
            receivedThanks: viewModel.shownReceivedThanks,
            onTapThanks: {
                viewModel.send(.thanksTapped)
                navigationPath.push(.thanksTargetList)
            },
            onTapPastThanks: {
                viewModel.send(.pastThanksTapped)
                navigationPath.push(.pastThanksTargetList)
            },
            onTapDismissReceivedThanks: {
                withAnimation {
                    viewModel.send(.receivedThanksDismissed)
                }
            },
            onRate: { viewModel.send(.commentRated($0)) }
        )
        .onAppear {
            viewModel.send(.appeared)
        }
        // 別のタブ・pushした先へ移ったら、隠れている間に生成を終えても出したことにしない
        .onDisappear {
            viewModel.send(.disappeared)
        }
        // アプリに戻ってきたときも、ホームが出たものとして扱う
        .onChange(of: scenePhase) { _, newValue in
            switch newValue {
            case .background:
                viewModel.send(.enteredBackground)

            case .active:
                viewModel.send(.becameActive)

            default:
                break
            }
        }
        // 届いたありがとう・過去の促しは実際に出したときだけ数え、出すコメントの種類が変わったら分析イベントを送る
        .onChange(of: viewModel.displayTrigger) {
            viewModel.send(.displayChanged)
        }
        .task(id: viewModel.commentUpdateTrigger) {
            await viewModel.updateComment()
        }
    }

}
