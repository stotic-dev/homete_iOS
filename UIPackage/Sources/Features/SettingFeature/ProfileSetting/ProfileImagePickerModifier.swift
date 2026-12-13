//
//  ProfileImagePickerModifier.swift
//  LocalPackage
//

import HometeAppCore
import HometeDomain
import PhotosUI
import SwiftUI

extension View {

    /// プロフィール画像にする写真を、フォトライブラリから1枚選ぶ画面を出す
    /// - Parameters:
    ///   - isPresented: 出しているか。閉じると`false`に戻す
    ///   - onPick: 写真を選んだとき。キャンセルしたときは呼ばない
    func profileImagePicker(
        isPresented: Binding<Bool>,
        onPick: @escaping (PickedProfileImage) -> Void
    ) -> some View {
        modifier(ProfileImagePickerModifier(isPresented: isPresented, onPick: onPick))
    }

}

private struct ProfileImagePickerModifier: ViewModifier {

    @Binding var isPresented: Bool
    let onPick: (PickedProfileImage) -> Void

    @State var selectedItem: PhotosPickerItem?

    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: $isPresented, selection: $selectedItem, matching: .images)
            .onChange(of: selectedItem) { _, item in
                picked(item)
            }
    }

}

// MARK: - プレゼンテーションロジック

private extension ProfileImagePickerModifier {

    func picked(_ item: PhotosPickerItem?) {
        guard let item else { return }

        // 同じ写真を続けて選んでも変更が伝わるよう、受け取ったら選択を空に戻す
        selectedItem = nil
        onPick(.init {
            // iCloudから取り寄せられないなど、読み込めなかった写真は読めない失敗にする
            guard let original = try await item.loadTransferable(type: Data.self),
                  // 縮小・圧縮・メタデータの除去は家事の画像と同じ（doc/adr/0067）
                  let upload = try await HouseworkImageUpload.make(loading: [{ original }]).first else {
                throw ProfileSettingError.imageUnreadable
            }
            return upload.data
        })
    }

}
