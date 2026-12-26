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
        "showImage", "deleteImage", "confirmDeleteImage", "cancelDeleteImage",
    ]

    /// 画像の欄から開いた画面。出していなければ`nil`
    func houseworkDetailImageScreen(_ image: HouseworkDetailImageViewModel) -> ScreenName? {
        if image.state.pickSource != nil {
            return .houseworkImagePicker
        }
        if image.viewer != nil {
            return .houseworkImageViewer
        }
        return nil
    }

    /// 画像の欄から開いた画面・ペイウォール・アラートを出している間の操作。出していなければ`nil`
    ///
    /// 出している間に押せる操作が無いとき（拡大表示で画像を消している途中）は空を返す。
    /// 空と`nil`を分けるのは、詳細画面の操作へ戻らないようにするため
    func houseworkDetailImageModalActions(
        _ image: HouseworkDetailImageViewModel,
        host: any HouseworkDetailHosting
    ) -> [AvailableAction]? { // swiftlint:disable:this discouraged_optional_collection
        let state = image.state
        if let source = state.pickSource {
            return imagePickerActions(source, image: image, host: host)
        }
        if let viewer = image.viewer {
            return imageViewerActions(viewer)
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
        return nil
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

    /// 画像の拡大表示の操作
    ///
    /// 消している途中は全画面の通信中の表示で、何も操作できない
    func imageViewerActions(_ viewer: HouseworkImageViewerViewModel) -> [AvailableAction] {
        let state = viewer.state
        if state.isDeleting {
            return []
        }
        if let deletingImage = state.deletingImage {
            return [
                AvailableAction("confirmDeleteImage", summary: "消す前の確認で「消す」を押す") { _ in
                    viewer.send(.deleteConfirmed(deletingImage))
                    viewer.send(.deleteConfirmationDismissed)
                },
                AvailableAction("cancelDeleteImage", summary: "消す前の確認で「キャンセル」を押す") { _ in
                    viewer.send(.deleteConfirmationDismissed)
                },
            ]
        }
        if state.imageError != nil {
            return [
                AvailableAction("closeImageAlert", summary: "画像のアラートを閉じる") { _ in
                    viewer.send(.imageErrorDismissed)
                },
            ]
        }
        if state.error != nil {
            return [
                AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                    viewer.send(.errorDismissed)
                },
            ]
        }
        var actions = [AvailableAction]()
        if viewer.images.count > 1 {
            actions.append(AvailableAction(
                "showImage",
                summary: "横にスワイプして、表示する画像を変える",
                arguments: ["id"]
            ) { arguments in
                viewer.send(.pageChanged(arguments["id", default: ""]))
            })
        }
        // 消すボタンは、表示している画像が消せるときだけ出す
        if viewer.deletableIds.contains(state.selectedId) {
            actions.append(AvailableAction("deleteImage", summary: "表示している画像の消すボタンを押す（消す前の確認を出す）") { _ in
                viewer.send(.deleteTapped(state.selectedId))
            })
        }
        actions.append(AvailableAction("close", summary: "拡大表示の閉じるボタンを押す") { _ in
            viewer.send(.closeTapped)
        })
        return actions
    }

}
