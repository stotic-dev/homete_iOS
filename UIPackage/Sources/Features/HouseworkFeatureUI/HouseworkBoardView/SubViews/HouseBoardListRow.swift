//
//  HouseBoardListRow.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/10/28.
//

import HometeModel
import HometeResources
import HometeUI
import SwiftUI

/// 家事の一覧に並べる1行
///
/// 行の内容と、右端に並ぶ完了・その他のボタンをまとめて持つ。行のタップ（詳細への遷移）と
/// ボタンのタップが競合しないよう、ボタンは行の`Button`の**中ではなく隣**に置いている。
///
/// どのボタンを出すか・ありがとうを伝えられるかは画面ごとに違うため、この行では判断せず決まった値を
/// 受け取る。Storeなどの`@Environment`には依存せず（日付の書式に使う`calendar`・`locale`・`timeZone`だけを読む）、
/// プレビューで表示のバリエーションを並べられる。
public struct HouseBoardListRow<MenuContent: View, ProfileIconContent: View>: View {

    @Environment(\.calendar) var calendar
    @Environment(\.locale) var locale
    @Environment(\.timeZone) var timeZone

    let houseworkItem: HouseworkItem
    let completionInfo: HouseworkRowCompletionInfo?
    let requestInfo: HouseworkRowRequestInfo?
    /// プロフィール画像の保存先から表示する画像。読み込みはロジックを持つ側（`HouseworkFeature`）が行う
    let profileIcon: (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent
    let showsCompleteButton: Bool
    let showsMoreButton: Bool
    let onTapRow: () -> Void
    let onTapThanks: (() -> Void)?
    let onTapComplete: () -> Void
    let menuContent: () -> MenuContent

    /// - Parameters:
    ///   - completionInfo: 家事ボードの完了リストでだけ渡す、担当者とありがとうの状況。他の画面では`nil`
    ///   - requestInfo: お願い中の家事の、お願いされた人。お願いしていない家事・お願いされた人が分からない家事は`nil`
    ///   - profileIcon: 担当者のプロフィール画像。保存先と直径から、読み込んで表示するViewを返す
    ///   - showsCompleteButton: 完了ボタンを出すかどうか（未完了の家事だけ）
    ///   - showsMoreButton: その他ボタンを出すかどうか（メニューに出せるアクションが無いときは出さない）
    ///   - onTapThanks: ハートのタップでありがとうを伝えられるときだけ渡す
    ///   - menuContent: その他ボタンのメニューの中身。`HouseworkQuickActionMenuContent`を渡す
    public init(
        houseworkItem: HouseworkItem,
        completionInfo: HouseworkRowCompletionInfo?,
        @ViewBuilder profileIcon: @escaping (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent,
        showsCompleteButton: Bool,
        showsMoreButton: Bool,
        onTapRow: @escaping () -> Void,
        onTapThanks: (() -> Void)?,
        onTapComplete: @escaping () -> Void,
        requestInfo: HouseworkRowRequestInfo? = nil,
        @ViewBuilder menuContent: @escaping () -> MenuContent
    ) {
        self.houseworkItem = houseworkItem
        self.completionInfo = completionInfo
        self.requestInfo = requestInfo
        self.profileIcon = profileIcon
        self.showsCompleteButton = showsCompleteButton
        self.showsMoreButton = showsMoreButton
        self.onTapRow = onTapRow
        self.onTapThanks = onTapThanks
        self.onTapComplete = onTapComplete
        self.menuContent = menuContent
    }

    public var body: some View {
        HStack(spacing: .space8) {
            Button(action: onTapRow) {
                rowContent()
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            HouseworkRowActionButtons(
                showsCompleteButton: showsCompleteButton,
                showsMoreButton: showsMoreButton,
                onTapComplete: onTapComplete,
                menuContent: menuContent
            )
        }
        .tag(houseworkItem.id)
    }

}

public extension HouseBoardListRow where ProfileIconContent == EmptyView {

    /// 担当者を出さない（`completionInfo`が無い）画面の行
    init(
        houseworkItem: HouseworkItem,
        showsCompleteButton: Bool,
        showsMoreButton: Bool,
        onTapRow: @escaping () -> Void,
        onTapThanks: (() -> Void)?,
        onTapComplete: @escaping () -> Void,
        requestInfo: HouseworkRowRequestInfo? = nil,
        @ViewBuilder menuContent: @escaping () -> MenuContent
    ) {
        self.init(
            houseworkItem: houseworkItem,
            completionInfo: nil,
            profileIcon: { _, _ in EmptyView() },
            showsCompleteButton: showsCompleteButton,
            showsMoreButton: showsMoreButton,
            onTapRow: onTapRow,
            onTapThanks: onTapThanks,
            onTapComplete: onTapComplete,
            requestInfo: requestInfo,
            menuContent: menuContent
        )
    }

}

/// 未完了の家事セルに出す、お願いされた人（ADR-0087）
public struct HouseworkRowRequestInfo: Equatable {

    /// お願いされた人
    public let requestee: CohabitantMember
    /// 自分へのお願いか。自分へのお願いは目立たせる
    public let isOwn: Bool

    public init(requestee: CohabitantMember, isOwn: Bool) {
        self.requestee = requestee
        self.isOwn = isOwn
    }

    /// 未完了でお願い中の家事だけ作る。グループを抜けたなどで、お願いされた人が分からなければ`nil`
    public static func make(item: HouseworkItem, memberList: CohabitantMemberList) -> Self? {
        guard item.state == .incomplete,
              let requesteeId = item.request?.requesteeId,
              let requestee = memberList.member(requesteeId) else { return nil }

        return .init(requestee: requestee, isOwn: requesteeId == memberList.ownId)
    }

}

/// 完了リストの家事セルに出す、担当者とありがとうの状況
public struct HouseworkRowCompletionInfo: Equatable {

    /// 家事を終えた人。グループを抜けたなどで分からない人は含めない
    public let executors: [CohabitantMember]
    public let thanksStatus: HouseworkThanksStatus?

    public init(
        executors: [CohabitantMember],
        thanksStatus: HouseworkThanksStatus?
    ) {
        self.executors = executors
        self.thanksStatus = thanksStatus
    }

    /// 担当者の表示。複数人で担当した家事は「・」でつなぐ。1人も分からなければ`nil`
    public var executorLabel: String? {
        guard !executors.isEmpty else { return nil }

        return executors
            .map(\.userName)
            .map { LocalizedStringResource.localized("\($0)さん", comment: "担当者の名前に付ける敬称").resolved() }
            .joined(separator: LocalizedStringResource.localized("・", comment: "担当者の名前を並べるときの区切り").resolved())
    }

}

private extension HouseBoardListRow {

    func rowContent() -> some View {
        HStack(spacing: .space16) {
            PointLabel(point: houseworkItem.earnedPoint)
            VStack(alignment: .leading, spacing: .space4) {
                HStack(spacing: .space4) {
                    Text(houseworkItem.title)
                        .font(with: .body)
                    // 本文・画像は詳細画面で見るので、一覧ではメモ・画像があることだけを示す
                    if houseworkItem.memo.hasContent {
                        memoIndicator()
                    }
                    if houseworkItem.images.hasContent {
                        imageIndicator()
                    }
                }
                if let completionInfo, let label = completionInfo.executorLabel {
                    executorLabel(label, executors: completionInfo.executors)
                } else if let metaData = HouseworkItemMetaData.make(item: houseworkItem) {
                    metaDataLabel(metaData)
                } else if let postponedFrom = houseworkItem.postponedFrom {
                    postponedFromLabel(postponedFrom.value)
                }
                if let requestInfo {
                    requestLabel(requestInfo)
                }
            }
            Spacer()
            if let thanksStatus = completionInfo?.thanksStatus {
                if let onTapThanks {
                    thanksButton(thanksStatus, action: onTapThanks)
                } else {
                    thanksStatusLabel(thanksStatus)
                }
            }
        }
    }

    func metaDataLabel(_ metaData: HouseworkItemMetaData) -> some View {
        Label(metaData.label, systemImage: metaData.systemImage)
            .font(with: .boldCaption)
            .foregroundStyle(metaData.foregroundStyle)
    }

    /// 別の日からまわしてきた家事に、まわす前の日付を添える
    func postponedFromLabel(_ date: Date) -> some View {
        let format = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: timeZone)
            .month(.defaultDigits)
            .day()
        return Label(
            .localized("\(date.formatted(format))から", comment: "別の日からまわしてきた家事に添える、まわす前の日付"),
            systemImage: "arrow.turn.down.right"
        )
        .font(with: .boldCaption)
        .foregroundStyle(.textSecondary)
    }

    /// お願いされた人。自分へのお願いは、ひと目で自分の分と分かるよう強調する
    func requestLabel(_ requestInfo: HouseworkRowRequestInfo) -> some View {
        Label(
            requestInfo.isOwn
                ? .localized("あなたへのお願い")
                : .localized("\(requestInfo.requestee.userName)さんにお願い中", comment: "お願いされた人の名前"),
            systemImage: requestInfo.isOwn ? "hand.raised.fill" : "hand.raised"
        )
        .font(with: .boldCaption)
        .foregroundStyle(requestInfo.isOwn ? .textAccent : .textSecondary)
    }

    func memoIndicator() -> some View {
        Image(systemName: "note.text")
            .font(with: .caption)
            .foregroundStyle(.textSecondary)
            .accessibilityLabel(.localized("メモあり"))
    }

    func imageIndicator() -> some View {
        Image(systemName: "photo")
            .font(with: .caption)
            .foregroundStyle(.textSecondary)
            .accessibilityLabel(.localized("画像あり"))
    }

    /// 担当者のプロフィール画像と名前。誰が対応したかを画像でも見分けられるようにする
    ///
    /// 複数人で担当した家事は、画像を少しずつ重ねて並べる。
    func executorLabel(_ label: String, executors: [CohabitantMember]) -> some View {
        HStack(spacing: .space4) {
            HStack(spacing: -Self.executorIconOverlap) {
                ForEach(executors, id: \.id) { executor in
                    profileIcon(executor.profileImageStoragePath, Self.executorIconDiameter)
                        // 重ねたときに、後ろの画像との境目が見えるようにする
                        .overlay {
                            Circle()
                                .stroke(.backgroundCard, lineWidth: 1.5)
                        }
                }
            }
            .accessibilityHidden(true)
            Text(label)
                .font(with: .boldCaption)
                .foregroundStyle(.textPrimary)
        }
    }

    /// 担当者のプロフィール画像の直径。名前の文字（`boldCaption`）と並べて浮かない大きさ
    static var executorIconDiameter: CGFloat {
        20
    }

    /// 複数人で担当した家事で、プロフィール画像を重ねる幅
    static var executorIconOverlap: CGFloat {
        6
    }

    func thanksStatusLabel(_ status: HouseworkThanksStatus) -> some View {
        HStack(spacing: .space4) {
            Image(systemName: thanksSystemImage(status))
            // アイコンだけで伝わらない、ありがとうが届いたことだけ文言を添える
            if status == .received {
                Text("ありがとうが届きました", bundle: #bundle)
                    .font(with: .boldCaption)
            }
        }
        .foregroundStyle(thanksForegroundStyle(status))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(thanksAccessibilityLabel(status))
    }

    func thanksSystemImage(_ status: HouseworkThanksStatus) -> String {
        switch status {
        case .notSent:
            "heart"
        case .sent, .received:
            "heart.fill"
        }
    }

    /// 伝え終えた家事は、赤ピンクのハートで伝えたことがひと目で分かるようにする
    func thanksForegroundStyle(_ status: HouseworkThanksStatus) -> Color {
        switch status {
        case .notSent, .received:
            .fillAccent
        case .sent:
            .fillThanks
        }
    }

    func thanksAccessibilityLabel(_ status: HouseworkThanksStatus) -> LocalizedStringResource {
        switch status {
        case .notSent:
            .localized("まだありがとうを伝えていません")
        case .sent:
            .localized("ありがとうを伝えました")
        case .received:
            .localized("ありがとうが届きました")
        }
    }

    /// セル全体のタップ（詳細への遷移）とは別に、ハートだけで反応するボタン
    func thanksButton(_ status: HouseworkThanksStatus, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            thanksStatusLabel(status)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(.localized("ありがとうを伝える"))
        .tutorialSpotlightTarget(.houseworkThanksButton)
    }

}

#if DEBUG
#Preview("HouseBoardListRow_自分へのお願い", traits: .sizeThatFitsLayout) {
    HouseBoardListRow(
        houseworkItem: .makeForPreview(title: "ゴミ出し"),
        showsCompleteButton: true,
        showsMoreButton: true,
        onTapRow: {},
        onTapThanks: nil,
        onTapComplete: {},
        requestInfo: .init(requestee: .init(id: "own", userName: "たいち"), isOwn: true),
        menuContent: {}
    )
    .padding()
    .setupEnvironmentForPreview()
}

#Preview("HouseBoardListRow_同居人へのお願い", traits: .sizeThatFitsLayout) {
    HouseBoardListRow(
        houseworkItem: .makeForPreview(title: "ゴミ出し"),
        showsCompleteButton: true,
        showsMoreButton: true,
        onTapRow: {},
        onTapThanks: nil,
        onTapComplete: {},
        requestInfo: .init(requestee: .init(id: "partner", userName: "はなこ"), isOwn: false),
        menuContent: {}
    )
    .padding()
    .setupEnvironmentForPreview()
}

#Preview("HouseBoardListRow_未完了", traits: .sizeThatFitsLayout) {
    HouseBoardListRow(
        houseworkItem: .makeForPreview(title: "洗濯", point: 20),
        showsCompleteButton: true,
        showsMoreButton: true,
        onTapRow: {},
        onTapThanks: nil,
        onTapComplete: {},
        menuContent: { EmptyView() }
    )
}

