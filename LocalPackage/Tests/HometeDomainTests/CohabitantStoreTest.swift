//
//  CohabitantStoreTest.swift
//  hometeTests
//
//  Created by Taichi Sato on 2026/01/12.
//

@testable import HometeDomain
import Observation
import Testing

@MainActor
struct CohabitantStoreTest {

    private let inputCohabitantId = "testCohabitantId"
    private let inputOwnId = "testOwnId"
    private let inputListenerId = "cohabitantListenerKey"

    @Test("パートナーの監視中に、まだキャッシュしていないメンバーの場合はパートナーのリストにキャッシュとして追加し、cohabitant_member_countユーザープロパティを更新する")
    // swiftlint:disable:next function_body_length
    func addSnapshotListenerIfNeeded_add_member_case() async {
        // Arrange

        let selfId = "selfId"
        let newMemberId = "newMemberId"
        let newMemberUserName = "新しいメンバー"
        let expectedAccount = Account(
            id: newMemberId,
            userName: newMemberUserName,
            cohabitantId: inputCohabitantId
        )
        let inputCohabitantData = CohabitantData(
            id: inputCohabitantId,
            members: [selfId, newMemberId]
        )

        let (stream, continuation) = AsyncThrowingStream<CohabitantData?, Error>.makeStream()

        await confirmation(expectedCount: 1) { confirmation in
            let store = CohabitantStore(
                members: [.init(id: selfId, userName: "自分")],
                ownId: selfId,
                cohabitantClient: .init(
                    addSnapshotListener: { listenerId, cohabitantId in
                        #expect(listenerId == inputListenerId)
                        #expect(cohabitantId == inputCohabitantId)
                        return stream
                    }
                ),
                accountInfoClient: .init(fetch: { userId in
                    // Assert

                    #expect(userId == newMemberId)
                    return expectedAccount
                }),
                analyticsClient: .init(setUserProperty: { property in
                    confirmation()
                    #expect(property == .cohabitantMemberCount(2))
                })
            )

            // Act

            await store.addSnapshotListenerIfNeeded(inputCohabitantId, ownId: selfId)

            // Assert

            let waiterForUpdateMembers = Task {
                await withCheckedContinuation { continuation in
                    ObservationHelper.continuousObservationTracking {
                        store.members
                    } onChange: {
                        continuation.resume(returning: ())
                    }
                }
            }

            continuation.yield(inputCohabitantData)
            await waiterForUpdateMembers.value
            continuation.finish()
            await store.removeSnapshotListener()

            #expect(store.members.value.count == 2)
            #expect(store.members.value.contains(.init(id: newMemberId, userName: newMemberUserName)))
        }
    }

    @Test("監視中のストリームがエラーで終了した場合は、ロード状態を失敗にする")
    func addSnapshotListenerIfNeeded_stream_failure_case() async {
        // Arrange

        let (stream, continuation) = AsyncThrowingStream<CohabitantData?, Error>.makeStream()
        let store = CohabitantStore(
            cohabitantClient: .init(addSnapshotListener: { _, _ in stream })
        )
        await store.addSnapshotListenerIfNeeded(inputCohabitantId, ownId: inputOwnId)

        let waiterForLoadState = Task {
            await withCheckedContinuation { continuation in
                ObservationHelper.continuousObservationTracking {
                    store.loadState
                } onChange: {
                    continuation.resume(returning: ())
                }
            }
        }

        // Act

        continuation.finish(throwing: DomainError.noNetwork)

        // Assert

        await waiterForLoadState.value
        #expect(store.loadState == .failed(.noNetwork))
    }

    @Test("エラーで監視が終了したあとに再度監視を開始すると、リスナーが再登録される")
    func addSnapshotListenerIfNeeded_retry_after_failure_case() async {
        // Arrange

        let (stream, continuation) = AsyncThrowingStream<CohabitantData?, Error>.makeStream()
        continuation.finish(throwing: DomainError.noNetwork)

        await confirmation(expectedCount: 2) { confirmation in
            let store = CohabitantStore(
                cohabitantClient: .init(addSnapshotListener: { _, _ in
                    confirmation()
                    return stream
                })
            )
            await store.addSnapshotListenerIfNeeded(inputCohabitantId, ownId: inputOwnId)
            // 失敗の処理が終わるまで、リスナータスクに実行機会を与える
            for _ in 0 ..< 10 where store.loadState != .failed(.noNetwork) {
                await Task.yield()
            }

            // Act

            await store.addSnapshotListenerIfNeeded(inputCohabitantId, ownId: inputOwnId)
        }
    }

