//
//  HouseworkThanksView.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/11/23.
//

import HometeModel
import HometeUI
import SwiftUI

/// 完了した家事にありがとうを伝えるハーフモーダルの中身
/// - Note: 入力の保持と送る処理は`HouseworkThanksScreen`が受け持つ。`NavigationStack`の中に置かれる前提でツールバーの項目を並べる
public struct HouseworkThanksView: View {

    @FocusState var isShowingKeyboard: Bool

    /// 入力中のメッセージと、すでに送ったありがとう
    @Binding var draft: HouseworkThanksDraft
    let onTapSend: () -> Void

    public init(
        draft: Binding<HouseworkThanksDraft>,
        onTapSend: @escaping () -> Void
    ) {
        _draft = draft
        self.onTapSend = onTapSend
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: .space8) {
                HouseworkCommentInputContent(
                    title: .localized("メッセージ"),
                    placeholder: .localized("ひとこと添えてみませんか（例：助かったよ）"),
                    text: $draft.message,
                    focus: $isShowingKeyboard
                )
                commentLengthLabel()
            }
            .padding(.horizontal, .space16)
            .padding(.top, .space24)
            .padding(.bottom, .space8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .navigationTitle(navigationTitle)
        .inlineNavigationBarTitleDisplayMode()
        .trailingToolbarItem {
            sendThanksButton()
        }
        .onAppear {
            // メッセージを書いてもらうだけの画面なので、開いた直後からキーボードを出しておく
            isShowingKeyboard = true
        }
    }

}

private extension HouseworkThanksView {

    func commentLengthLabel() -> some View {
        Text("\(draft.trimmedMessage.count)/\(HouseworkThanks.commentMaxLength)")
            .font(with: .caption)
            .foregroundStyle(draft.isOverCommentLimit ? .textDestructive : .textSecondary)
            .frame(maxWidth: .infinity, alignment: .trailing)
    }

    func sendThanksButton() -> some View {
        NavigationBarPrimaryActionButton(systemImage: "heart.fill") {
            onTapSend()
        }
        .foregroundStyle(.textOnAccent)
        .accessibilityLabel(submitButtonLabel)
        .disabled(!draft.canSubmit)
    }

}

// MARK: プレゼンテーションロジック

private extension HouseworkThanksView {

    var navigationTitle: LocalizedStringResource {
        if draft.isEditingMessage {
            .localized("メッセージを編集")
        } else if draft.sentThanks != nil {
            .localized("メッセージを添える")
        } else {
            .localized("ありがとうを伝える")
        }
    }

    var submitButtonLabel: LocalizedStringResource {
        if draft.isEditingMessage {
            .localized("メッセージを更新する")
        } else if draft.sentThanks != nil {
            .localized("メッセージを送る")
        } else {
            .localized("ありがとうを伝える")
        }
    }

}

#if DEBUG
#Preview {
    NavigationStack {
        HouseworkThanksView(draft: .constant(.init(sentThanks: nil))) {}
    }
    .setupEnvironmentForPreview()
}

#Preview("HouseworkThanksView_メッセージを添える") {
    NavigationStack {
        HouseworkThanksView(draft: .constant(.init(sentThanks: .init(comment: nil, sentAt: .distantFuture)))) {}
    }
    .setupEnvironmentForPreview()
}

#Preview("HouseworkThanksView_編集") {
    NavigationStack {
        HouseworkThanksView(
            draft: .constant(.init(sentThanks: .init(comment: "いつもありがとう！", sentAt: .distantFuture)))
        ) {}
    }
    .setupEnvironmentForPreview()
}
#endif
