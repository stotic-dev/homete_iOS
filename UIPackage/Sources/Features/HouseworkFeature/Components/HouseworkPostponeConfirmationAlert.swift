//
//  HouseworkPostponeConfirmationAlert.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import HouseworkFeatureUI
import SwiftUI

/// 家事を別の日へまわす前の確認のアラートの見た目。了承されたことを返すだけで、まわさない
///
/// クイックアクションのメニュー（`.contextMenu`の中）からはアラートを出せないため、メニューを置いた画面に付ける。
/// 家事ボード・ダッシュボード・未完了の家事・家事詳細のどこから確かめても同じ文言にするため、1つのModifierにまとめている。
/// まわす処理は画面のViewModelが受け持つ
struct PostponeConfirmationAlertContent: ViewModifier {

    @Environment(\.calendar) var calendar
    @Environment(\.locale) var locale
    @Environment(\.timeZone) var timeZone

    /// 最後に出した確認の理由。閉じている途中に`confirmation`が`nil`になっても、タイトルを変えないために持つ
    @State var lastReason: HouseworkPostponeConfirmation.Reason?

    let confirmation: HouseworkPostponeConfirmation?
    let onConfirm: (HouseworkPostponeConfirmation) -> Void
    /// 了承・キャンセルのどちらで閉じても呼ぶ
    let onDismiss: () -> Void

    func body(content: Content) -> some View {
        content
            .alert(
                title,
                isPresented: isPresented,
                presenting: confirmation
            ) { confirmation in
                Button(confirmButtonTitle(confirmation.reason)) {
                    onConfirm(confirmation)
                }
                Button(.localized("キャンセル"), role: .cancel) {}
            } message: { confirmation in
                Text(message(confirmation))
            }
            .onChange(of: confirmation) {
                if let confirmation {
                    lastReason = confirmation.reason
                }
            }
    }

}

private extension PostponeConfirmationAlertContent {

    var isPresented: Binding<Bool> {
        .init(
            get: { confirmation != nil },
            set: { isPresented in
                if !isPresented {
                    onDismiss()
                }
            }
        )
    }

    var title: LocalizedStringResource {
        switch confirmation?.reason ?? lastReason {
        case .merge:
            .localized("まとめてまわしますか？")

        case .sameTitle, nil:
            .localized("このまままわしますか？")

        case .leavesImages:
            .localized("画像を残さずにまわしますか？")
        }
    }

    func confirmButtonTitle(_ reason: HouseworkPostponeConfirmation.Reason) -> LocalizedStringResource {
        switch reason {
        case .merge:
            .localized("まとめる")

        case .sameTitle, .leavesImages:
            .localized("まわす")
        }
    }

    func message(_ confirmation: HouseworkPostponeConfirmation) -> LocalizedStringResource {
        let dateText = destinationText(confirmation.destination)
        let title = confirmation.item.title
        switch confirmation.reason {
        case .merge:
            return .localized("\(dateText)にも「\(title)」があるので、その日の分にまとめます。")

        case .sameTitle:
            return .localized("\(dateText)には「\(title)」がすでにあります。")

        case .leavesImages:
            return .localized("「\(title)」に添えた画像は、\(dateText)の家事には引き継がれず、見られなくなります。")
        }
    }

    /// 家事の行に出す「12/31から」と同じ書式にする
    func destinationText(_ destination: Date) -> String {
        let format = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: timeZone)
            .month(.defaultDigits)
            .day()
        return destination.formatted(format)
    }

}

public extension View {

    /// 家事を別の日へまわす前の確認のアラートを出す。まわす処理は呼び出し側（画面のViewModel）が受け持つ
    /// - Parameters:
    ///   - confirmation: 確かめる内容。`nil`以外にするとアラートを出す
    ///   - onConfirm: 「まわす」「まとめる」を押したときに呼ぶ
    ///   - onDismiss: 了承・キャンセルのどちらで閉じても呼ぶ
    func houseworkPostponeConfirmation(
        _ confirmation: HouseworkPostponeConfirmation?,
        onConfirm: @escaping (HouseworkPostponeConfirmation) -> Void,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(
            PostponeConfirmationAlertContent(
                confirmation: confirmation,
                onConfirm: onConfirm,
                onDismiss: onDismiss
            )
        )
    }

}
