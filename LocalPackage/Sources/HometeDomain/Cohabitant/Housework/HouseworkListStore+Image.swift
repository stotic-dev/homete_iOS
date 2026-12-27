//
//  HouseworkListStore+Image.swift
//  LocalPackage
//

import Foundation

/// 家事に画像を添える・消す
public extension HouseworkListStore {

    /// 家事に画像を添える
    ///
    /// 書き込む順番とAnalyticsの詳細は`HouseworkImageUseCase`を参照。
    /// - Parameters:
    ///   - uploads: 縮小・圧縮した画像。今ある画像の後ろに並べる
    ///   - uploaderId: 操作している本人のユーザーID
    ///   - policy: 判定に使う、操作している本人のプラン
    /// - Throws: 画面を開いている間に同居人が完了・「やらない」にしていた場合は`HouseworkImageError.notEditable`。
    ///           プラン・枚数の条件を満たさない場合も`HouseworkImageError`（どちらも何も書き込まない）
    func addImages( // swiftlint:disable:this function_parameter_count
        _ uploads: [HouseworkImageUpload],
        target: HouseworkItem,
        cohabitantId: String,
        isRegistered: Bool,
        uploaderId: String,
        policy: HouseworkImagePolicy,
        step: HouseworkAnalyticsStep
    ) async throws {
        // 手元の家事は画面を開いた時点のものなので、リスナーで受け取った最新の状態を見て判断する
        let current = isRegistered ? items.item(target) ?? target : target
        try await imageUseCase.add(
            uploads,
            to: current,
            isRegistered: isRegistered,
            cohabitantId: cohabitantId,
            uploaderId: uploaderId,
            policy: policy,
            now: now(),
            step: step
        )
    }

    /// 家事に添えた画像を1枚消す
    ///
    /// 家事の状態に関係なく消せる。消せるのはプレミアムプランの人と、その画像を追加した人。
    /// - Parameters:
    ///   - userId: 操作している本人のユーザーID
    ///   - policy: 判定に使う、操作している本人のプラン
    /// - Throws: 消せない画像なら`HouseworkImageError.notDeletable`（何も書き込まない）
    func removeImage( // swiftlint:disable:this function_parameter_count
        _ imageId: HouseworkImage.ID,
        target: HouseworkItem,
        cohabitantId: String,
        userId: String,
        policy: HouseworkImagePolicy,
        step: HouseworkAnalyticsStep
    ) async throws {
        try await imageUseCase.remove(
            imageId,
            from: items.item(target) ?? target,
            cohabitantId: cohabitantId,
            userId: userId,
            policy: policy,
            step: step
        )
    }

}
