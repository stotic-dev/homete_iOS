//
//  DebugMenuView.swift
//  LocalPackage
//

#if DEBUG

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SettingFeatureUI
import SwiftUI

/// 実機で再現しづらいフローを直接呼び出すためのデバッグ画面
/// - Note: DEBUGビルド限定。本番ビルドには含まれない
struct DebugMenuView: View {

    @Environment(\.appDependencies) var appDependencies
    @Environment(AccountAuthStore.self) var accountAuthStore
    /// 設定画面はタブの画面から開くため、通常は必ず注入されている
    @Environment(RegistrationTutorialStore.self) var registrationTutorialStore: RegistrationTutorialStore?

    var body: some View {
        DebugMenuContentView(viewModel: DebugMenuViewModel(dependencies: .init(
            appDependencies: appDependencies,
            deleteAccount: { [accountAuthStore] in try await accountAuthStore.deleteAccount() },
            startRegistrationTutorial: { [registrationTutorialStore] in await registrationTutorialStore?.start() },
            now: { .now }
        )))
    }

}

/// ViewModelを持ち、デバッグメニューを描く
private struct DebugMenuContentView: View {

    @Environment(\.routeResolver) var router
    @State var viewModel: DebugMenuViewModel

    var body: some View {
        List {
            Section(.localized("オンボーディング")) {
                Button(.localized("アカウント登録からPaywallまでを表示")) {
                    viewModel.send(.coverTapped(.onboarding))
                }
                Text("ダミーのアカウント・購読情報で動作します。実際のアカウント情報や購読状態は変更されません。", bundle: #bundle)
                    .font(with: .caption)
                    .foregroundStyle(.textSecondary)
                Button(.localized("退会して、はじめから試す"), role: .destructive) {
                    viewModel.send(.resetAllDataTapped)
                }
                Text("""
                退会して、サーバーと端末に残したデータをすべて消します。2人以下のグループに参加していれば、グループごと消えます。\
                消し終えると説明画面に戻り、オンボーディングをはじめから試せます。

                Appleでサインインしているときは、退会の前にもう一度サインインを求められます。
                """, bundle: #bundle)
                    .font(with: .caption)
                    .foregroundStyle(.textSecondary)
            }
            Section(.localized("同居人の登録")) {
                Button(.localized("P2P登録を試す")) {
                    viewModel.send(.coverTapped(.cohabitantRegistration))
                }
                Text("複数の端末でこの画面を開くと、実際のP2P通信で登録を最後まで試せます。グループの作成と同居人IDの保存はモックのため、今のグループや登録状態は変わりません。", bundle: #bundle)
                    .font(with: .caption)
                    .foregroundStyle(.textSecondary)
            }
            Section(.localized("チュートリアル")) {
                Button(.localized("グループ登録直後のチュートリアルを表示")) {
                    viewModel.send(.registrationTutorialTapped)
                }
                Text("設定画面を閉じると、タブの画面に重ねて表示されます。最後まで見るか閉じるまで、アプリを起動し直しても表示されます。", bundle: #bundle)
                    .font(with: .caption)
                    .foregroundStyle(.textSecondary)
                Button(.localized("画面ごとのチュートリアルの記録を消す"), role: .destructive) {
                    viewModel.send(.resetScreenTutorialsTapped)
                }
                Text("家事登録シートと家事テンプレート画面を次に開いたときに、チュートリアルがもう一度表示されます。", bundle: #bundle)
                    .font(with: .caption)
                    .foregroundStyle(.textSecondary)
            }
            Section(.localized("Live Activity")) {
                Button(.localized("ありがとうを促すLive Activityを開始")) {
                    viewModel.send(.startLiveActivityTapped)
                }
                Button(.localized("表示中のLive Activityを終了"), role: .destructive) {
                    viewModel.send(.endLiveActivityTapped)
                }
                Text("""
                本番では21:00にサーバーから開始されるLive Activityを、この端末だけで開始します。\
                ロック画面とDynamic Islandの見た目、タップしたときの画面遷移を確かめられます。\
                自動では終わらないため、確認が済んだら終了してください。
                """, bundle: #bundle)
                    .font(with: .caption)
                    .foregroundStyle(.textSecondary)
            }
            Section(.localized("課金")) {
                Button(.localized("Paywallを表示")) {
                    viewModel.send(.coverTapped(.paywall))
                }
            }
            Section(.localized("アプリ評価")) {
                appReviewStateContent
                Button(.localized("課金で出せる状態にする")) {
                    viewModel.send(.prepareAppReviewTapped(.purchase))
                }
                Button(.localized("ありがとう10回で出せる状態にする")) {
                    viewModel.send(.prepareAppReviewTapped(.thanksCount))
                }
                Button(.localized("使い始めて2週間後のありがとうで出せる状態にする")) {
                    viewModel.send(.prepareAppReviewTapped(.thanksAfterTwoWeeks))
                }
                Button(.localized("記録をリセット"), role: .destructive) {
                    viewModel.send(.resetAppReviewTapped)
                }
                Text("""
                状態を整えた後、無料プランから課金するか、同居人からありがとうを受け取ると、評価ダイアログが出ます。\
                ありがとうは、ボタンを押した後に新しく受け取ったものだけを数えます。

                「記録をリセット」は、今日から使い始めた状態に戻します。
                """, bundle: #bundle)
                    .font(with: .caption)
                    .foregroundStyle(.textSecondary)
            }
            Section(.localized("ログイン情報の失効")) {
                Button(.localized("失効させる（アプリはこのまま）")) {
                    viewModel.send(.revokeTapped)
                }
                Button(.localized("失効させて、すぐにトークンを取り直す")) {
                    viewModel.send(.revokeAndRefreshTapped)
                }
                Text("""
                サーバー側で自分のログイン情報を失効させます。STG環境限定で、本番では動きません。

                「アプリはこのまま」を選んだ後にアプリを終了して起動し直すと、起動直後に自動サインアウトされる状況を再現できます。\
                「すぐにトークンを取り直す」を選ぶと、その場でログイン画面に戻ります。

                どちらの場合も、もう一度ログインすればそのまま使えるようになります。
                """)
                .font(with: .caption)
                .foregroundStyle(.textSecondary)
            }
        }
        .alert(.localized("退会して、すべてのデータを消しますか？"), isPresented: isPresentingAlert(.resetConfirm)) {
            Button(.localized("消す"), role: .destructive) {
                viewModel.send(.resetConfirmed)
            }
        } message: {
            Text("消したデータは元に戻せません。", bundle: #bundle)
        }
        .alert(.localized("データを消せませんでした"), isPresented: isPresenting(resetFailureMessage)) {
            Button("OK") {}
        } message: {
            Text(resetFailureMessage ?? "")
        }
        .alert(.localized("Live Activityを開始できませんでした"), isPresented: isPresenting(liveActivityFailureMessage)) {
            Button("OK") {}
        } message: {
            Text(liveActivityFailureMessage ?? "")
        }
        .fullScreenLoadingIndicator(isLoading: viewModel.state.isResetting)
        .alert(.localized("ログイン情報の失効"), isPresented: isPresenting(revokeResultMessage)) {
            Button("OK") {}
        } message: {
            Text(revokeResultMessage ?? "")
        }
        .navigationTitle(.localized("デバッグメニュー"))
        .inlineNavigationBarTitleDisplayMode()
        .softTopScrollEdgeEffect()
        .fullScreenCoverOnIOS(isPresented: isPresentingCover(.onboarding)) {
            router.resolve(.debugOnboarding)
        }
        .fullScreenCoverOnIOS(isPresented: isPresentingCover(.paywall)) {
            router.resolve(.paywall(step: nil))
        }
        .fullScreenCoverOnIOS(isPresented: isPresentingCover(.cohabitantRegistration)) {
            router.resolve(.debugCohabitantRegistration)
        }
        .onAppear {
            viewModel.send(.appeared)
        }
    }

}

// MARK: - アプリ評価

private extension DebugMenuContentView {

    @ViewBuilder
    var appReviewStateContent: some View {
        if let appReviewState = viewModel.state.appReviewState {
            LabeledContent {
                Text("\(appReviewState.receivedThanksCount)回", bundle: #bundle)
            } label: {
                Text("受け取ったありがとう", bundle: #bundle)
            }
            LabeledContent {
                Text(appReviewState.startedAt, format: .dateTime.year().month().day())
            } label: {
                Text("使い始めた日", bundle: #bundle)
            }
            LabeledContent {
                Text(requestedTriggersText(appReviewState.requestedTriggers))
            } label: {
                Text("使ったきっかけ", bundle: #bundle)
            }
            LabeledContent {
                if let lastRequestedAt = appReviewState.lastRequestedAt {
                    Text(lastRequestedAt, format: .dateTime)
                } else {
                    Text("なし", bundle: #bundle)
                }
            } label: {
                Text("最後のリクエスト", bundle: #bundle)
            }
        } else {
            Text("まだ記録がありません。ホーム画面を開くと記録が始まります。", bundle: #bundle)
        }
    }

    func requestedTriggersText(_ triggers: Set<AppReviewTrigger>) -> String {
        let labels: [LocalizedStringResource] = [
            triggers.contains(.purchase) ? .localized("課金") : nil,
            triggers.contains(.thanksCount) ? .localized("ありがとう10回") : nil,
            triggers.contains(.thanksAfterTwoWeeks) ? .localized("2週間後のありがとう") : nil,
        ].compactMap(\.self)
        return labels.isEmpty
            ? LocalizedStringResource.localized("なし").resolved()
            : labels.map { $0.resolved() }.joined(separator: "、")
    }

}

// MARK: - プレゼンテーションロジック

private extension DebugMenuContentView {

    var resetFailureMessage: String? {
        guard case let .resetFailed(message) = viewModel.state.alert else { return nil }
        return message
    }

    var liveActivityFailureMessage: String? {
        guard case let .liveActivityFailed(message) = viewModel.state.alert else { return nil }
        return message
    }

    var revokeResultMessage: String? {
        guard case let .revokeResult(result) = viewModel.state.alert else { return nil }
        return switch result {
        case .revoked:
            "失効させました。アプリを終了して起動し直すと、起動直後の自動サインアウトを再現できます。"

        case let .revokeFailed(message):
            "失効に失敗しました: \(message)"

        case .refreshSucceeded:
            "トークンの取り直しが成功してしまいました。失効が反映されていない可能性があります。"

        case .refreshFailed:
            "失効させ、トークンの取り直しに失敗しました。ログイン画面に戻ります。"
        }
    }

    func isPresentingAlert(_ alert: DebugMenuViewModel.Alert) -> Binding<Bool> {
        isPresenting(viewModel.state.alert == alert ? alert : nil)
    }

    /// `value`があるあいだアラートを出し、閉じたら`alertDismissed`を送る
    func isPresenting(_ value: (some Any)?) -> Binding<Bool> {
        .init(
            get: { value != nil },
            set: { isPresenting in
                if !isPresenting {
                    viewModel.send(.alertDismissed)
                }
            }
        )
    }

    func isPresentingCover(_ cover: DebugMenuViewModel.Cover) -> Binding<Bool> {
        .init(
            get: { viewModel.state.cover == cover },
            set: { isPresenting in
                if !isPresenting {
                    viewModel.send(.coverDismissed)
                }
            }
        )
    }

}
#endif
