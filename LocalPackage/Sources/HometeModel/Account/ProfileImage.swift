//
//  ProfileImage.swift
//  LocalPackage
//

/// プロフィール画像の保存先の決まり
///
/// 実体はFirebase Storageの`Account/{userId}/ProfileImages/{imageId}.jpg`に置き、
/// 参照（パス）だけを`Account.profileImageStoragePath`に持たせる。
/// 同じパスの内容は変えず、画像を変えるたびに新しいIDで上げる（家事の画像と同じ考え方。doc/adr/0067）。
public enum ProfileImage {

    /// 画像の保存先
    public static func storagePath(userId: String, imageId: String) -> String {
        "Account/\(userId)/ProfileImages/\(imageId).jpg"
    }

}
