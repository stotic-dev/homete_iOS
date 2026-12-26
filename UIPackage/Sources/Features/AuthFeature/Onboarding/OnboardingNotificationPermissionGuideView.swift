//
//  OnboardingNotificationPermissionGuideView.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HometeUI
import SwiftUI

/// オンボーディングでプッシュ通知の役割を説明し、権限リクエストのダイアログを出す画面
///
/// 状態と権限のリクエストは`OnboardingNotificationGuideViewModel`が持ち、このViewはつなぐだけにする
struct OnboardingNotificationPermissionGuideView: View {

    let viewModel: OnboardingNotificationGuideViewModel

    var body: some View {
        NotificationPermissionGuideView {
            viewModel.send(.skipTapped)
        } onTapEnableNotificationButton: {
            viewModel.send(.enableTapped)
        }
        .trackScreenView(.onboardingNotificationPermission)
    }

}
