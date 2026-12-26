//
//  ProfileImageComponent.swift
//  LocalPackage
//

import HometeDomain
import HometeDomainUI
import HometeUI
import SwiftUI

/// プロフィール画像を保存先から読み込んで、丸く表示する
///
/// 未登録・読み込み中・読み込めなかったときは、既定のアイコンを出す。
/// 同じ保存先の内容は変わらないので、一度読んだ画像は端末のキャッシュから出す（`HouseworkImageClient.fetch`）。
struct ProfileImageComponent: View {

    @Environment(\.appDependencies.houseworkImageClient) var imageClient
    @Environment(\.displayScale) var displayScale

    /// 画像の保存先。未登録なら`nil`
    let storagePath: String?
    let diameter: CGFloat

    @State var image: CGImage?

    var body: some View {
        ProfileIcon(image: image, diameter: diameter)
            .task(id: storagePath) {
                await load()
            }
    }

}

// MARK: - プレゼンテーションロジック

private extension ProfileImageComponent {

    func load() async {
        // 差し替えた・消えたときに、前の画像を出し続けない
        image = nil
        guard let storagePath else { return }
        do {
            let data = try await imageClient.fetch(storagePath)
            // 表示する大きさに合わせて縮小して読み込む。元の大きさのまま展開するとメモリを大きく使うため
            let loaded = await HouseworkImageProcessor.loadImage(
                from: data,
                maxPixelSize: Int(diameter * displayScale)
            )
            // 読んでいる間に保存先が変わったら、新しい保存先の読み込みが出す。前の画像で上書きしない
            guard !Task.isCancelled else { return }
            image = loaded
        } catch is CancellationError {
            return
        } catch {
            print("Failed loading profile image: \(error)")
        }
    }

}
