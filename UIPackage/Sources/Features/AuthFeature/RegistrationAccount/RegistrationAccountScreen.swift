//
//  RegistrationAccountScreen.swift
//  LocalPackage
//

import AuthFeatureUI
import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SwiftUI

/// オンボーディングの最初の、ニックネームの登録
///
/// 状態と登録は`RegistrationAccountViewModel`が持ち、このViewはつなぐだけにする
struct RegistrationAccountScreen: View {

    let viewModel: RegistrationAccountViewModel

    var body: some View {
        RegistrationAccountView { userName in
            viewModel.send(.registerTapped(userName))
        }
        .fullScreenLoadingIndicator(isLoading: viewModel.state.isLoading)
        .trackScreenView(.registrationAccount)
    }

}
