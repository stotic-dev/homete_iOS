//
//  AppIntrospector+HouseworkDetailImage.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// 家事詳細の画像の欄と、そこから開く画面の状態・操作
///
/// ここではActionへ渡すだけにし、判断は`HouseworkDetailImageViewModel`に任せる。
/// 拡大表示の画面は、消す前の確認と通信中・エラーの表示をまだ自分で持つため、閉じる操作だけを並べる。
extension AppIntrospector {

    static let houseworkDetailImageActionNames: Set<String> = [
        "addImage", "openImage", "pickImages", "takePhoto", "cancel", "closeImageAlert", "dismissImageError",
    ]

    /// 画像の欄から開いた画面。出していなければ`nil`
    func houseworkDetailImageScreen(_ image: HouseworkDetailImageViewModel) -> ScreenName? {
        if image.state.pickSource != nil {
            return .houseworkImagePicker
        }
        if image.state.viewerImageId != nil {
            return .houseworkImageViewer
        }
        return nil
    }

    /// 画像の欄から開いた画面・ペイウォール・アラートを出している間の操作。出していなければ空
    func houseworkDetailImageModalActions(
        _ image: HouseworkDetailImageViewModel,
        host: any HouseworkDetailHosting
    ) -> [AvailableAction] {
        let state = image.state
        if let source = state.pickSource {
            return imagePickerActions(source, image: image, host: host)
        }
        if state.viewerImageId != nil {
            return [
                AvailableAction("close", summary: "拡大表示の閉じるボタンを押す") { _ in
                    image.send(.viewerDismissed)
                },
            ]
        }
        if state.isPresentedPaywall {
            return [
                AvailableAction("closePaywall", summary: "ペイウォールを閉じる") { _ in
                    image.send(.paywallDismissed)
                },
            ]
        }
        if state.imageError != nil {
            return [
                AvailableAction("closeImageAlert", summary: "画像を追加できなかったことを伝えるアラートを閉じる") { _ in
                    image.send(.imageErrorDismissed)
                },
            ]
        }
        if state.error != nil {
            return [
                AvailableAction("dismissImageError", summary: "画像の欄のエラーのアラートを閉じる") { _ in
                    image.send(.errorDismissed)
                },
            ]
        }
        return []
    }

    /// 家事詳細の画面に並べる、画像の欄の操作
    func houseworkDetailImageActions(_ image: HouseworkDetailImageViewModel) -> [AvailableAction] {
        var actions: [AvailableAction] = []
        switch image.addState {
        case .available:
            let names = SnapshotName.imagePickSources.map(\.name)
            actions.append(AvailableAction(
                "addImage",
                summary: "画像の欄の追加ボタンから選ぶ（source: \(names.joined(separator: "・"))。画像を選ぶ画面を出す）",
                arguments: ["source"]
            ) { arguments throws(IntrospectionError) in
                let name = arguments["source", default: ""]
                guard let source = SnapshotName.imagePickSources.first(where: { $0.name == name })?.source else {
                    throw IntrospectionError(
                        code: .invalidArguments,
                        message: "source は \(names.joined(separator: "・")) のどれかです（受け取った値: \(name)）"
                    )
                }
                image.send(.addTapped(source))
            })

        case .premiumRequired:
            actions.append(AvailableAction("showPremium", summary: "画像の欄の追加ボタンを押す（ペイウォールを出す）") { _ in
                image.send(.premiumTapped)
            })

        case .limitReached, .hidden:
            break
        }
        let imageIds = image.images.map(\.id)
        if !imageIds.isEmpty {
            actions.append(AvailableAction(
                "openImage",
                summary: "画像のサムネイルを押す（拡大表示を出す）",
                arguments: ["id"]
            ) { arguments throws(IntrospectionError) in
                let id = arguments["id", default: ""]
                guard imageIds.contains(id) else {
                    throw IntrospectionError(
                        code: .invalidArguments,
                        message: "id \(id) の画像はありません（\(imageIds.joined(separator: "・"))）"
                    )
                }
                image.send(.imageTapped(id))
            })
        }
        return actions
    }

}

private extension AppIntrospector {

    /// 画像を選ぶ画面の操作。選んだ画像は、代役が画像として読める決まったデータにする
    func imagePickerActions(
        _ source: HouseworkImagePickSource,
        image: HouseworkDetailImageViewModel,
        host: any HouseworkDetailHosting
    ) -> [AvailableAction] {
        let pick: AvailableAction
        switch source {
        case .library:
            let maxCount = max(image.remainingCount, 1)
            pick = AvailableAction(
                "pickImages",
                summary: "フォトライブラリで写真を選ぶ（count: 1〜\(maxCount)枚）",
                arguments: ["count"]
            ) { arguments throws(IntrospectionError) in
                let value = arguments["count", default: ""]
                guard let count = Int(value), (1 ... maxCount).contains(count) else {
                    throw IntrospectionError(
                        code: .invalidArguments,
                        message: "count \(value) は選べません（1〜\(maxCount)枚）"
                    )
                }
                image.send(.imagesPicked(host.pickedImages(count: count)))
            }

        case .camera:
            pick = AvailableAction("takePhoto", summary: "カメラで写真を撮って使う") { _ in
                image.send(.imagesPicked(host.pickedImages(count: 1)))
            }
        }
        return [
            pick,
            AvailableAction("cancel", summary: "画像を選ばずに閉じる") { _ in
                image.send(.pickerDismissed)
            },
        ]
    }

}
