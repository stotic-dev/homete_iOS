//
//  HouseworkTemplateItemDetailScreen.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import HometeDomainUI
import HouseworkTemplateFeatureUI
import SwiftUI

/// テンプレートの家事の詳細画面（テンプレートからpushで開く）
///
/// 表示する家事と操作は`HouseworkTemplateViewModel`が持ち、ここでは受け取った内容を出して操作を返すだけにする
struct HouseworkTemplateItemDetailScreen: View {

    let detail: HouseworkTemplateViewModel.Detail
    let onTapEdit: () -> Void
    let onTapDelete: () -> Void

    var body: some View {
        HouseworkTemplateItemDetailView(
            item: detail.item,
            recurrence: detail.recurrence,
            onTapEdit: onTapEdit,
            onTapDelete: onTapDelete
        )
        .trackScreenView(.houseworkTemplateDetail)
    }

}