#Preview("HouseBoardListRow_未完了_まわした家事", traits: .sizeThatFitsLayout) {
    HouseBoardListRow(
        houseworkItem: .makeForPreview(
            title: "洗濯",
            point: 20,
            postponedFrom: .init(value: .previewDate(year: 2025, month: 12, day: 31))
        ),
        showsCompleteButton: true,
        showsMoreButton: true,
        onTapRow: {},
        onTapThanks: nil,
        onTapComplete: {},
        menuContent: { EmptyView() }
    )
    .setupEnvironmentForPreview()
}

#Preview("HouseBoardListRow_未完了_メモあり", traits: .sizeThatFitsLayout) {
    HouseBoardListRow(
        houseworkItem: .makeForPreview(
            title: "買い出し",
            point: 20,
            memo: .init(text: "", checklist: [.init(id: "1", title: "牛乳", isChecked: false)])
        ),
        showsCompleteButton: true,
        showsMoreButton: true,
        onTapRow: {},
        onTapThanks: nil,
        onTapComplete: {},
        menuContent: { EmptyView() }
    )
}

#Preview("HouseBoardListRow_未完了_メモと画像あり", traits: .sizeThatFitsLayout) {
    HouseBoardListRow(
        houseworkItem: .makeForPreview(
            title: "ゴミ出し",
            point: 20,
            memo: .init(text: "缶とびんは分ける", checklist: []),
            images: [.init(id: "1", storagePath: "path1", uploaderId: "userA")]
        ),
        showsCompleteButton: true,
        showsMoreButton: true,
        onTapRow: {},
        onTapThanks: nil,
        onTapComplete: {},
        menuContent: { EmptyView() }
    )
}

