//
//  HouseworkQuickAction+Presentation.swift
//  LocalPackage
//

import HometeModel
import SwiftUI

/// クイックアクションの見せ方
///
/// 文言・SF Symbol名・ボタンロールは表示の属性なので、状態だけを表す`HouseworkQuickAction`本体には
/// 持たせずView層に置く。メニュー・ナビゲーションバーと複数のViewが同じ見せ方を参照するため、
/// それぞれのView内ではなく拡張として切り出している。
public extension HouseworkQuickAction {

    var label: LocalizedStringResource {
        switch self {
        case .complete:
            .localized("完了にする")
        case .request:
            .localized("お願いする…")
        case .remove:
            .localized("やらない")
        case .sendThanks:
            .localized("ありがとう")
        case .addHelper:
            .localized("手伝った人を追加")
        case .redo:
            .localized("もう一度やった")
        case .returnToIncomplete:
            .localized("未完了に戻す")
        case .postponeToTomorrow:
            .localized("明日にまわす")
        case .postponeToToday:
            .localized("今日にまわす")
        }
    }

    /// ありがとうは、家事セルで伝えたかどうかを示すハートと同じ図柄にして、同じ操作だと分かるようにする
    var systemImage: String {
        switch self {
        case .complete:
            "checkmark.circle.fill"
        case .request:
            "hand.raised"
        case .remove:
            "trash"
        case .sendThanks:
            "heart"
        case .addHelper:
            "person.badge.plus"
        case .redo:
            "arrow.clockwise"
        case .returnToIncomplete:
            "arrow.uturn.backward"
        case .postponeToTomorrow, .postponeToToday:
            "arrow.turn.down.right"
        }
    }

    var role: ButtonRole? {
        switch self {
        case .remove:
            .destructive
        case .complete, .request, .sendThanks, .addHelper, .redo, .returnToIncomplete, .postponeToTomorrow,
             .postponeToToday:
            nil
        }
    }

}
