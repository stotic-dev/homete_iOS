//
//  AppIntrospector+RegisterHouseworkImage.swift
//  AgentToolsPackage
//

import HometeAppCore
import HometeDomain

// MARK: - 家事の登録シートの画像の欄

/// 入力中の家事に添える画像の操作。判断は`RegisterHouseworkViewModel`に任せる
extension AppIntrospector {

    /// 画像の欄の、追加ボタンとサムネイル
    func registerImageActions(_ register: RegisterHouseworkViewModel) -> [AvailableAction] {
        var actions: [AvailableAction] = []
        switch register.imageAddState {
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
                register.send(.addImageTapped(source))
            })

        case .premiumRequired:
            actions.append(AvailableAction("showPremium", summary: "画像の欄の追加ボタンを押す（ペイウォールを出す）") { _ in
                register.send(.imagePremiumTapped)
            })

        case .limitReached, .hidden:
            break
        }
        // くり返す家事では、選んだ画像を隠す
        let imageIds = register.imageAddState == .hidden ? [] : register.state.draft.input.images.map(\.id)
        if !imageIds.isEmpty {
            actions.append(AvailableAction(
                "removeImage",
                summary: "画像のサムネイルを押す（外す前の確認を出す）",
                arguments: ["id"]
            ) { arguments throws(IntrospectionError) in
                let id = arguments["id", default: ""]
                guard imageIds.contains(id) else {
                    throw IntrospectionError(
                        code: .invalidArguments,
                        message: "id \(id) の画像はありません（\(imageIds.joined(separator: "・"))）"
                    )
                }
                register.send(.imageTapped(id))
            })
        }
        return actions
    }

    /// 画像を選ぶ画面・画像を外す前の確認の操作
    func registerImagePresentationActions(
        _ presentation: RegisterHouseworkViewModel.Presentation,
        register: RegisterHouseworkViewModel,
        host: any RegisterHouseworkHosting
    ) -> [AvailableAction] {
        let dismissed: @MainActor () -> Void = { register.send(.presentationDismissed(presentation)) }
        switch presentation {
        case let .imagePicker(source):
            return registerImagePickerActions(source, register: register, host: host) + [
                AvailableAction("cancel", summary: "画像を選ばずに閉じる") { _ in dismissed() },
            ]

        case let .imageRemoveConfirmation(imageId):
            return [
                AvailableAction("confirmRemoveImage", summary: "外す前の確認で「外す」を押す") { _ in
                    register.send(.imageRemoveConfirmed(imageId))
                },
                AvailableAction("cancelRemoveImage", summary: "外す前の確認で「キャンセル」を押す") { _ in dismissed() },
            ]

        default:
            return []
        }
    }

    /// 画像を選ぶ画面で選ぶ・撮る操作。選んだ画像は、代役が画像として読める決まったデータにする
    func registerImagePickerActions(
        _ source: HouseworkImagePickSource,
        register: RegisterHouseworkViewModel,
        host: any RegisterHouseworkHosting
    ) -> [AvailableAction] {
        switch source {
        case .library:
            let maxCount = max(register.remainingImageCount, 1)
            return [
                AvailableAction(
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
                    register.send(.imagesPicked(host.pickedImages(count: count)))
                },
            ]

        case .camera:
            return [
                AvailableAction("takePhoto", summary: "カメラで写真を撮って使う") { _ in
                    register.send(.imagesPicked(host.pickedImages(count: 1)))
                },
            ]
        }
    }

}
