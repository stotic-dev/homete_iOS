//
//  MemberShareSummary.swift
//  LocalPackage
//

import HometeResources
import SwiftUI

/// メンバーごとの分担を、メンバーの色で塗り分けた1本のバーと、名前と値の一覧で見せる
///
/// バーの色は`MemberChartPalette`と同じく、渡された並び（自分が先頭）の順に割り当てる。
/// 値が0のメンバーはバーに出さず、一覧には出す。
///
/// 一覧の行は「色の点・プロフィール画像・名前・値」の順に並べる。色の点はバーの凡例なので、画像を出すときも残す。
/// 画像の読み込みは持たず、`profileIcon`をロジックを持つView（`XxxFeature`）から差し込んでもらう。
public struct MemberShareSummary<ProfileIconContent: View>: View {

    let items: [Item]
    let profileIcon: (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent

    /// - Parameters:
    ///   - items: 並べるメンバーと値（自分が先頭）
    ///   - profileIcon: プロフィール画像。保存先と直径から、読み込んで表示するViewを返す
    public init(
        items: [Item],
        @ViewBuilder profileIcon: @escaping (_ storagePath: String?, _ diameter: CGFloat) -> ProfileIconContent
    ) {
        self.items = items
        self.profileIcon = profileIcon
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: .space16) {
            MemberShareBar(values: items.map(\.value))
                .accessibilityHidden(true)
            VStack(spacing: .space8) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    row(item, color: MemberChartPalette.color(at: index))
                }
            }
        }
    }

}

public extension MemberShareSummary where ProfileIconContent == EmptyView {

    /// プロフィール画像を出さない一覧。画像を読み込めないところ（App Intentのスニペットなど）で使う
    init(items: [Item]) {
        self.init(items: items, profileIcon: { _, _ in EmptyView() })
    }

}

public extension MemberShareSummary {

    typealias Item = MemberShareSummaryItem

}

/// `MemberShareSummary`に並べるメンバー1人分の値
public struct MemberShareSummaryItem: Identifiable, Sendable {

    public let id: String
    /// メンバーの名前。ユーザーが入力した文字なので翻訳しない
    public let name: String
    /// メンバーのプロフィール画像の保存先。未登録なら`nil`
    public let profileImageStoragePath: String?
    /// バーの長さの元にする値
    public let value: Int
    /// 一覧の右側に出す値の説明（例: 3件・60pt）
    public let detail: LocalizedStringResource

    public init(
        id: String,
        name: String,
        value: Int,
        detail: LocalizedStringResource,
        profileImageStoragePath: String? = nil
    ) {
        self.id = id
        self.name = name
        self.profileImageStoragePath = profileImageStoragePath
        self.value = value
        self.detail = detail
    }

}

// MARK: - UI定義

private extension MemberShareSummary {

    func row(_ item: Item, color: Color) -> some View {
        HStack(spacing: .space8) {
            Circle()
                .fill(color)
                .frame(width: 10, height: 10)
            // 色の点・画像・名前の順に並べる組み方なので、ProfileNameLabelではなく画像だけを差し込む
            profileIcon(item.profileImageStoragePath, Self.profileIconDiameter)
                .accessibilityHidden(true)
            Text(verbatim: item.name)
                .font(with: .body)
                .foregroundStyle(.textPrimary)
                .lineLimit(1)
            Spacer(minLength: .space8)
            Text(item.detail)
                .font(with: .headLineS)
                .monospacedDigit()
                .foregroundStyle(.textPrimary)
        }
        .accessibilityElement(children: .combine)
    }

    /// プロフィール画像の直径。名前の文字（`body`）と並べて浮かない、`ProfileNameLabel`の`.medium`と同じ大きさ
    static var profileIconDiameter: CGFloat {
        28
    }

}

/// 値の割合で塗り分けた、角の丸い1本のバー
struct MemberShareBar: View {

    let values: [Int]

    private let height: CGFloat = 12
    private let gap: CGFloat = 2

    var body: some View {
        GeometryReader { geometry in
            let total = values.reduce(0, +)
            if total > 0 {
                let segments = values.enumerated().filter { $0.element > 0 }
                let width = geometry.size.width - gap * CGFloat(segments.count - 1)
                HStack(spacing: gap) {
                    ForEach(segments, id: \.offset) { index, value in
                        Capsule()
                            .fill(MemberChartPalette.color(at: index))
                            .frame(width: width * CGFloat(value) / CGFloat(total))
                    }
                }
            } else {
                // まだ誰も実績が無いときは、空の器だけを見せる
                Capsule()
                    .fill(.fillAccentSubtle)
            }
        }
        .frame(height: height)
    }

}

#if DEBUG
#Preview("MemberShareSummary_2人", traits: .sizeThatFitsLayout) {
    MemberShareSummary(
        items: [
            .init(
                id: "1",
                name: "たいち",
                value: 580,
                detail: "29件・580pt",
                profileImageStoragePath: "Account/1/ProfileImages/a.jpg"
            ),
            .init(id: "2", name: "はなこ", value: 420, detail: "21件・420pt"),
        ],
        profileIcon: ProfileIcon.preview
    )
    .padding(.space16)
}

#Preview("MemberShareSummary_実績0のメンバーあり", traits: .sizeThatFitsLayout) {
    MemberShareSummary(
        items: [
            .init(id: "1", name: "たいち", value: 60, detail: "3件・60pt"),
            .init(id: "2", name: "はなこ", value: 0, detail: "0件・0pt"),
            .init(id: "3", name: "じろう", value: 20, detail: "1件・20pt"),
        ],
        profileIcon: ProfileIcon.preview
    )
    .padding(.space16)
}

#Preview("MemberShareSummary_全員0", traits: .sizeThatFitsLayout) {
    MemberShareSummary(
        items: [
            .init(id: "1", name: "たいち", value: 0, detail: "0件・0pt"),
            .init(id: "2", name: "はなこ", value: 0, detail: "0件・0pt"),
        ],
        profileIcon: ProfileIcon.preview
    )
    .padding(.space16)
}

// 名前が長いときは、点と画像と値を縮めずに名前の末尾を省略する
#Preview("MemberShareSummary_長い名前", traits: .sizeThatFitsLayout) {
    MemberShareSummary(
        items: [
            .init(id: "1", name: "じゅげむじゅげむごこうのすりきれかいじゃりすいぎょ", value: 580, detail: "29件・580pt"),
            .init(id: "2", name: "はなこ", value: 420, detail: "21件・420pt"),
        ],
        profileIcon: ProfileIcon.preview
    )
    .padding(.space16)
}

// 画像を読み込めないところ（App Intentのスニペット）では、画像を出さずに点と名前を並べる
#Preview("MemberShareSummary_画像なし", traits: .sizeThatFitsLayout) {
    MemberShareSummary(items: [
        .init(id: "1", name: "たいち", value: 580, detail: "29件・580pt"),
        .init(id: "2", name: "はなこ", value: 420, detail: "21件・420pt"),
    ])
    .padding(.space16)
}
#endif
