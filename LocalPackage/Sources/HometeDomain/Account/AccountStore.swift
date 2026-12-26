//
//  AccountStore.swift
//  homete
//
//  Created by 佐藤汰一 on 2025/08/03.
//

import Observation

@MainActor
@Observable
public final class AccountStore {

    public private(set) var account: Account?
    private var listenerTask: Task<Void, Never>?

    private let accountListenerKey = "accountListenerKey"
    private let accountInfoClient: AccountInfoClient

    public init(
        accountInfoClient: AccountInfoClient = .previewValue,
        account: Account? = nil
    ) {
        self.accountInfoClient = accountInfoClient
        self.account = account
    }

    /// アカウント情報をロードし、オンメモリにキャッシュする
    /// - Returns: ロードしたアカウント情報を返す（アカウントがない場合はnilを返す）
    /// - Throws: 取得に失敗した場合（App Checkの検証失敗・権限エラー・通信エラーなど）。
    ///           アカウントが無いこととは区別し、未登録として会員登録へ進ませない
    @discardableResult
    public func load(_ auth: AccountAuthResult) async throws -> Account? {
        account = try await accountInfoClient.fetch(auth.id)
        return account
    }

    /// Firestore上のアカウント情報を取り直し、オンメモリのキャッシュを更新する
    /// - Note: ログイン後にサーバ側でアカウントが消えているケースを、
    ///         後続の処理が`preconditionFailure`で落ちる前に検知するために使う
    /// - Throws: アカウントを保持していない、またはFirestoreにアカウントが無い場合は`DomainError.accountNotFound`
    public func reload() async throws {
        guard let account else { throw DomainError.accountNotFound }
        guard let fetchedAccount = try await accountInfoClient.fetch(account.id) else {
            throw DomainError.accountNotFound
        }
        self.account = fetchedAccount
    }

    public func registerAccount(auth: AccountAuthResult, userName: UserName) async throws -> Account {
        let newAccount = Account(id: auth.id, userName: userName.value, cohabitantId: nil)
        try await accountInfoClient.insertOrUpdate(newAccount)
        account = newAccount
        return newAccount
    }

    /// 自分のユーザー名を変える
    /// - Note: ユーザー名のフィールドだけを書く。保持しているアカウントが購読の反映前で古くても、
    ///         サーバー側で変わった`cohabitantId`・`isPremium`などを古い値で書き戻さない
    /// - Throws: 書き込みに失敗した場合。保持しているアカウントは変えない。
    ///           アカウントを保持していない場合は`DomainError.accountNotFound`
    public func updateUserName(_ userName: UserName) async throws {
        guard let accountId = account?.id else { throw DomainError.accountNotFound }
        try await accountInfoClient.updateUserName(accountId, userName.value)
        // 書いている間にサインアウトして別のアカウントに切り替わっていたら、そのアカウントには反映しない
        guard let account, account.id == accountId else { return }
        // 書いている間に購読で変わったほかのフィールドを残すため、書き終えた時点のアカウントの名前だけを差し替える
        self.account = account.replacingUserName(userName.value)
    }

    /// FCMトークンをログイン中のアカウントに紐づけて保存する
    /// - Note: トークンはAccount本体に持たないため、保持しているアカウント情報は変わらない
    public func registerFcmToken(_ fcmToken: String) async {
        guard let account else { return }

        do {
            try await accountInfoClient.updateFcmToken(account.id, fcmToken)
        } catch {
            print("failed to update fcmToken: \(error)")
        }
    }

    /// 自分のアカウントの購読を開始し、サーバー側で更新された内容をオンメモリに反映する
    /// - Note: 招待リンク経由で相手が参加すると、Cloud Functionsが発行者の`cohabitantId`を更新する。
    ///         クライアントからの書き込みではないため、購読していないと再起動するまでグループ未所属のままになる
    public func startObservingIfNeeded(_ accountId: String) async {
        // すでに購読中の場合は何もしない
        if listenerTask != nil { return }

        let stream = await accountInfoClient.addSnapshotListener(accountListenerKey, accountId)

        // 購読の準備中にサインアウトが起きた場合、`stopObserving()`は`listenerTask`が未設定なので
        // 空振りする。そのまま購読を張ると解除されないまま残るため、ここで畳む
        guard !Task.isCancelled else {
            await accountInfoClient.removeSnapshotListener(accountListenerKey)
            return
        }

        listenerTask = Task {
            do {
                for try await account in stream {
                    // 削除（退会）の通知はサインアウト側の処理に任せ、ここではnilで上書きしない
                    guard let account else { continue }
                    self.account = account
                }
            } catch {
                // 購読を継続できなくなった場合は、再度購読できるようにタスクを解放する
                print("error occurred at account snapshot listener: \(error)")
                listenerTask = nil
            }
        }
    }

    /// 自分のアカウントの購読を停止する
    public func stopObserving() async {
        listenerTask?.cancel()
        await listenerTask?.value
        listenerTask = nil
        await accountInfoClient.removeSnapshotListener(accountListenerKey)
    }

    /// 保持しているアカウント情報をクリアする
    public func clear() {
        account = nil
    }

    /// 保持しているアカウント情報のグループIDのみを差し替える
    /// - Note: サーバ側（Cloud Functions）でアカウントを更新済みのケース用。
    ///         Firestoreへは書き込まず、オンメモリの状態だけを同期する
    public func applyCohabitantId(_ cohabitantId: String) {
        guard let account,
              account.cohabitantId != cohabitantId else { return }

        self.account = Account(
            id: account.id,
            userName: account.userName,
            cohabitantId: cohabitantId,
            isPremium: account.isPremium,
            profileImageStoragePath: account.profileImageStoragePath
        )
    }

    /// 保持しているアカウント情報のプロフィール画像の保存先のみを差し替える
    /// - Note: 保存先は`ProfileImageUseCase`が書き込み済み。購読の反映を待たずに、保存した画像を画面に出すため
    /// - Parameter accountId: 保存先を書き込んだアカウント。保存している間に別のアカウントへ切り替わっていたら反映しない
    public func applyProfileImageStoragePath(_ storagePath: String, accountId: String) {
        guard let account,
              account.id == accountId,
              account.profileImageStoragePath != storagePath else { return }
        self.account = account.replacingProfileImageStoragePath(storagePath)
    }

}
