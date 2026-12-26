//
//  OnDismantleModifier.swift
//  UIPackage
//

import SwiftUI

public extension View {

    /// 画面を破棄したとき（親が画面を取り除き、`@State`を手放したとき）だけ`action`を呼ぶ
    ///
    /// `onDisappear`は、詳細をpushしたときや、上にシート・全画面を重ねたとき（横向きのiPhoneではシートも全画面になる）にも呼ばれる。
    /// 一時的に覆われただけで画面のViewModelを閉じると、戻ってきても操作を受け付けなくなるため、閉じる処理はこちらで行う
    func onDismantle(perform action: @escaping @MainActor () -> Void) -> some View {
        modifier(OnDismantleModifier(action: action))
    }

}

private struct OnDismantleModifier: ViewModifier {

    /// 画面と同じだけ生きる。画面を破棄すると`@State`ごと手放され、`deinit`で`action`を呼ぶ
    @State private var observer = DismantleObserver()
    let action: @MainActor () -> Void

    func body(content: Content) -> some View {
        content
            .onAppear {
                observer.action = action
            }
    }

}

@MainActor
private final class DismantleObserver {

    var action: (@MainActor () -> Void)?

    isolated deinit {
        action?()
    }

}