    @Test("別のグループの購読を開始すると、前のグループの購読を解除してメンバーを引き継がない")
    func addSnapshotListenerIfNeededSwitchesToAnotherCohabitant() async {
        await confirmation("前のグループの購読を解除する") { removedListener in
            // Arrange: 前のグループのメンバーを取得済みの状態にする

            let nextCohabitantId = "nextCohabitantId"
            let store = CohabitantStore(
                members: [.init(id: inputOwnId, userName: "自分")],
                ownId: inputOwnId,
                cohabitantClient: .init(
                    addSnapshotListener: { _, _ in .init { $0.finish() } },
                    removeSnapshotListener: { _ in
                        removedListener()
                    }
                )
            )
            await store.addSnapshotListenerIfNeeded(inputCohabitantId, ownId: inputOwnId)

            // Act

            await store.addSnapshotListenerIfNeeded(nextCohabitantId, ownId: inputOwnId)

            // Assert: 解除しないまま張り直すと、前のグループのリスナーが誰にも止められなくなる

            #expect(store.members == CohabitantMemberList(value: [], ownId: inputOwnId))
        }
    }

    @Test("購読の準備中に解除された場合は、購読を張らずに解除する")
    func addSnapshotListenerIfNeededAbortsWhenRemovedDuringSetup() async {
        await confirmation("明示的な解除と、準備した購読の畳み込みで2回解除される", expectedCount: 2) { confirmation in
            // Arrange

            let gate = TestGate()
            let store = CohabitantStore(
                cohabitantClient: .init(
                    addSnapshotListener: { _, _ in
                        await gate.wait()
                        return .init { $0.finish() }
                    },
                    removeSnapshotListener: { _ in
                        confirmation()
                    }
                )
            )

            // Act: 購読の準備中にサインアウト（解除）が割り込んだ状況を再現する

            let task = Task {
                await store.addSnapshotListenerIfNeeded(inputCohabitantId, ownId: inputOwnId)
            }
            await gate.waitUntilArrived()
            await store.removeSnapshotListener()
            gate.open()

            await task.value

            // Assert: removeSnapshotListenerが2回呼ばれる（confirmationで検証）
        }
    }

    @Test("取得済みのメンバーを取り直すと、自分以外のメンバーの名前・プロフィール画像を最新のものに差し替える")
    func refreshMemberProfiles() async {
        // Arrange

        let store = CohabitantStore(
            members: [
                .init(id: inputOwnId, userName: "自分"),
                .init(
                    id: "partnerId",
                    userName: "はなこ",
                    profileImageStoragePath: "Account/partnerId/ProfileImages/old.jpg"
                ),
            ],
            ownId: inputOwnId,
            accountInfoClient: .init(fetch: { userId in
                #expect(userId == "partnerId")
                return Account(
                    id: "partnerId",
                    userName: "はなちゃん",
                    cohabitantId: "testCohabitantId",
                    profileImageStoragePath: "Account/partnerId/ProfileImages/new.jpg"
                )
            })
        )

        // Act

        await store.refreshMemberProfiles()

        // Assert

        #expect(store.members == CohabitantMemberList(
            value: [
                .init(id: inputOwnId, userName: "自分"),
                .init(
                    id: "partnerId",
                    userName: "はなちゃん",
                    profileImageStoragePath: "Account/partnerId/ProfileImages/new.jpg"
                ),
            ],
            ownId: inputOwnId
        ))
    }

    @Test("取り直している間に購読を解除したら、前のグループのメンバーを差し替えない")
    func refreshMemberProfilesAbortsWhenRemoved() async {
        // Arrange

        let gate = TestGate()
        let initialMembers: Set<CohabitantMember> = [
            .init(id: inputOwnId, userName: "自分"),
            .init(id: "partnerId", userName: "はなこ"),
        ]
        let store = CohabitantStore(
            members: initialMembers,
            ownId: inputOwnId,
            accountInfoClient: .init(fetch: { _ in
                await gate.wait()
                return Account(id: "partnerId", userName: "はなちゃん", cohabitantId: "testCohabitantId")
            })
        )

        // Act

        let task = Task { await store.refreshMemberProfiles() }
        await gate.waitUntilArrived()
        await store.removeSnapshotListener()
        gate.open()
        await task.value

        // Assert

        #expect(store.members == CohabitantMemberList(value: initialMembers, ownId: inputOwnId))
    }

    @Test(
        "自分のアカウントが変わったら、メンバー一覧の自分の名前・プロフィール画像を差し替え、別のアカウントは反映しない",
        arguments: [
            (
                "testOwnId",
                CohabitantMember(
                    id: "testOwnId",
                    userName: "じろう",
                    profileImageStoragePath: "Account/testOwnId/ProfileImages/a.jpg"
                )
            ),
            ("anotherId", CohabitantMember(id: "testOwnId", userName: "自分")),
        ]
    )
    func applyOwnAccount(accountId: String, expectedOwn: CohabitantMember) {
        // Arrange

        let partner = CohabitantMember(id: "partnerId", userName: "はなこ")
        let store = CohabitantStore(members: [.init(id: inputOwnId, userName: "自分"), partner], ownId: inputOwnId)

        // Act

        store.applyOwnAccount(Account(
            id: accountId,
            userName: "じろう",
            cohabitantId: inputCohabitantId,
            profileImageStoragePath: "Account/\(accountId)/ProfileImages/a.jpg"
        ))

        // Assert

        #expect(store.members == CohabitantMemberList(value: [expectedOwn, partner], ownId: inputOwnId))
    }

}
