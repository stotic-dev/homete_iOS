//
//  Scenario+HouseworkTemplate.swift
//  AgentToolsPackage
//

import Foundation
import HometeAppCore
import HometeDomain
import HometeIntrospection

/// 家事テンプレートの画面のシナリオの、保存先の中身
public struct HouseworkTemplateSetup: Sendable {

    /// テンプレートを作ってあるか
    public var hasTemplate: Bool
    public var days: [HouseworkTemplateDay]
    public var monthlyItems: [HouseworkTemplateMonthlyItem]
    /// 自分のほかに編集しているメンバー
    public var editors: [HouseworkTemplateEditor]
    /// 自分が最初に保存しようとしたときに、先に他のメンバーが保存する内容
    public var partnerSave: FixtureHouseworkTemplateBackend.PartnerSave?
    /// 最初から数えて、テンプレートの一覧の取得を失敗させる回数
    public var loadFailures: Int
    /// 最初から数えて、テンプレートの保存を失敗させる回数
    public var saveFailures: Int

    public init(
        hasTemplate: Bool,
        days: [HouseworkTemplateDay] = [],
        monthlyItems: [HouseworkTemplateMonthlyItem] = [],
        editors: [HouseworkTemplateEditor] = [],
        partnerSave: FixtureHouseworkTemplateBackend.PartnerSave? = nil,
        loadFailures: Int = 0,
        saveFailures: Int = 0
    ) {
        self.hasTemplate = hasTemplate
        self.days = days
        self.monthlyItems = monthlyItems
        self.editors = editors
        self.partnerSave = partnerSave
        self.loadFailures = loadFailures
        self.saveFailures = saveFailures
    }

}

public extension Scenario {

    static let templateNone = Scenario(
        name: "template-none",
        summary: "家事テンプレートの画面。テンプレートをまだ作っていない（無料プラン・広告あり）",
        root: .houseworkTemplate(.init(hasTemplate: false))
    )

    static let templateWeekly = Scenario(
        name: "template-weekly",
        summary: "家事テンプレートの画面。月曜に洗濯・掃除、木曜に洗濯、毎月1日に排水口の掃除（無料プラン・広告あり）",
        root: .houseworkTemplate(weeklySetup)
    )

    static let templateOtherEditor = Scenario(
        name: "template-other-editor",
        summary: "template-weeklyと同じ。パートナーも1分前から編集している",
        root: .houseworkTemplate(.init(
            hasTemplate: true,
            days: weeklyDays,
            monthlyItems: weeklyMonthlyItems,
            editors: [.init(
                userId: "partner",
                updatedAt: now.addingTimeInterval(-60),
                expiredAt: now.addingTimeInterval(86400)
            )]
        ))
    )

    static let templateConflict = Scenario(
        name: "template-conflict",
        summary: "template-weeklyと同じ。最初に保存しようとすると、先にパートナーが金曜に料理を足して保存している",
        root: .houseworkTemplate(.init(
            hasTemplate: true,
            days: weeklyDays,
            monthlyItems: weeklyMonthlyItems,
            partnerSave: .init(days: weeklyDays + [.init(
                dayOfWeek: .friday,
                items: [templateItem("cooking", "料理", 30)]
            )])
        ))
    )

    static let templateLoadFailsOnce = Scenario(
        name: "template-load-fails-once",
        summary: "template-weeklyと同じ。最初のテンプレートの取得だけ失敗し、読み込めなかった画面を出す",
        root: .houseworkTemplate({
            var setup = weeklySetup
            setup.loadFailures = 1
            return setup
        }())
    )

    static let templateSaveFailsOnce = Scenario(
        name: "template-save-fails-once",
        summary: "template-weeklyと同じ。最初の保存だけ失敗する",
        root: .houseworkTemplate({
            var setup = weeklySetup
            setup.saveFailures = 1
            return setup
        }())
    )

}

extension Scenario {

    /// テンプレートの画面と、その元になる`HouseworkTemplateListStore`を組み立て、
    /// iOSと同じく、Storeの初期設定（アプリの起動時）が済んでから画面を出す
    @MainActor
    func makeHouseworkTemplateRoot(_ setup: HouseworkTemplateSetup, tasks: TaskTracker) -> AgentSession.Root {
        let backend = FixtureHouseworkTemplateBackend(
            templates: setup.hasTemplate ? [.init(templateId: Self.templateId, name: "default")] : [],
            days: setup.days,
            monthlyItems: setup.monthlyItems,
            version: setup.hasTemplate ? 1 : 0,
            editors: setup.editors,
            partnerSave: setup.partnerSave,
            loadFailures: setup.loadFailures,
            saveFailures: setup.saveFailures
        )
        let listStore = HouseworkTemplateListStore(
            houseworkTemplateClient: backend.client,
            calendar: Self.calendar,
            now: { Self.now }
        )
        let ids = FixtureIdGenerator()
        let viewModel = HouseworkTemplateViewModel(
            context: .init(account: Self.account, members: Self.members, isPremium: false, isAdsEnabled: true),
            houseworkTemplateListStore: listStore,
            houseworkTemplateClient: backend.client,
            analyticsClient: .previewValue,
            now: { Self.now },
            makeId: { ids.next() },
            tasks: tasks
        )
        tasks.run {
            try? await listStore.configure(cohabitantId: Self.account.cohabitantId ?? "")
            viewModel.send(.appeared)
        }
        return .houseworkTemplate(viewModel)
    }

}

private extension Scenario {

    static let templateId = "fixture-template"

    static let weeklySetup = HouseworkTemplateSetup(
        hasTemplate: true,
        days: weeklyDays,
        monthlyItems: weeklyMonthlyItems
    )

    static let weeklyDays: [HouseworkTemplateDay] = [
        .init(dayOfWeek: .monday, items: [templateItem("laundry", "洗濯", 10), templateItem("cleaning", "掃除", 20)]),
        .init(dayOfWeek: .thursday, items: [templateItem("laundry", "洗濯", 10)]),
    ]

    static let weeklyMonthlyItems: [HouseworkTemplateMonthlyItem] = [
        .init(item: templateItem("drain", "排水口の掃除", 15), rule: .dayOfMonth(1)),
    ]

    static func templateItem(_ id: String, _ title: String, _ point: Int) -> HouseworkTemplateItem {
        .init(id: .init(id: id), title: title, point: point, updatedAt: now)
    }

}

/// 作る家事・メモの項目に振るID。シナリオごとに`new-1`から順に振る
@MainActor
private final class FixtureIdGenerator {

    private var count = 0

    func next() -> String {
        count += 1
        return "new-\(count)"
    }

}
