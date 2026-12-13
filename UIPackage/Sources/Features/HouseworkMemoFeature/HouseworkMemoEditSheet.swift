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

    /// 家事メモの編集シートを、開く元の画面のViewModelが持つシートとして出す
    ///
    /// 閉じる判断は親のViewModelに任せる。下へのスワイプで閉じたら`onDismiss`を呼ぶだけで、シートのViewModelは閉じない。
    /// - Parameters:
    ///   - viewModel: 親のViewModelが出しているシートのViewModel。出していなければ`nil`
    ///   - onDismiss: 下へのスワイプで閉じたときに呼ぶ。親のViewModelへ伝える
    func houseworkMemoEditSheet(
        _ viewModel: HouseworkMemoEditViewModel?,
        onDismiss: @escaping () -> Void
    ) -> some View {
        sheet(
            item: .init(
                get: { viewModel },
                set: { newValue in
                    if newValue == nil {
                        onDismiss()
                    }
                }
            )
        ) { presented in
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
