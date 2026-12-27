//
//  LoadErrorView.swift
//  LocalPackage
//

import HometeModel
import SwiftUI

/// Firestoreの監視・取得に失敗した画面で表示する、エラー内容とリトライ導線
public struct LoadErrorView: View {

    let error: DomainError
    let onTapRetry: () -> Void

    public init(error: DomainError, onTapRetry: @escaping () -> Void) {
        self.error = error
        self.onTapRetry = onTapRetry
    }

    public var body: some View {
        VStack(spacing: .space24) {
            VStack(spacing: .space16) {
                HometteView(.puzzled)
                Text("うまく読み込めませんでした", bundle: #bundle)
                    .font(with: .headLineM)
                    .multilineTextAlignment(.center)
                Text(message)
                    .font(with: .body)
                    .foregroundStyle(.textSecondary)
                    .multilineTextAlignment(.center)
            }
            Button {
                onTapRetry()
            } label: {
                Text("もう一度試す", bundle: #bundle)
                    .padding(.vertical, .space8)
                    .frame(maxWidth: .infinity)
            }
            .primaryButtonStyle()
        }
        .padding(.horizontal, .space16)
        // 置かれた画面いっぱいに広げて中央に出す。中身の大きさのままだと、
        // 呼び出し側で付けた画面の地の色が中身の周りにしか塗られない
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

}

private extension LoadErrorView {

    var message: LocalizedStringResource {
        switch error {
        case .noNetwork, .offline:
            .localized("通信状態をご確認のうえ、もう一度お試しください。")

        case .failAuth:
            .localized("認証に失敗しました。再度サインインをお試しください。")

        case .accountNotFound:
            .localized("アカウント情報を確認できませんでした。アプリを再起動して、もう一度お試しください。")

        // 家事の操作の失敗は読み込みでは起きないため、不明なエラーと同じ文言にする
        case .other, .houseworkChangedByOther, .houseworkAlreadyRegistered, .houseworkNotSavedYet:
            .localized("時間をおいて、もう一度お試しください。")
        }
    }

}

#Preview("LoadErrorView_通信エラー") {
    LoadErrorView(error: .noNetwork, onTapRetry: {})
}

#Preview("LoadErrorView_不明なエラー") {
    LoadErrorView(error: .other, onTapRetry: {})
}
