//
//  CohabitantJoinFailureView.swift
//  LocalPackage
//

import HometeModel
import HometeUI
import SwiftUI

/// 招待リンクからのグループ参加に失敗した理由を伝えるView
public struct CohabitantJoinFailureView: View {

    let failure: CohabitantJoinFailure
    let onTapClose: () -> Void

    public init(
        failure: CohabitantJoinFailure,
        onTapClose: @escaping () -> Void
    ) {
        self.failure = failure
        self.onTapClose = onTapClose
    }

    public var body: some View {
        VStack(spacing: .space16) {
            Text(title)
                .font(with: .headLineL)
            Text(message)
                .font(with: .body)
            Spacer()
            Button {
                onTapClose()
            } label: {
                Text("閉じる", bundle: #bundle)
                    .frame(maxWidth: .infinity)
            }
            .primaryButtonStyle()
        }
    }

}

private extension CohabitantJoinFailureView {

    var title: LocalizedStringResource {
        switch failure {
        case .invalidLink:
            .localized("招待リンクが無効です")

        case .expired:
            .localized("招待リンクの有効期限が切れています")

        case .alreadyJoined:
            .localized("すでにグループに参加しています")

        case .offline, .unknown:
            .localized("グループに参加できませんでした")
        }
    }

    var message: LocalizedStringResource {
        switch failure {
        case .invalidLink:
            .localized("招待した方に、新しい招待リンクを送ってもらってください。")

        case .expired:
            .localized("招待リンクは発行から24時間で期限が切れます。招待した方に、新しい招待リンクを送ってもらってください。")

        case .alreadyJoined:
            .localized("別のグループに参加中のため、この招待では参加できません。")

        case .offline:
            .localized("オフラインです。インターネットにつながってから、もう一度お試しください。")

        case .unknown:
            .localized("通信状態をご確認のうえ、もう一度お試しください。")
        }
    }

}

#Preview("CohabitantJoinFailureView_有効期限切れ") {
    CohabitantJoinFailureView(failure: .expired) {}
}

#Preview("CohabitantJoinFailureView_参加済み") {
    CohabitantJoinFailureView(failure: .alreadyJoined) {}
}

#Preview("CohabitantJoinFailureView_オフライン") {
    CohabitantJoinFailureView(failure: .offline) {}
}