#Preview("HouseBoardListRow_完了", traits: .sizeThatFitsLayout) {
    HouseBoardListRow(
        houseworkItem: .makeForPreview(title: "洗濯", point: 20, state: .completed, executorId: "otherUserId"),
        showsCompleteButton: false,
        showsMoreButton: true,
        onTapRow: {},
        onTapThanks: nil,
        onTapComplete: {},
        menuContent: { EmptyView() }
    )
}

#Preview("HouseBoardListRow_完了_ありがとう未送信", traits: .sizeThatFitsLayout) {
    HouseBoardListRow(
        houseworkItem: .makeForPreview(title: "洗濯", point: 20, state: .completed, executorId: "otherUserId"),
        completionInfo: .init(executors: [.init(id: "otherUserId", userName: "はなこ")], thanksStatus: .notSent),
        profileIcon: ProfileIcon.preview,
        showsCompleteButton: false,
        showsMoreButton: true,
        onTapRow: {},
        onTapThanks: {},
        onTapComplete: {},
        menuContent: { EmptyView() }
    )
}

#Preview("HouseBoardListRow_完了_ありがとう送信済み", traits: .sizeThatFitsLayout) {
    HouseBoardListRow(
        houseworkItem: .makeForPreview(title: "洗濯", point: 20, state: .completed, executorId: "otherUserId"),
        completionInfo: .init(executors: [.init(id: "otherUserId", userName: "はなこ")], thanksStatus: .sent),
        profileIcon: ProfileIcon.preview,
        showsCompleteButton: false,
        showsMoreButton: true,
        onTapRow: {},
        onTapThanks: nil,
        onTapComplete: {},
        menuContent: { EmptyView() }
    )
}

