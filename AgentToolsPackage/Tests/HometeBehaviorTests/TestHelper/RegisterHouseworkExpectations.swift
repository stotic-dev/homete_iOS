//
//  RegisterHouseworkExpectations.swift
//  AgentToolsPackage
//

import HometeIntrospection

/// `register`シナリオの「いつもの家事」タブに並ぶ家事（カテゴリなし）
let registerFrequentSections: [FrequentHouseworkSectionSnapshot] = [
    .init(category: .init(id: "uncategorized"), items: [
        .init(id: "laundry", title: "洗濯", point: 10),
        .init(id: "bath", title: "風呂掃除", point: 20),
    ]),
]

/// 「いつもの家事に保存する」で選べるカテゴリ（カスタムカテゴリなし）
let registerCategories: [FrequentHouseworkCategorySnapshot] = [
    .init(id: "preset.cleaning"),
    .init(id: "preset.laundry"),
    .init(id: "preset.cooking"),
    .init(id: "preset.shopping"),
    .init(id: "preset.garbage"),
    .init(id: "uncategorized"),
]

/// 登録シートを閉じた、開く元の画面
func registerHostSnapshot(lastOutcome: String? = nil) -> AppSnapshot {
    AppSnapshot(
        currentScreen: .registerHouseworkHost,
        availableActions: [ActionDescriptor(name: "openRegister", summary: "「＋」を押す（家事の登録シートを出す）")],
        registerHouseworkHost: .init(lastOutcome: lastOutcome)
    )
}

func registerSelectTabAction() -> ActionDescriptor {
    ActionDescriptor(name: "selectTab", summary: "タブを選ぶ（frequent: いつもの家事・manual: 新しく入力）", arguments: ["tab"])
}

func registerFrequentTabActions() -> [ActionDescriptor] {
    [
        ActionDescriptor(
            name: "toggleFrequent",
            summary: "いつもの家事を押して選択を切り替える（プレミアムプランでしか使えない家事は押せない）",
            arguments: ["id"]
        ),
        ActionDescriptor(name: "manageFrequent", summary: "いつもの家事の管理ボタンを押す（管理画面を出す）"),
    ]
}

/// 「新しく入力」タブの入力欄と画像の欄の操作（「いつもの家事に保存する」と、それより後の操作を除く）
/// - Parameter imageActions: 画像の欄の操作。無料プランでは、追加ボタンがペイウォールを出す
func registerManualInputActions(
    imageActions: [ActionDescriptor] = [registerShowImagePremiumAction]
) -> [ActionDescriptor] {
    [
        ActionDescriptor(name: "inputTitle", summary: "家事名を入力する（入力欄の内容を置き換える）", arguments: ["title"]),
        ActionDescriptor(name: "selectPoint", summary: "ポイントを選ぶ（1〜100）", arguments: ["point"]),
        ActionDescriptor(name: "openMemo", summary: "「メモ」を押す（メモの編集シートを出す）"),
    ] + imageActions
}

let registerShowImagePremiumAction = ActionDescriptor(
    name: "showPremium",
    summary: "画像の欄の追加ボタンを押す（ペイウォールを出す）"
)

let registerAddImageAction = ActionDescriptor(
    name: "addImage",
    summary: "画像の欄の追加ボタンから選ぶ（source: library・camera。画像を選ぶ画面を出す）",
    arguments: ["source"]
)

let registerRemoveImageAction = ActionDescriptor(
    name: "removeImage",
    summary: "画像のサムネイルを押す（外す前の確認を出す）",
    arguments: ["id"]
)

let registerToggleSaveAsFrequentAction = ActionDescriptor(
    name: "toggleSaveAsFrequent",
    summary: "「いつもの家事に保存する」を切り替える"
)

let registerUseHistoryAction = ActionDescriptor(
    name: "useHistory",
    summary: "入力履歴の家事を押す（名前と完了ポイントを入力欄に戻す。historyのtitle）",
    arguments: ["title"]
)

let registerQueueAction = ActionDescriptor(name: "queue", summary: "「続けて入力する」を押す（入力中の家事を登録予定に積む）")
let registerSelectRequesteeAction = ActionDescriptor(
    name: "selectRequestee",
    summary: "お願いする人を選ぶ（userIdはrequestCandidateIdsのどれか。空ならお願いしない。くり返す家事はお願いしない）",
    arguments: ["userId"]
)
let registerShowPendingAction = ActionDescriptor(name: "showPending", summary: "登録予定のボタンを押す（登録予定の一覧を出す）")
let registerRegisterAction = ActionDescriptor(name: "register", summary: "登録ボタンを押す（登録予定をまとめて登録する）")
let registerCancelAction = ActionDescriptor(name: "cancel", summary: "閉じるボタンを押す（入力していれば破棄の確認を出す）")
let registerDismissAction = ActionDescriptor(name: "dismiss", summary: "登録シートを下へスワイプして閉じる")
