//
//  HouseworkMemoEditSheet.swift
//  UIPackage
//

import Foundation
import HometeAppCore
import HometeModel
import SwiftUI

public extension HouseworkMemoEditViewModel {

    /// iOSの画面から編集シートを開くときに作る。追加するチェックリストの項目のIDはUUIDにする
    /// - Parameters:
    ///   - memo: 編集前のメモ。新しく書く場合は`nil`
    ///   - isPremium: プレミアムプランを購読中か
    ///   - onFinish: 保存・キャンセルの結果。呼び出し側はシートを閉じ（`nil`にする）、保存なら自分の入力へ反映する
    static func make(
        memo: HouseworkMemo?,
        isPremium: Bool,
        onFinish: @escaping @MainActor (Outcome) -> Void
    ) -> HouseworkMemoEditViewModel {
        HouseworkMemoEditViewModel(
            memo: memo,
            isPremium: isPremium,
            makeItemId: { UUID().uuidString },
            onFinish: onFinish
        )
    }

}

public extension View {

    /// 家事メモの編集シートを出す
    ///
    /// シートを出しているかは、呼び出し側が持つViewModelの有無で決める。下へのスワイプで閉じたら、ViewModelを閉じてから`nil`にする。
    /// - Parameter viewModel: 出しているシートのViewModel。出していなければ`nil`
    func houseworkMemoEditSheet(_ viewModel: Binding<HouseworkMemoEditViewModel?>) -> some View {
        sheet(item: closingOnDismiss(viewModel)) { presented in
            HouseworkMemoEditScreen(viewModel: presented)
        }
    }

}

private extension View {

    func closingOnDismiss(_ viewModel: Binding<HouseworkMemoEditViewModel?>) -> Binding<HouseworkMemoEditViewModel?> {
        .init(
            get: { viewModel.wrappedValue },
            set: { newValue in
                if newValue == nil {
                    viewModel.wrappedValue?.close()
                }
                viewModel.wrappedValue = newValue
            }
        )
    }

}
