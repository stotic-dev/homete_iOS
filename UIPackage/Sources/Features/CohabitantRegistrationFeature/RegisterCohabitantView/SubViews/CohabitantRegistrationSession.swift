//
//  CohabitantRegistrationSession.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/08/27.
//

import CohabitantRegistrationFeatureUI
import Combine
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SwiftUI

/// 登録の進み具合に応じた画面を出し分けるView
/// - Note: 登録の進め方（遷移・送信・保存）の判断は`CohabitantRegistrationStateMachine`が持ち、
///         セッションの出来事は`CohabitantRegistrationViewModel`がイベントに写す。このViewは状態を描画し、操作を送るだけに留める
struct CohabitantRegistrationSession: View {

    let viewModel: CohabitantRegistrationViewModel

    /// 役割の通知を送り直す間隔
    /// - Note: 相手が登録処理に入る前に送った通知は届かないため、相手からの返答が来るまで送り続ける
    private let roleNotificationTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            switch viewModel.state.registration?.phase {
            case let .scanning(scanning):
                CohabitantRegistrationScanningStateView(scanning: scanning, viewModel: viewModel)
                .transition(.push(from: .trailing))

            case .processing:
                CohabitantRegistrationProcessingView()
                    .transition(.push(from: .trailing))

            case .completed:
                CohabitantCompletionView(
                    title: .localized("登録が完了しました！"),
                    message: .localized("これからは、あなたとパートナーの家事を分担し、協力していくことができます。")
                ) {
                    viewModel.send(.completionCloseTapped)
                }
                .hideNavigationBar()
                .trackScreenView(.cohabitantCompletion)
                .transition(.push(from: .trailing))

            case nil:
                EmptyView()
            }
        }
        .animation(.spring, value: viewModel.state.registration?.phase)
        .cohabitantRegistrationAlert(viewModel: viewModel)
        .onReceive(roleNotificationTimer) { _ in
            viewModel.send(.tick)
        }
    }

}

private extension View {

    /// 登録処理で発生したエラーのアラート
    /// - Note: アラートを閉じた後の進み方（選び直しに戻す・画面を閉じる）は状態機械が決めるため、
    ///         ここでは閉じたことだけを伝える
    func cohabitantRegistrationAlert(viewModel: CohabitantRegistrationViewModel) -> some View {
        let alert = viewModel.state.registration?.alert
        return self.alert(
            alert?.title ?? "",
            isPresented: .init(
                get: { alert != nil },
                set: { isPresented in
                    guard !isPresented else { return }
                    viewModel.send(.registrationAlertDismissed)
                }
            )
        ) {
            Button("OK") {}
        } message: {
            if let message = alert?.message {
                Text(message)
            }
        }
    }

}

private extension CohabitantRegistrationState.Alert {

    var title: LocalizedStringResource {
        switch self {
        case .rejectedByPeer:
            .localized("通信中のメンバーがキャンセルしました")

        case .sendFailed, .connectionError:
            .localized("接続エラー")

        case .registrationFailed:
            .localized("登録に失敗しました")

        case .outdatedPeer:
            .localized("相手のアプリのアップデートが必要です")
        }
    }

    var message: LocalizedStringResource? {
        switch self {
        case .rejectedByPeer:
            nil

        case .sendFailed, .connectionError:
            .localized("もう一度、デバイスを近づけてください")

        case .registrationFailed:
            .localized("通信状態をご確認のうえ、もう一度つなぎ直してください。")

        case .outdatedPeer:
            .localized("相手の端末でアプリを最新バージョンにアップデートしてから、もう一度お試しください。")
        }
    }

}
