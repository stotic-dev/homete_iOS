//
//  UserNameInputTextField.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/12/27.
//

import HometeModel
import HometeResources
import SwiftUI

/// ユーザー名の入力欄。上限の文字数（`UserName`）までの残りと、超えたときの案内を出す
///
/// アカウント登録とプロフィール設定で同じ入力のルールにするため、共通の部品にしている
public struct UserNameInputTextField: View {

    @Binding var userName: UserName

    public init(
        userName: Binding<UserName>
    ) {
        _userName = userName
    }

    public var body: some View {
        VStack(spacing: .space16) {
            HStack(spacing: .space8) {
                TextField(text: $userName.value) {
                    Text("例：たろう", bundle: #bundle)
                }
                .font(with: .body)
                Button {
                    userName.value = ""
                } label: {
                    Image(systemName: "xmark.circle")
                        .foregroundStyle(.textPrimary)
                }
            }
            .padding(.horizontal, .space16)
            .padding(.vertical, .space24)
            .background {
                RoundedRectangle(radius: .radius20)
                    .fill(.backgroundCard)
            }
            ZStack {
                if userName.isOverLimitCharacters {
                    Text("10文字以内で入力してください", bundle: #bundle)
                        .foregroundStyle(.textDestructive)
                } else {
                    Text("あと\(userName.remainingCharacters)文字", bundle: #bundle)
                }
            }
            .font(with: .body)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

}

#Preview("UserNameInputTextField_入力値なし", traits: .sizeThatFitsLayout) {
    UserNameInputTextField(userName: .constant(.init(value: "")))
        .padding(.space16)
        .background(.backgroundScreen)
}

#Preview("UserNameInputTextField_10文字入力", traits: .sizeThatFitsLayout) {
    UserNameInputTextField(userName: .constant(.init(value: "hogehogeho")))
        .padding(.space16)
        .background(.backgroundScreen)
}

#Preview("UserNameInputTextField_10文字以上入力", traits: .sizeThatFitsLayout) {
    UserNameInputTextField(userName: .constant(.init(value: "hogehogehog")))
        .padding(.space16)
        .background(.backgroundScreen)
}
