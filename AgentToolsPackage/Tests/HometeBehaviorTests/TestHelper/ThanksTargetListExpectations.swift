//
//  ThanksTargetListExpectations.swift
//  AgentToolsPackage
//

import Foundation
import HometeDomain
import HometeIntrospection

/// ありがとうの一覧の行動テストで使う、期待する値
extension ThanksTargetListBehaviorTests {

    /// シナリオの現在日時（2026/1/1 12:00 JST）
    var now: Date {
        Date(timeIntervalSince1970: 1_767_236_400)
    }

    func cookingRow(isSent: Bool = false, sentComment: String? = nil) -> ThanksTargetListSnapshot.Item {
        .init(
            id: "cooking",
            title: "料理",
            date: "2026-01-01",
            executorIds: ["partner"],
            isSent: isSent,
            sentComment: sentComment
        )
    }

    func laundryRow() -> ThanksTargetListSnapshot.Item {
        .init(id: "laundry", title: "洗濯", date: "2026-01-01", executorIds: ["partner"], isSent: true)
    }

    /// - Parameter canSend: まだ送っていない家事があり、ハートと選択モードを使えるか
    func listActions(canSend: Bool) -> [ActionDescriptor] {
        let open = ActionDescriptor(
            name: "openThanks",
            summary: "家事の行を押す（メッセージを添えるシートを出す）",
            arguments: ["id"]
        )
        guard canSend else { return [open] }
        return [
            .init(
                name: "sendThanks",
                summary: "ハートを押す（ありがとうだけを伝える。まだ送っていない家事だけ）",
                arguments: ["id"]
            ),
            open,
            .init(name: "startSelecting", summary: "「選択」を押す（複数選択モードに入る）"),
        ]
    }

    func selectingActions(hasSelection: Bool) -> [ActionDescriptor] {
        var actions = [ActionDescriptor(
            name: "select",
            summary: "家事を選ぶ（まだありがとうを送っていない家事だけ選べる）",
            arguments: ["id"]
        )]
        if hasSelection {
            actions += [
                .init(name: "deselect", summary: "選んだ家事を外す", arguments: ["id"]),
                .init(name: "sendBulkThanks", summary: "選んだ家事へまとめてありがとうを送る"),
            ]
        }
        actions.append(.init(name: "stopSelecting", summary: "選択をやめるボタンを押す"))
        return actions
    }

    func thanksActions(canSubmit: Bool) -> [ActionDescriptor] {
        var actions = [ActionDescriptor(
            name: "inputMessage",
            summary: "メッセージを入力する（入力欄を置き換える）",
            arguments: ["message"]
        )]
        if canSubmit {
            actions.append(.init(name: "send", summary: "ハートのボタンを押す（メッセージを添えて送る）"))
        }
        actions.append(.init(name: "dismiss", summary: "シートを下へスワイプして閉じる"))
        return actions
    }

    /// サーバーの家事（IDの順）。料理だけ、自分が送ったありがとうが変わる
    func serverItems(cookingThanks: HouseworkThanks) -> [HouseworkItem] {
        let today = Date(timeIntervalSince1970: 1_767_193_200)
        let yesterday = Date(timeIntervalSince1970: 1_767_106_800)
        let twoDaysAgo = Date(timeIntervalSince1970: 1_767_020_400)
        return [
            completed("bath", "風呂掃除", point: 20, day: twoDaysAgo, order: 5, executorId: "partner"),
            completed("cleaning", "掃除", point: 20, day: today, order: 2, executorId: "own"),
            completed("cooking", "料理", point: 30, day: today, order: 0, executorId: "partner", thanks: cookingThanks),
            completed(
                "laundry",
                "洗濯",
                point: 10,
                day: today,
                order: 1,
                executorId: "partner",
                thanks: .init(comment: nil, sentAt: today)
            ),
            completed("shopping", "買い物", point: 15, day: yesterday, order: 3, executorId: "partner"),
            completed("trash", "ゴミ出し", point: 5, day: yesterday, order: 4, executorId: "partner"),
        ]
    }

    // swiftlint:disable:next function_parameter_count
    func completed(
        _ id: String,
        _ title: String,
        point: Int,
        day: Date,
        order: Int,
        executorId: String,
        thanks: HouseworkThanks? = nil
    ) -> HouseworkItem {
        HouseworkItem(
            id: id,
            indexedDate: .init(value: day),
            title: title,
            point: point,
            state: .completed,
            executors: [.init(userId: executorId, percentage: 100, point: point)],
            effort: .normal,
            executedAt: day,
            templateHouseworkItemId: nil,
            thanks: thanks.map { ["own": $0] } ?? [:],
            createdAt: day.addingTimeInterval(TimeInterval(order))
        )
    }

}
