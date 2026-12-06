//
//  LoadingIndicator.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/08/09.
//

import SwiftUI
#if canImport(Prefire)
import Prefire
#endif

struct LoadingIndicator: View {

    var body: some View {
        ZStack {
            Color.overlayLoading
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()
            Indicator()
        }
        .ignoresSafeArea()
    }

}

public extension View {

    func fullScreenLoadingIndicator(_ loadingState: LoadingStateStore) -> some View {
        fullScreenLoadingIndicator(isLoading: loadingState.isLoading)
    }

    /// 通信中かどうかを画面のViewModelが持つときに使う
    func fullScreenLoadingIndicator(isLoading: Bool) -> some View {
        ZStack {
            self
            if isLoading {
                LoadingIndicator()
            }
        }
    }

}

#Preview {
    LoadingIndicator()
    #if canImport(Prefire)
        .prefireIgnored()
    #endif
}
