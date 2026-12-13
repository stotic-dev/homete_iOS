//
//  FirestoreExtensionForReferencePath.swift
//

import FirebaseFirestore

public extension Firestore {

    /// アカウントの参照を取得する
    func accountRef(id: String) -> DocumentReference {
        collection(CollectionPath.account.rawValue)
            .document(id)
    }

    /// 本人だけが読めるFCMトークンの参照を取得する
    /// - Note: パスはFunctions（`FirestoreCollections.ACCOUNT_PRIVATE_FCM`）と合わせる。ずれると通知が届かなくなる
    func accountFcmTokenRef(accountId: String) -> DocumentReference {
        accountRef(id: accountId)
            .collection(CollectionPath.accountPrivate.rawValue)
            .document("fcm")
    }

    /// 本人だけが書けるLive Activityのトークンの参照を取得する
    /// - Note: パスはFunctions（homete_backend の`Private/liveActivity`）と合わせる。ずれるとLive Activityが届かなくなる
    func accountLiveActivityTokenRef(accountId: String) -> DocumentReference {
        accountRef(id: accountId)
            .collection(CollectionPath.accountPrivate.rawValue)
            .document("liveActivity")
    }

    /// 同居人の参照を取得する
    func cohabitantRef(id: String) -> DocumentReference {
        collection(CollectionPath.cohabitant.rawValue)
            .document(id)
    }

    /// 家事コレクションの参照を取得する
    func houseworkListRef(id: String) -> CollectionReference {
        cohabitantRef(id: id)
            .collection(CollectionPath.houseworks.rawValue)
    }

    /// テンプレート一覧コレクションの参照を取得する
    func houseworkTemplatesRef(cohabitantId: String) -> CollectionReference {
        cohabitantRef(id: cohabitantId)
            .collection(CollectionPath.houseworkTemplates.rawValue)
    }

    /// 特定テンプレートの Days コレクションの参照を取得する
    func houseworkTemplateDaysRef(cohabitantId: String, templateId: String) -> CollectionReference {
        houseworkTemplatesRef(cohabitantId: cohabitantId)
            .document(templateId)
            .collection(CollectionPath.days.rawValue)
    }

    /// 特定テンプレートの MonthlyItems コレクションの参照を取得する
    func houseworkTemplateMonthlyItemsRef(cohabitantId: String, templateId: String) -> CollectionReference {
        houseworkTemplatesRef(cohabitantId: cohabitantId)
            .document(templateId)
            .collection(CollectionPath.monthlyItems.rawValue)
    }

    /// 特定テンプレートの Editors コレクションの参照を取得する
    func houseworkTemplateEditorsRef(cohabitantId: String, templateId: String) -> CollectionReference {
        houseworkTemplatesRef(cohabitantId: cohabitantId)
            .document(templateId)
            .collection(CollectionPath.editors.rawValue)
    }

    /// いつもの家事コレクションの参照を取得する
    func frequentHouseworksRef(cohabitantId: String) -> CollectionReference {
        cohabitantRef(id: cohabitantId)
            .collection(CollectionPath.frequentHouseworks.rawValue)
    }

    /// いつもの家事のカスタムカテゴリコレクションの参照を取得する
    func frequentHouseworkCategoriesRef(cohabitantId: String) -> CollectionReference {
        cohabitantRef(id: cohabitantId)
            .collection(CollectionPath.frequentHouseworkCategories.rawValue)
    }

}
