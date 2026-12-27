//
//  DomainErrorAlertContent.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/11/11.
//

import HometeModel
import SwiftUI

public struct DomainErrorAlertContent: Sendable {

    public var isPresenting = false
    public let error: DomainError?

    public init(isPresenting: Bool = false, error: DomainError?) {
        self.isPresenting = isPresenting
        self.error = error
    }

    public var hasError: Bool {
        error != nil
    }

    public var errorMessage: LocalizedStringResource? {
        switch error {
        case .failAuth:
            .localized("認証に失敗しました。再度サインインをお試しください。")

        case .noNetwork:
            .localized("通信に失敗しました")

        case .offline:
            .localized("オフラインです。インターネットにつながってから、もう一度お試しください。")

        case .accountNotFound:
            .localized("アカウント情報を確認できませんでした。アプリを再起動して、もう一度お試しください。")

        case .houseworkChangedByOther:
            .localized("同居人が先にこの家事を変更しました。最新の状態を確認して、もう一度お試しください。")

        case .houseworkAlreadyRegistered:
            .localized("同居人が先にこの家事を登録しました。最新の状態を確認して、もう一度お試しください。")

        case .houseworkNotSavedYet:
            .localized("この家事を保存しています。少し待ってから、もう一度お試しください。")

        case .other:
            .localized("不明のエラーが発生しました")

        default:
            nil
        }
    }

    public static let initial = DomainErrorAlertContent(isPresenting: false, error: nil)

}

public extension DomainErrorAlertContent {

    init(error: any Error) {
        isPresenting = true
        self.error = .make(error)
    }

}