#Preview("HouseBoardListRow_完了_ありがとう受信", traits: .sizeThatFitsLayout) {
    HouseBoardListRow(
        houseworkItem: .makeForPreview(title: "洗濯", point: 20, state: .completed, executorId: "ownUserId"),
        completionInfo: .init(executors: [.init(id: "ownUserId", userName: "たろう")], thanksStatus: .received),
        profileIcon: ProfileIcon.preview,
        showsCompleteButton: false,
        showsMoreButton: true,
        onTapRow: {},
        onTapThanks: nil,
        onTapComplete: {},
        menuContent: { EmptyView() }
    )
}

#Preview("HouseBoardListRow_完了_自分_ありがとうなし", traits: .sizeThatFitsLayout) {
    HouseBoardListRow(
        houseworkItem: .makeForPreview(title: "洗濯", point: 20, state: .completed, executorId: "ownUserId"),
        completionInfo: .init(executors: [.init(id: "ownUserId", userName: "たろう")], thanksStatus: nil),
        profileIcon: ProfileIcon.preview,
        showsCompleteButton: false,
        showsMoreButton: true,
        onTapRow: {},
        onTapThanks: nil,
        onTapComplete: {},
        menuContent: { EmptyView() }
    )
}

#Preview("HouseBoardListRow_完了_複数人で担当", traits: .sizeThatFitsLayout) {
    HouseBoardListRow(
        houseworkItem: .makeForPreview(
            title: "洗濯",
            point: 20,
            state: .completed,
            executors: [
                .init(userId: "ownUserId", percentage: 50, point: 10),
                .init(userId: "otherUserId", percentage: 50, point: 10),
            ]
        ),
        completionInfo: .init(
            executors: [.init(id: "ownUserId", userName: "たろう"), .init(id: "otherUserId", userName: "はなこ")],
            thanksStatus: .notSent
        ),
        profileIcon: ProfileIcon.preview,
        showsCompleteButton: false,
        showsMoreButton: true,
        onTapRow: {},
        onTapThanks: {},
        onTapComplete: {},
        menuContent: { EmptyView() }
    )
}

