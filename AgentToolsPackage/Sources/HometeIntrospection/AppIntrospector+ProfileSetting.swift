//
//  AppIntrospector+ProfileSetting.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain

/// プロフィール設定のシートと、プロフィール画像にする範囲を決める画面の操作
extension AppIntrospector {

    /// 写真を選んだときの、範囲を決める画像の大きさ（横長）
    nonisolated static let pickedImageSize = (width: 400, height: 300)

    func profileSettingActions(_ profileSetting: ProfileSettingViewModel) -> [AvailableAction] {
        let state = profileSetting.state
        // シートを閉じた後は何もできない
        guard !state.isFinished else { return [] }
        // 破棄の確認はアラート、範囲を決める画面は全画面なので、その間はシートの操作はできない
        if state.isPresentedDiscardConfirm {
            return discardConfirmActions(profileSetting)
        }
        if state.cropping != nil {
            return cropActions(profileSetting)
        }
        var actions: [AvailableAction] = []
        if state.canEditUserName {
            actions.append(AvailableAction(
                "inputUserName",
                summary: "ユーザー名を入力する（入力欄の内容を置き換える）",
                arguments: ["name"]
            ) { arguments in
                profileSetting.send(.userNameChanged(arguments["name", default: ""]))
            })
        }
        if state.canPickImage {
            actions += pickImageActions(profileSetting)
        }
        if state.canSave {
            actions.append(AvailableAction(
                "save",
                summary: "右上の✓を押して、変えたユーザー名と画像をまとめて保存する（保存できたらシートを閉じる）"
            ) { _ in
                profileSetting.send(.saveTapped)
            })
        }
        if state.canClose {
            actions += [
                AvailableAction("close", summary: "左上の閉じるボタンを押す（変更があれば破棄の確認を出す）") { _ in
                    profileSetting.send(.closeTapped)
                },
                AvailableAction("dismiss", summary: "シートを下へスワイプする（変更があれば閉じずに破棄の確認を出す）") { _ in
                    // 変更が無ければ、スワイプでそのまま閉じる。閉じるボタンと同じ結果になる
                    profileSetting.send(state.canDismissInteractively ? .closeTapped : .dismissAttempted)
                },
            ]
        }
        if state.error != nil {
            actions.append(AvailableAction("dismissError", summary: "エラーのアラートを閉じる") { _ in
                profileSetting.send(.errorDismissed)
            })
        }
        return actions
    }

}

private extension AppIntrospector {

    func pickImageActions(_ profileSetting: ProfileSettingViewModel) -> [AvailableAction] {
        [
            AvailableAction(
                "pickImage",
                summary: "「プロフィール画像を変更」から写真（横400×縦300ピクセル）を選ぶ（範囲を決める画面を出す）"
            ) { _ in
                profileSetting.send(.imagePicked(.init {
                    ProfileImageSource(
                        data: Self.pickedJPEG,
                        width: Self.pickedImageSize.width,
                        height: Self.pickedImageSize.height
                    )
                }))
            },
            AvailableAction(
                "pickUnreadableImage",
                summary: "「プロフィール画像を変更」から、読み込めない写真（iCloudから取り寄せられないなど）を選ぶ"
            ) { _ in
                profileSetting.send(.imagePicked(.init { throw ProfileSettingError.imageUnreadable }))
            },
        ]
    }

    func cropActions(_ profileSetting: ProfileSettingViewModel) -> [AvailableAction] {
        [
            AvailableAction(
                "zoomCrop",
                summary: "ピンチして、枠の中心を保ったまま拡大・縮小する（scale: 倍率。1より大きいと拡大）",
                arguments: ["scale"]
            ) { arguments throws(IntrospectionError) in
                guard let scale = Double(arguments["scale", default: ""]), scale > 0 else {
                    throw IntrospectionError(code: .invalidArguments, message: "scale は0より大きい数です")
                }
                guard let crop = profileSetting.state.cropping?.crop else { return }
                profileSetting.send(.cropChanged(crop.zoomed(by: scale)))
            },
            AvailableAction(
                "moveCrop",
                summary: "ドラッグして、枠を画像の上で動かす（x・y: 動かす量。画像のピクセル）",
                arguments: ["x", "y"]
            ) { arguments throws(IntrospectionError) in
                guard let x = Double(arguments["x", default: ""]), let y = Double(arguments["y", default: ""]) else {
                    throw IntrospectionError(code: .invalidArguments, message: "x・y は数です")
                }
                guard let crop = profileSetting.state.cropping?.crop else { return }
                profileSetting.send(.cropChanged(crop.moved(x: x, y: y)))
            },
            AvailableAction("confirmCrop", summary: "「完了」を押す（切り抜いた画像をプレビューに出す。まだ保存しない）") { _ in
                profileSetting.send(.cropConfirmed)
            },
            AvailableAction("cancelCrop", summary: "「キャンセル」を押す（前のプレビューのまま閉じる）") { _ in
                profileSetting.send(.cropCancelled)
            },
        ]
    }

    func discardConfirmActions(_ profileSetting: ProfileSettingViewModel) -> [AvailableAction] {
        [
            AvailableAction("confirmDiscard", summary: "破棄の確認で「破棄して閉じる」を押す") { _ in
                profileSetting.send(.discardConfirmed)
            },
            AvailableAction("cancelDiscard", summary: "破棄の確認で「編集を続ける」を押す") { _ in
                profileSetting.send(.discardConfirmDismissed)
            },
        ]
    }

}

@MainActor
public extension AgentSession.Root {

    /// 設定画面から開くプロフィール設定。`AccountStore`はほかの画面が読む自分のアカウント
    static func profileSetting(_ profileSetting: ProfileSettingViewModel, _ accountStore: AccountStore) -> Self {
        Self(
            screen: { _ in profileSetting.state.cropping == nil ? .profileSetting : .profileImageCrop },
            snapshot: { introspector, actions in
                AppSnapshot(
                    currentScreen: introspector.currentScreen,
                    availableActions: actions,
                    profileSetting: ProfileSettingSnapshot(profileSetting, accountStore: accountStore)
                )
            },
            actions: { $0.profileSettingActions(profileSetting) }
        )
    }

}
