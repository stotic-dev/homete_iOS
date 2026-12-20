//
//  EmulatorTestGroup+HouseworkTemplate.swift
//  InfraPackage
//

import FirebaseFirestore
import HometeDomain
import HometeEmulatorSupport

/// 家事テンプレートのドキュメントのパスと、エミュレーターへ直接書く（ルールを通さない）ドキュメント
///
/// パスはアプリと同じ`houseworkTemplate*Ref`から作る
extension EmulatorTestGroup {

    func templatePath(_ templateId: String) -> String {
        Firestore.firestore().houseworkTemplatesRef(cohabitantId: cohabitantId).document(templateId).path
    }

    func templateDayPath(_ templateId: String, _ dayOfWeek: DayOfWeek) -> String {
        Firestore.firestore()
            .houseworkTemplateDaysRef(cohabitantId: cohabitantId, templateId: templateId)
            .document("\(dayOfWeek.rawValue)")
            .path
    }

    func templateMonthlyItemPath(_ templateId: String, _ itemId: String) -> String {
        Firestore.firestore()
            .houseworkTemplateMonthlyItemsRef(cohabitantId: cohabitantId, templateId: templateId)
            .document(itemId)
            .path
    }

    func templateEditorPath(_ templateId: String, _ userId: String) -> String {
        Firestore.firestore()
            .houseworkTemplateEditorsRef(cohabitantId: cohabitantId, templateId: templateId)
            .document(userId)
            .path
    }

    /// テンプレートのメタ情報（`version`はアプリの外へ出さない、楽観的ロックの版）
    func templateDocument(_ templateId: String, name: String, version: Int) throws -> EmulatorDocument {
        try EmulatorDocument(
            path: templatePath(templateId),
            encoding: HouseworkTemplateMetaDocument(templateId: templateId, name: name, version: version)
        )
    }

    func templateDayDocument(_ templateId: String, _ day: HouseworkTemplateDay) throws -> EmulatorDocument {
        try EmulatorDocument(path: templateDayPath(templateId, day.dayOfWeek), encoding: day)
    }

    func templateMonthlyItemDocument(
        _ templateId: String,
        _ monthlyItem: HouseworkTemplateMonthlyItem
    ) throws -> EmulatorDocument {
        try EmulatorDocument(path: templateMonthlyItemPath(templateId, monthlyItem.id.id), encoding: monthlyItem)
    }

    func templateEditorDocument(_ templateId: String, _ editor: HouseworkTemplateEditor) throws -> EmulatorDocument {
        try EmulatorDocument(path: templateEditorPath(templateId, editor.userId), encoding: editor)
    }

}

/// テストで使う家事テンプレートの値
enum TemplateFixture {

    static let templateId = "weekly"

    static func item(_ id: String) -> HouseworkTemplateItem {
        .init(id: .init(id: id), title: id, point: 10, updatedAt: EmulatorFixture.now)
    }

    static func monthlyItem(_ id: String, day: Int) -> HouseworkTemplateMonthlyItem {
        .init(item: item(id), rule: .dayOfMonth(day))
    }

    static func editor(_ userId: String) -> HouseworkTemplateEditor {
        .init(
            userId: userId,
            updatedAt: EmulatorFixture.now,
            expiredAt: EmulatorFixture.now.addingTimeInterval(10 * 60)
        )
    }

}