#Preview("HouseBoardListRow_完了_プロフィール画像あり", traits: .sizeThatFitsLayout) {
    HouseBoardListRow(
        houseworkItem: .makeForPreview(title: "洗濯", point: 20, state: .completed, executorId: "otherUserId"),
        completionInfo: .init(
            executors: [.init(
                id: "otherUserId",
                userName: "はなこ",
                profileImageStoragePath: "Account/otherUserId/ProfileImages/a.jpg"
            )],
            thanksStatus: .notSent
        ),
        profileIcon: ProfileIcon.preview,
        showsCompleteButton: false,
        showsMoreButton: true,
        onTapRow: {},
        onTapThanks: {},
        onTapComplete: {},
        menuContent: { EmptyView() }
    )
}

// 画像を登録している人としていない人で担当した家事は、登録していない人だけ既定のアイコンになる
#Preview("HouseBoardListRow_完了_複数人で担当_プロフィール画像あり", traits: .sizeThatFitsLayout) {
    HouseBoardListRow(
        houseworkItem: .makeForPreview(
            title: "洗濯",
            point: 20,
            state: .completed,
            executors: [
                .init(userId: "ownUserId", percentage: 50, point: 10),
                .init(userId: "otherUserId", percentage: 50, point: 10),
            ]
        ),
        completionInfo: .init(
            executors: [
                .init(
                    id: "ownUserId",
                    userName: "たろう",
                    profileImageStoragePath: "Account/ownUserId/ProfileImages/a.jpg"
                ),
                .init(id: "otherUserId", userName: "はなこ"),
            ],
            thanksStatus: .notSent
        ),
        profileIcon: ProfileIcon.preview,
        showsCompleteButton: false,
        showsMoreButton: true,
        onTapRow: {},
        onTapThanks: {},
        onTapComplete: {},
        menuContent: { EmptyView() }
    )
}

// やらないにした家事は、メニューに出せるアクションが1つも無いのでボタンが並ばない
#Preview("HouseBoardListRow_やらない", traits: .sizeThatFitsLayout) {
    HouseBoardListRow(
        houseworkItem: .makeForPreview(title: "洗濯", point: 20, state: .notTodo),
        showsCompleteButton: false,
        showsMoreButton: false,
        onTapRow: {},
        onTapThanks: nil,
        onTapComplete: {},
        menuContent: { EmptyView() }
    )
}

// 選択モード中は、行のタップで選ぶことを優先してボタンを出さない
#Preview("HouseBoardListRow_未完了_ボタンなし", traits: .sizeThatFitsLayout) {
    HouseBoardListRow(
        houseworkItem: .makeForPreview(title: "洗濯", point: 20),
        showsCompleteButton: false,
        showsMoreButton: false,
        onTapRow: {},
        onTapThanks: nil,
        onTapComplete: {},
        menuContent: { EmptyView() }
    )
}
#endif
