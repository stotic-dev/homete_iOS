# CLIと行動テストでアプリの振る舞いを確かめる

> この仕組みを入れた背景は [ADR-0072](../adr/0072-app-core-view-models-and-behavior-cli.md) を参照。
> いくつもの画面から開くシートを、開く元の画面の代役から動かしている経緯は [ADR-0077](../adr/0077-housework-memo-edit-view-model-and-host-fixture.md) を参照。
> 家事詳細を、開く元の画面の代役から動かしている経緯は [ADR-0078](../adr/0078-housework-detail-view-model-and-host-fixture.md) を参照。
> 端末内の保存を本物で通し、行動テストをLinux（Ubuntu）のCIで流している経緯は [ADR-0080](../adr/0080-split-persistence-target-and-linux-behavior-ci.md) を参照。
> 一番下の画面を、画面ごとの名前・状態・操作の求め方を持つstructにしている経緯は [ADR-0085](../adr/0085-introspection-root-as-per-screen-closures.md) を参照。
> 画面をまたぐpushを、一番下の画面の上に重ねて `screenStack` で表している経緯は [ADR-0086](../adr/0086-cross-screen-navigation-in-cli-screen-stack.md) を参照。

`AgentToolsPackage` の `homete-cli` と行動テストは、`HometeAppCore` のViewModel（iOSのアプリが使うものと同じ）を、
シミュレーターを起動せずに動かす。ViewModelにした画面の振る舞いを短い周期で確かめるときは、まずここで確かめる。

| 道具 | 使いどころ |
|---|---|
| `make run-cli` | 画面の状態と操作を対話的に確かめる。実装の途中で「この操作でこうなるか」を見る |
| `make test-behavior` | 一連の振る舞いを行動テストとして残し、CIで流し続ける |
| `make test-affected` | ViewModel単体（`HometeAppCoreTests`）・Store（`HometeDomainTests`）のユニットテスト |

見た目（レイアウト・文言）は確かめられない。それはVRTとシミュレーターで確かめる（`swift-code-verification`・`simulator-e2e-check` スキル）。

いまCLIから動かせる画面は次のとおり。名前は `currentScreen` に出る値（`ScreenName`）で、シナリオの中身は下の「シナリオ」、操作は「今ある操作」にある。ほかの画面は、ViewModelにしたときに足す（下の「画面・操作・シナリオを足す」）。

| 画面 | シナリオ | 始めたときの `currentScreen` | そこから開ける画面 |
|---|---|---|---|
| 今日の家事 | `empty`・`today`・`complete-fails-once`・`completed-by-partner`・`template-registered-by-partner` | `todayHousework` | `houseworkComplete` |
| ダッシュボード（今日の家事・貢献度のサマリーカード・励ましのカード・やり残している家事） | `dashboard*`・`contribution*` | `dashboard` | `houseworkComplete`・`contributionAnalytics`。pushで `thanksTargetList`（その上に `pastThanksTargetList`）・`incompleteHouseworkList`（その上に `houseworkDetail`）・`houseworkDetail` |
| 家事ボード | `board*` | `houseworkBoard` | `houseworkRegister`・`houseworkBoardDatePicker`・`houseworkComplete`・`houseworkThanks`・`houseworkAddHelper`・`houseworkRequest`。pushで `houseworkDetail` |
| 今日の未完了の家事の一覧 | `incomplete-list*` | `incompleteHouseworkList` | `houseworkComplete`（家事詳細は、ダッシュボードからpushで開いたときだけ開ける） |
| 家事詳細（代役 `houseworkDetailHost` から開く） | `detail*` | `houseworkDetail` | `houseworkComplete`・`houseworkMemoEdit`・`houseworkAddHelper`・`houseworkRequest`・`houseworkPostponeDatePicker`・`houseworkThanks`・`houseworkImagePicker`・`houseworkImageViewer` |
| ありがとうを伝えられる家事の一覧（今日・過去） | `thanks-today*`・`thanks-fails-once`・`thanks-past*` | `thanksTargetList`・`pastThanksTargetList` | `houseworkThanks` |
| 家事メモの編集シート（代役 `memoEditHost` から開く） | `memo-*` | `houseworkMemoEdit` | なし |
| 家事の登録シート（代役 `registerHouseworkHost` から開く） | `register*` | `registerHouseworkHost` | `registerHousework`・`houseworkMemoEdit` |
| 家事テンプレート | `template-none`・`template-weekly`・`template-other-editor`・`template-conflict`・`template-load-fails-once`・`template-save-fails-once` | `houseworkTemplate` | `houseworkTemplateDetail`・`houseworkTemplateItemEdit`・`houseworkMemoEdit` |
| いつもの家事の管理 | `frequent-*` | `frequentHouseworkManagement` | `frequentHouseworkCategory`・`frequentHouseworkEdit`・`frequentHouseworkImport`・`houseworkMemoEdit` |
| 設定 | `setting`・`setting-anonymous`・`setting-premium`・`setting-invitation-fails` | `setting` | `settingInvitationShare`。pushで `settingNotification`（`settingNotificationGuide`）・`subscriptionManagement`（プレミアムプランのとき）・`inquiryList`（`inquiryDetail`）・`debugMenu`・`licenseList`（その上に `licenseDetail`）。全画面で `houseworkTemplate`・`frequentHouseworkManagement`・`paywall`（無料プランのとき）。シートで `profileSetting`・`accountLink`（Apple連携していないとき） |
| 通知設定 | `setting-notification*` | `settingNotification`・`settingNotificationGuide` | なし |
| プロフィール設定 | `profile*` | `profileSetting` | `profileImageCrop` |
| お問い合わせ | `inquiries*` | `inquiryList` | `inquiryCreation`・`inquiryDetail` |
| サブスクリプションの管理 | `subscription-management*` | `subscriptionManagement` | `subscriptionManagementPaywall` |
| デバッグメニュー | `debug-menu*` | `debugMenu` | `debugMenuFullScreen` |
| ペイウォール（代役 `paywallHost` から開く） | `paywall*` | `paywall` | なし |
| お知らせ（代役 `announcementListHost` から開く） | `announcements*` | `announcementListHost` | `announcementList`・`announcementDetail` |
| ログイン前の説明画面 | `welcome*` | `welcome` | `login` |
| アカウント連携（代役 `accountLinkHost` から開く） | `account-link*` | `accountLink` | なし |
| アカウント登録直後のオンボーディング | `onboarding*` | `onboardingRegistration` | `partnerRegistration`・`onboardingShareSheet`・`onboardingCohabitantRegistration`・`onboardingCohabitantJoin`・`accountLink`・`onboardingNotificationPermission`・`premiumIntroduction`・`onboardingPaywall` |
| 招待リンクからグループに参加する画面（代役 `cohabitantJoinHost` から開く） | `join*` | `cohabitantJoin` | なし |
| 同居人の登録（P2P。代役 `cohabitantRegistrationHost` から開く） | `p2p-registration*` | `cohabitantRegistration` | `cohabitantRegistrationShareSheet` |
| 起動（`AppLaunchViewModel`） | `launch-*` | `launching` から、ログインの状態に応じて `welcome`・`onboardingRegistration`・ホーム・`launchAccountLink`・`launchForceUpdate`・`launchMaintenance` | 説明画面・オンボーディングは、それぞれの画面と同じ操作で進める。案内・Apple連携の中身は、それぞれの画面のシナリオで動かす |
| ホーム（タブ。`AppTabViewModel`） | `launch-logged-in`・`launch-thanks-received`・`launch-not-joined` | 選んでいるタブの中身（`dashboard`）。グループに入っていなければ `launchHome` | `selectAppTab` で `dashboard`・`houseworkBoard` を切り替え、その中でダッシュボード・家事ボードと同じ画面を開ける。`openJoin` で `cohabitantJoin` を全画面で重ねる |

`*` は、その名前で始まるシナリオすべて。

一番下の画面はシナリオで決まる。メモの編集シートは家事・テンプレート・いつもの家事のどこからでも開く共通のシートなので、開く元の画面は代役（`FixtureMemoEditHost`。画面名 `memoEditHost`）にしている。代役は、保存されたメモを自分のメモにして `memoEditHost.memo` に出すことと、シートを開き直すことだけをする。

家事詳細も、今日の家事・家事ボードなどいくつもの画面から開くので、開く元の画面は代役（`FixtureHouseworkDetailHost`。画面名 `houseworkDetailHost`）にしている。代役は、家事の一覧にある最新の記録で詳細を開くことと、「やらない」にした・別の日へまわして詳細が閉じた結果を `houseworkDetailHost.outcome` に出すことだけをする。`houseworkDetailHost.housework` には、家事の一覧にあるその家事の最新の記録が入る。

家事の登録シートも、ダッシュボード・家事ボードの「＋」から開くので、開く元の画面は代役（`FixtureRegisterHouseworkHost`。画面名 `registerHouseworkHost`）にしている。代役は、シートを出すときにその時点のいつもの家事・プランを渡すことと、登録した・登録せずに閉じた結果を `registerHouseworkHost.lastOutcome` に出すことだけをする。家事テンプレートのStoreは渡していないので、繰り返しは設定できない（iOSでテンプレートを読み込めていないときと同じ）。

ダッシュボード（`DashboardViewModel`。画面名 `dashboard`）は、今日の家事・貢献度のサマリーカード・やり残している家事を子のViewModelに持ち、一番下の画面になる。貢献度のサマリーカードと分析画面は、ダッシュボードから確かめる。
グループの購読はfixture（`FixtureCohabitantBackend`）にしていて、購読のたびにグループを1回届けて終わる（終わらない購読を残さない）。家事詳細・今日の未完了の家事の一覧・ありがとうの一覧へは、ダッシュボードの上にpushで重ねて開ける（下の「画面をまたぐpush」）。今日の家事・やり残している家事の行のメニュー（クイックアクション）は、家事ボード・今日の未完了の家事の一覧と同じ `menu` で動かせ、行ごとに選べる操作は `dashboard.rowMenuActions` に出る。
`today` などの「今日の家事」だけのシナリオは、今日の家事（`TodayHouseworkViewModel`。画面名 `todayHousework`）を一番下の画面にしたまま残している。

## CLIを動かす

```bash
make run-cli                                  # シナリオ today（今日の家事が3件）で起動
make run-cli SCENARIO=complete-fails-once     # シナリオを選ぶ
make run-cli SCENARIO=memo-edit               # メモの編集シートから始める
make run-cli SCENARIO=profile                 # プロフィール設定から始める
```

標準入力から1行に1つのコマンドを受け取り、標準出力へ1行に1つのJSONを返す。ビルドのログ・Storeの`print`などの診断は標準エラー出力に出るので、
標準出力はそのままJSONとして読める。

| コマンド | 返すもの |
|---|---|
| `ls` | 今の画面・状態・実行できる操作（`snapshot`） |
| `do <JSON>` | 操作を実行し、非同期の処理（書き込み）が終わった後の `snapshot` |
| `send <JSON>` | 操作を実行し、非同期の処理を待たずにすぐの `snapshot`。応答の前に次の操作を送る（完了を押して、応答の前にほめる演出を見せ終える）ときに使う。続く `do` か `ls` が処理の終わりを待つ |
| `scenarios` | 選べるシナリオ |
| `quit` | 終了する |

まとめて流すときはパイプで渡す。

```bash
printf '%s\n' \
  'do {"action":"complete","arguments":{"id":"laundry"}}' \
  'do {"action":"selectEffort","arguments":{"effort":"hard"}}' \
  'do {"action":"toggleMember","arguments":{"userId":"partner"}}' \
  'do {"action":"save"}' \
  'do {"action":"finishPraise"}' \
  | make run-cli 2>/dev/null
```

### 出力

```json
{"ok":true,"snapshot":{"availableActions":[{"arguments":[],"name":"dismiss","summary":"シートを下へスワイプして閉じる"}, …],
  "currentScreen":"houseworkComplete",
  "houseworkComplete":{"completedPoint":12,"effort":"hard","executors":[{"percentage":50,"userId":"own"},{"percentage":50,"userId":"partner"}],
    "houseworkId":"laundry","isCompleting":false,"selectableMembers":[{"userId":"own","userName":"たいち"},{"profileImageStoragePath":"Account/partner/ProfileImages/partner.jpg","userId":"partner","userName":"はなこ"}],"title":"洗濯","totalPoint":12},
  "todayHousework":{"completedCount":2,"incomplete":[{"id":"cleaning","point":20,"title":"掃除"}],"totalCount":3}}}
```

- `currentScreen` は一番上に出ている画面。`availableActions` はその画面（と、それを出している親のシートを閉じる操作）で実行できる操作だけが並ぶ
- iOSの画面で押せない・出ていない操作も並ばない。完了を押した後は入力と `save`・`close` が無く `finishPraise` が並ぶ（`dismiss` は応答を待っている間も並ぶ）。`dismissError` はエラーが出ているときだけ並ぶ
- 完了にするシートは、`finishPraise` で応答を待たずに閉じる。閉じた後に完了の書き込みが失敗したら、シートを出した画面にエラーを出す（家事ボードは `houseworkBoard.error`、ダッシュボードは `dashboard.quickActionError`、今日の家事は `todayHousework.error`、家事詳細は `houseworkDetail.error`、未完了の家事の一覧は `incompleteHouseworkList.error`）
- 一番下の画面に関係ない項目は出ない。メモのシナリオでは `todayHousework` が無く、`memoEditHost`（とシートを出している間は `houseworkMemoEdit`）が入る
- 未完了の家事は、iOSと同じくポイントの大きい順に並ぶ
- 受け付けられない操作は `{"ok":false,"error":{"code":"…","message":"…"}}` で返り、続くコマンドも受け付ける

| `error.code` | 意味 |
|---|---|
| `invalidRequest` | JSONとして読めない・不明なコマンド |
| `unknownAction` | そういう名前の操作は無い |
| `actionNotAvailable` | 今の画面・状態では実行できない（シートが出ている間の背景の操作など） |
| `invalidArguments` | 引数が足りない・余っている・値が読めない |

### 今ある操作

| 画面 | 操作 | ViewModelへ送るAction |
|---|---|---|
| `todayHousework` | `complete`（`id`。未完了の家事があるときだけ） | `TodayHouseworkViewModel.Action.completeTapped` |
| `houseworkComplete` | `selectEffort`（`effort`: `normal`・`hard`・`veryHard`） | `HouseworkCompleteViewModel.Action.effortSelected` |
| `houseworkComplete` | `toggleMember`（`userId`） | `.memberToggled` |
| `houseworkComplete` | `save`（完了にできるときだけ） | `.completeTapped` |
| `houseworkComplete` | `close`（完了にする前だけ） | `.closeTapped` |
| `houseworkComplete` | `dismiss`（完了にしている途中は無い） | `TodayHouseworkViewModel.Action.completionDismissed`（シートを下へスワイプ） |
| `houseworkComplete` | `finishPraise`（完了にした後だけ） | `.praiseFinished` |
| `houseworkComplete` | `dismissError`（エラーが出ているときだけ） | `.errorDismissed` |
| `memoEditHost` | `openMemo` | 代役が`HouseworkMemoEditViewModel`を作ってシートを出す |
| `houseworkMemoEdit` | `inputText`（`text`。入力欄の内容を置き換える） | `HouseworkMemoEditViewModel.Action.textChanged` |
| `houseworkMemoEdit` | `addItem`（項目を足せるときだけ。IDは `item-1` から順に振る） | `.itemAddTapped` |
| `houseworkMemoEdit` | `editItem`（`id`・`title`。項目があるときだけ） | `.itemTitleChanged` |
| `houseworkMemoEdit` | `removeItem`（`id`。項目があるときだけ） | `.itemRemoveTapped` |
| `houseworkMemoEdit` | `showPremium`（無料プランで上限を超えたときだけ） | `.upgradeTapped` |
| `houseworkMemoEdit` | `save`（変更があり、上限を超えていないときだけ） | `.saveTapped` |
| `houseworkMemoEdit` | `close`（変更があれば破棄の確認を出す） | `.closeTapped` |
| `houseworkMemoEdit` | `dismiss`（変更が無いときだけ） | 代役がViewModelを閉じてシートを外す（シートを下へスワイプ） |
| `houseworkMemoEdit` | `confirmDiscard` / `cancelDiscard`（破棄の確認を出している間だけ。ほかの操作は並ばない） | `.discardConfirmed` / `.discardConfirmDismissed` |
| `houseworkMemoEdit` | `closePaywall`（ペイウォールを出している間だけ。ほかの操作は並ばない） | `.paywallDismissed` |
| `houseworkTemplate` | `addHousework` / `createTemplate`（テンプレートが無いときは `createTemplate` だけ。テンプレートのIDは `new-1` から順に振る） | `HouseworkTemplateViewModel.Action.addTapped` / `.createTemplateTapped` |
| `houseworkTemplate` | `openHousework` / `editHousework`（`id`。家事があるときだけ） | `.itemTapped` / `.editTapped` |
| `houseworkTemplate` | `deleteFromDay` / `moveToDay`（`id`・`day`: `monday`〜`sunday`。曜日の家事があるときだけ） | `.deleteTapped(_, day:)` / `.itemDropped` |
| `houseworkTemplate` | `deleteMonthly`（`id`。毎月の家事があるときだけ） | `.deleteTapped(_, day: nil)` |
| `houseworkTemplate` | `reset` / `save`（未保存の変更があるときだけ） | `.resetTapped` / `.saveTapped` |
| `houseworkTemplate` | `retry`（読み込みに失敗したときだけ） | `.retryTapped` |
| `houseworkTemplate` | `close`（未保存の変更があれば確認を出す） / `removeAds`（広告を出しているときだけ） | `.closeTapped` / `.removeAdsTapped` |
| `houseworkTemplate` | `confirmDiscard` / `cancelDiscard`（競合の確認を出している間だけ） | `.conflictDiscardConfirmed` / `.conflictAlertDismissed` |
| `houseworkTemplate` | `confirmClose` / `cancelClose`、`confirmReset` / `cancelReset`、`dismissError`（確認・エラーを出している間だけ。ほかの操作は並ばない） | `.closeConfirmed` / `.closeConfirmDismissed` など |
| `houseworkTemplate` | `closePaywall`（ペイウォールを出している間だけ） | `.paywallDismissed` |
| `houseworkTemplateDetail` | `edit` / `delete` / `back` | `.detailEditTapped` / `.detailDeleteTapped` / `.detailDismissed` |
| `houseworkTemplateItemEdit` | `inputTitle`（`title`） / `selectPoint`（`point`: 1〜100） | `HouseworkTemplateItemEditViewModel.Action.titleChanged` / `.pointChanged` |
| `houseworkTemplateItemEdit` | `selectRecurrence`（`kind`: `daily`・`weekly`・`monthly`）、`toggleWeekday`（`day`。毎週のときだけ）、`selectDayOfMonth`（`day`: 1〜31。毎月のときだけ） | `.recurrenceChanged` |
| `houseworkTemplateItemEdit` | `openMemo`（メモの編集シートを出す。シートの操作は `houseworkMemoEdit` と同じ） / `confirm`（確定できるときだけ。追加する家事のIDは `new-1` から順に振る） / `close` | `.memoTapped` / `.confirmTapped` / `.closeTapped` |
| `houseworkTemplateItemEdit` | `dismiss` | `HouseworkTemplateViewModel.Action.itemEditDismissed`（モーダルを下へスワイプ） |
| `houseworkDetailHost` | `openDetail` | 代役が`HouseworkDetailViewModel`を作って詳細を開く |
| `houseworkDetail` | `complete`・`sendThanks`・`addThanksMessage`・`editThanksMessage`・`addHelper`・`request`・`reassignRequest`・`withdrawRequest`・`redo`・`returnToIncomplete`・`postpone`・`remove`（家事の状態で出しているものだけ。`houseworkDetail.primaryAction`・`menuActions` と同じ） | `HouseworkDetailViewModel.Action.actionTapped` |
| `houseworkDetail` | `editMemo`（メモを編集できる未完了の家事だけ） | `.editMemoTapped` |
| `houseworkDetail` | `toggleMemoItem`（`id`。チェックリストがあり、チェックの保存中でないときだけ） | `.memoChecklistItemToggled` |
| `houseworkDetail` | `back` | 代役がViewModelを閉じて詳細を外す（戻るボタン） |
| `houseworkDetail` | `confirmPostpone` / `cancelPostpone`（確認のアラートを出している間だけ。ほかの操作は並ばない） | `.postponeConfirmed` / `.postponeConfirmationDismissed` |
| `houseworkDetail` | `closeMemoAlert`（メモを保存できなかったことを伝えるアラートを出している間だけ） | `.memoNotEditableAlertDismissed` |
| `houseworkDetail` | `dismissError`（エラーが出ているときだけ） | `.errorDismissed` |
| `houseworkPostponeDatePicker` | `selectPostponeDate`（`date`: `yyyy-MM-dd`。`houseworkDetail.postponeDateRange` の範囲で、今の日以外） | `.postponeDateSelected` と、カレンダーが閉じきった `.sheetDisappeared` |
| `houseworkPostponeDatePicker` | `close` / `dismiss` | `.sheetDismissed` と `.sheetDisappeared` |
| `houseworkThanks`（家事詳細から開いたとき） | `inputMessage`（`message`） / `send`（送れるメッセージのときだけ） / `dismiss` / `dismissError`（エラーが出ているときだけ。ほかの操作は並ばない）。中身は `houseworkThanks` に出る | `HouseworkThanksViewModel.Action.messageChanged` / `.sendTapped` / `.errorDismissed`、`dismiss` は `HouseworkDetailViewModel.Action.thanksDismissed`＋`.thanksDisappeared` |
| `houseworkAddHelper` | `toggleMember`（`userId`。もともとの担当者は外せない） | `HouseworkAddHelperViewModel.Action.memberToggled` |
| `houseworkAddHelper` | `save`（担当者が変わり、配分を確定できるときだけ） / `close` | `.saveTapped` / `.closeTapped` |
| `houseworkAddHelper` | `dismiss` | `HouseworkDetailViewModel.Action.addHelperDismissed`（シートを下へスワイプ） |
| `houseworkAddHelper` | `dismissError`（エラーが出ているときだけ。ほかの操作は並ばない） | `.errorDismissed` |
| `houseworkRequest` | `selectMember`（`userId`: `houseworkRequest.selectableMemberIds` のどれか） | `HouseworkRequestViewModel.Action.memberSelected` |
| `houseworkRequest` | `request`（お願いする人を選んでいるときだけ） / `close` | `.requestTapped` / `.closeTapped` |
| `houseworkRequest` | `dismiss` | `HouseworkDetailViewModel.Action.requestDismissed`・`HouseworkBoardViewModel.Action.requestDismissed`（シートを下へスワイプ。家事詳細と家事ボードのどちらから開いたかで送り先が変わる） |
| `houseworkRequest` | `dismissError`（エラーが出ているときだけ。ほかの操作は並ばない） | `.errorDismissed` |
| `houseworkComplete`・`houseworkMemoEdit`（家事詳細から開いたとき） | 上と同じ。`dismiss` だけ送り先が変わる | `HouseworkDetailViewModel.Action.completionDismissed` / `.memoEditDismissed` |
| `houseworkDetail` | `addImage`（`source`: `library`・`camera`。プレミアムプランで画像を足せる未完了の家事だけ） | `HouseworkDetailImageViewModel.Action.addTapped` |
| `houseworkDetail` | `showPremium`（無料プランの未完了の家事だけ） | `.premiumTapped` |
| `houseworkDetail` | `openImage`（`id`。画像があるときだけ） | `.imageTapped` |
| `houseworkDetail` | `closePaywall`（ペイウォールを出している間だけ。ほかの操作は並ばない） | `.paywallDismissed` |
| `houseworkDetail` | `closeImageAlert` / `dismissImageError`（画像を添えられなかったアラート・エラーを出している間だけ） | `.imageErrorDismissed` / `.errorDismissed` |
| `houseworkImagePicker` | `pickImages`（`count`: 1〜あと選べる枚数。フォトライブラリのとき） / `takePhoto`（カメラのとき） | `.imagesPicked`（画像として読める決まったデータを、選んだ枚数だけ渡す） |
| `houseworkImagePicker` | `cancel` | `.pickerDismissed` |
| `houseworkImageViewer` | `close` | `HouseworkImageViewerViewModel.Action.closeTapped` |
| `dashboard` | `complete`（`id`。今日の未完了の家事があるときだけ） | `TodayHouseworkViewModel.Action.completeTapped` |
| `dashboard` | `showAnalytics`（今月の記録があるときだけ） | `ContributionSummaryViewModel.Action.analyticsTapped` |
| `contributionAnalytics` | `selectPeriodType`（`type`: `week`・`month`・`year`） | `ContributionAnalyticsViewModel.Action.periodTypeSelected` |
| `contributionAnalytics` | `showPreviousPeriod` | `.previousPeriodTapped` |
| `contributionAnalytics` | `showNextPeriod`（直近の期間でないときだけ） | `.nextPeriodTapped` |
| `contributionAnalytics` | `showLatestAchievedPeriod`（期間中に記録が無いときだけ） | `.latestAchievedPeriodTapped` |
| `contributionAnalytics` | `showPremium`（無料プランで保存期間を超えたときだけ） | `.upgradeTapped` |
| `contributionAnalytics` | `removeAds`（広告を出しているときだけ） | `.removeAdsTapped` |
| `contributionAnalytics` | `back` | `ContributionSummaryViewModel.Action.analyticsDismissed`（戻る。ダッシュボードへ戻る） |
| `contributionAnalytics` | `closePaywall`（ペイウォールを出している間だけ。ほかの操作は並ばない） | `.paywallDismissed` |
| `profileSetting` | `inputUserName`（`name`。入力欄の内容を置き換える。保存している途中は並ばない） | `ProfileSettingViewModel.Action.userNameChanged` |
| `profileSetting` | `pickImage` / `pickUnreadableImage`（写真の読み込み・切り抜き・保存をしていないときだけ。前者は横400×縦300の写真を選んで範囲を決める画面を出し、後者は読み込めない写真を選ぶ） | `.imagePicked` |
| `profileSetting` | `save`（変更があり、ユーザー名がアカウント登録と同じ規則を満たし、写真の準備・保存をしていないときだけ。変えたユーザー名と切り抜いた画像をまとめて保存し、保存できたらシートを閉じる） | `.saveTapped` |
| `profileSetting` | `close` / `dismiss`（保存している途中は並ばない。変更があれば閉じずに破棄の確認を出す） | `.closeTapped` / `.dismissAttempted`（変更が無いときの `dismiss` は `.closeTapped`） |
| `profileSetting` | `confirmDiscard` / `cancelDiscard`（破棄の確認を出している間だけ。ほかの操作は並ばない） | `.discardConfirmed` / `.discardConfirmDismissed` |
| `profileSetting` | `dismissError`（エラーが出ているときだけ） | `.errorDismissed` |
| `profileImageCrop` | `zoomCrop`（`scale`: 倍率） / `moveCrop`（`x`・`y`: 画像のピクセル）。範囲は画像からはみ出さないよう丸める | `.cropChanged` |
| `profileImageCrop` | `confirmCrop` / `cancelCrop` | `.cropConfirmed`（切り抜いた画像をプレビューに出す。まだ保存しない） / `.cropCancelled` |
| `frequentHouseworkManagement` | `add` / `manageCategories` / `import`（読み込んだ後だけ。`import` はテンプレートに家事があるときだけ） | `FrequentHouseworkManagementViewModel.Action.addTapped` / `.manageCategoriesTapped` / `.importTapped` |
| `frequentHouseworkManagement` | `openHousework` / `delete`（`id`）、`moveItems`（`ids`: 1つのカテゴリの全部の家事のIDを、並べ替え後の順にカンマ区切りで）（家事があるときだけ） | `.itemTapped` / `.deleteTapped` / `.itemsMoved` |
| `frequentHouseworkManagement` | `showPremium`（無料プランで家事があるときだけ。上限の案内からも並ぶ） / `closeAlert`（上限の案内を出している間だけ） | `.upgradeTapped` / `.limitAlertDismissed` |
| `frequentHouseworkManagement` | `retry`（読み込みに失敗したときだけ） / `close` | `.retryTapped` / `.closeTapped` |
| `frequentHouseworkManagement`・`frequentHouseworkCategory`・`frequentHouseworkEdit`・`frequentHouseworkImport` | `dismissError`（エラーが出ているときだけ） / `closePaywall`（ペイウォールを出している間だけ。ほかの操作は並ばない） | `.errorDismissed` / `.paywallDismissed` |
| `frequentHouseworkCategory` | `addCategory`、`renameCategory` / `deleteCategory`（`id`）、`moveCategories`（`ids`: 全部のカテゴリのID）、`back` | `FrequentHouseworkCategoryViewModel.Action.addTapped` / `.categoryTapped` / `.deleteTapped` / `.categoriesMoved`、`FrequentHouseworkManagementViewModel.Action.categoryDismissed` |
| `frequentHouseworkCategory` | `inputName`（`name`） / `confirmName`（決定できる名前のときだけ） / `cancelName`（名前のアラートを出している間だけ。作ったカテゴリのIDは `new-1` から順に振る） | `.nameChanged` / `.nameConfirmed` / `.nameAlertDismissed` |
| `frequentHouseworkCategory` | `confirmDelete` / `cancelDelete`（削除の確認を出している間だけ） | `.deleteConfirmed` / `.deleteAlertDismissed` |
| `frequentHouseworkEdit` | `inputTitle`（`title`） / `selectPoint`（`point`: 1〜100） / `selectCategory`（`id`。「その他」は `uncategorized`） / `createCategory`（`name`） | `FrequentHouseworkEditViewModel.Action.titleChanged` / `.pointChanged` / `.categorySelected` / `.newCategoryConfirmed` |
| `frequentHouseworkEdit` | `openMemo`（シートの操作は `houseworkMemoEdit` と同じ） / `confirm`（確定できるときだけ。追加する家事のIDは `new-1` から順に振る） / `close` / `dismiss` | `.memoTapped` / `.confirmTapped` / `.closeTapped`、`FrequentHouseworkManagementViewModel.Action.editDismissed` |
| `frequentHouseworkImport` | `toggleCandidate`（`title`。登録済みの候補は押せない） / `import`（選んだ候補があるときだけ） / `close` / `dismiss` | `FrequentHouseworkImportViewModel.Action.candidateTapped` / `.importTapped` / `.closeTapped`、`FrequentHouseworkManagementViewModel.Action.importDismissed` |
| `frequentHouseworkImport` | `showPremium` / `closeAlert`（上限の案内を出している間だけ） | `.upgradeTapped` / `.limitAlertDismissed` |
| `registerHouseworkHost` | `openRegister` | 代役が`RegisterHouseworkViewModel`を作り、`.appeared`を送る |
| `registerHousework` | `selectTab`（`tab`: `frequent`・`manual`） / `selectRequestee`（`userId`: `registerHousework.requestCandidateIds` のどれか、空ならお願いしない。登録予定があって、お願いできる同居人がいるときだけ） / `showPending`（登録予定があるときだけ） / `register`（登録できるときだけ。家事のIDは `id-1` から順に振る） / `cancel` / `dismiss`（入力していないときだけ） | `RegisterHouseworkViewModel.Action.tabSelected` / `.requesteeSelected` / `.pendingEntriesTapped` / `.registerTapped` / `.cancelTapped`、代役がシートを閉じる |
| `registerHousework`（「いつもの家事」タブ） | `toggleFrequent`（`id`。無料プランで上限を超えた家事は押せない） / `manageFrequent` | `.frequentItemToggled` / `.manageFrequentTapped` |
| `registerHousework`（「新しく入力」タブ） | `inputTitle`（`title`） / `selectPoint`（`point`: 1〜100） / `openMemo`（シートの操作は `houseworkMemoEdit` と同じ） / `useHistory`（`title`。入力履歴があるときだけ） / `queue`（続けて入力できるときだけ） | `.titleChanged` / `.pointChanged` / `.memoTapped` / `.historyTapped` / `.queueTapped` |
| `registerHousework`（「新しく入力」タブ） | `toggleSaveAsFrequent`（同じ名前のいつもの家事が無いときだけ） / `selectCategory`（`id`。保存をオンにしているときだけ。「その他」は `uncategorized`） / `showFrequentLimit`（無料プランで上限に達しているときだけ） | `.savesAsFrequentChanged` / `.categoryChanged` / `.frequentLimitTapped` |
| `registerHousework`（「新しく入力」タブ） | `addImage`（`source`: `library`・`camera`。プレミアムプランで、まだ画像を足せるときだけ） / `showPremium`（無料プランのときだけ。ペイウォールを出す） / `removeImage`（`id`: `registerHousework.input.imageIds` のどれか。外す前の確認を出す） | `.addImageTapped` / `.imagePremiumTapped` / `.imageTapped` |
| `registerHousework`（画像を選ぶ・外す確認） | `pickImages`（`count`: 1〜足せる残りの枚数。fixtureの画像を選んだことにする） / `takePhoto` / `cancel`（写真の選択・カメラ） / `confirmRemoveImage` / `cancelRemoveImage`（外す確認） / `closeImageAlert`（画像を読み込めなかったアラート） | `.imagesPicked`（撮った写真も1枚選んだことにする） / `.presentationDismissed` / `.imageRemoveConfirmed` / `.presentationDismissed` / `.imageErrorDismissed` |
| `registerHousework`（上に出したもの） | `removePending`（`id`: `pendingEntries` の `id`） / `close`（登録予定の一覧） / `confirmDiscard` / `cancelDiscard`（破棄の確認） / `showPremium` / `closeAlert`（上限の案内、いつもの家事に保存できなかったアラート、お願いできなかったアラート） / `closePaywall` / `closeManagement` / `dismissError` | `.pendingEntryRemoved` / `.discardConfirmed` / `.frequentLimitPaywallTapped` / `.frequentSaveFailureConfirmed` / `.requestFailureConfirmed` / `.presentationDismissed` / `.errorDismissed` |
| `houseworkImageViewer` | `showImage`（`id`。画像が2枚以上のときだけ） / `deleteImage`（表示している画像を消せるときだけ） | `.pageChanged` / `.deleteTapped` |
| `houseworkImageViewer` | `confirmDeleteImage` / `cancelDeleteImage`（消す前の確認を出している間だけ。ほかの操作は並ばない）、`closeImageAlert` / `dismissError`（アラートが出ているときだけ） | `.deleteConfirmed`＋`.deleteConfirmationDismissed` / `.deleteConfirmationDismissed`、`.imageErrorDismissed` / `.errorDismissed` |
| `thanksTargetList`・`pastThanksTargetList` | `sendThanks`（`id`。まだ送っていない家事だけ） / `openThanks`（`id`） / `startSelecting`（まだ送っていない家事があるときだけ） / `dismissError`（エラーが出ているときだけ。ほかの操作は並ばない） | `ThanksTargetListViewModel.Action.heartTapped` / `.rowTapped` / `.selectingChanged(true)` / `.errorDismissed` |
| `thanksTargetList`・`pastThanksTargetList`（複数選択モード） | `select` / `deselect`（`id`） / `sendBulkThanks`（選んだ家事に、まだ送っていない家事があるときだけ） / `stopSelecting` | `.selectionChanged` / `.bulkThanksTapped` / `.selectingChanged(false)` |
| `houseworkThanks` | `inputMessage`（`message`） / `send`（送れるメッセージのときだけ） / `dismiss` / `dismissError`（エラーが出ているときだけ。ほかの操作は並ばない） | `HouseworkThanksViewModel.Action.messageChanged` / `.sendTapped` / `.dismissed`、`ThanksTargetListViewModel.Action.thanksDismissed`＋`.thanksDisappeared` / `.errorDismissed` |
| `paywallHost` | `openPaywall` | 代役が`PaywallViewModel`を作り、`.appeared`を送る |
| `paywall` | `selectPackage`（`id`。契約中のプランは選べない） / `purchase`（プランを選んでいるときだけ） / `restore`（プランの一覧を出しているときだけ） / `close` | `PaywallViewModel.Action.packageSelected` / `.purchaseTapped` / `.restoreTapped` / `.closeTapped` |
| `paywall` | `retry`（取得に失敗したときだけ） / `closeAlert`（アラートが出ているときだけ。ほかの操作は並ばない） | `.retryTapped` / `.alertDismissed` |
| `subscriptionManagement` | `changePlan` / `restorePurchases` / `manageSubscription`、`closeAlert`（復元の結果のアラートが出ているときだけ。ほかの操作は並ばない） | `SubscriptionManagementViewModel.Action.changePlanTapped` / `.restorePurchasesTapped` / `.manageSubscriptionTapped` / `.restoreResultDismissed` |
| `subscriptionManagementPaywall` | `closePaywall`（プランの一覧の中身は `paywall-plan-change` で動かす） | `.paywallDismissed` |
| `houseworkBoard` | `selectDate`（`date`: `yyyy-MM-dd`。`houseworkBoard.selectableDateRange` の範囲の日。`dates` の両端に並ぶ選べない日は invalidArguments） / `selectTab`（`tab`: `incomplete`・`completed`） | `HouseworkBoardViewModel.Action.dateSelected` / `.stateSelected` |
| `houseworkBoard` | `openCalendar` / `showPremium`（保存期間の案内を出しているときだけ） / `openTemplate` / `add` / `startSelecting` | `.yearMonthTapped` / `.storageLimitTapped` / `.houseworkTemplateTapped` / `.addTapped` / `.selectingChanged(true)` |
| `houseworkBoard` | `complete`（`id`。未完了の家事があるときだけ） / `sendThanks`（`id`。ハートが出ている完了の家事だけ） / `menu`（`id`・`action`: その行の `menuActions` のどれか） | `.completeTapped` / `.thanksTapped` / `.menuActionSelected` |
| `houseworkBoard` | `stopSelecting` / `toggleSelection`（`id`。選べる家事だけ） / `bulk`（`action`: `houseworkBoard.bulkActions` のどれか。`request` はお願いする人を選ぶシート `houseworkRequest` を出し、お願いし終えたら選択モードを抜ける）（選択モードの間だけ。`startSelecting`・`openTemplate` と行の操作の代わりに並ぶ。日付・タブ・カレンダーの操作と `add` はそのまま並ぶ） | `.selectingChanged(false)` / `.selectionChanged` / `.bulkActionTapped` |
| `houseworkBoard` | `retry`（読み込みに失敗したときだけ。ほかの操作は並ばない） | `.retryTapped` |
| `houseworkBoard`・`incompleteHouseworkList` | `confirmPostpone` / `cancelPostpone`（まわす前の確認を出している間だけ） / `dismissError`（エラーが出ているときだけ）（ほかの操作は並ばない） | `HouseworkQuickActionViewModel.Action.postponeConfirmed` / `.postponeConfirmationDismissed` / `.errorDismissed`（ボードの書き込みのエラーは `HouseworkBoardViewModel.Action.errorDismissed`） |
| `houseworkBoard` | `closePaywall` / `closeTemplate`（ペイウォール・家事テンプレートを全画面で出している間だけ。ほかの操作は並ばない） | `.fullScreenDismissed` |
| `houseworkBoardDatePicker` | `selectCalendarDate`（`date`。`houseworkBoard.selectableDateRange` の範囲の日） / `showPremium`（保存期間の案内を出しているときだけ） / `close` / `dismiss` | `.datePickerDateSelected` / `.datePickerStorageLimitTapped` / `.sheetDismissed` と、カレンダーが閉じきった `.sheetDisappeared` |
| `houseworkRegister`・`houseworkThanks`・`houseworkAddHelper`（家事ボードから開いたとき） | `dismiss` | `.sheetDismissed` と `.sheetDisappeared` |
| `houseworkComplete`（家事ボード・未完了の家事の一覧から開いたとき） | `houseworkComplete` と同じ。`dismiss` だけ送り先が変わる | `HouseworkBoardViewModel.Action.completionDismissed` / `IncompleteHouseworkListViewModel.Action.completionDismissed` |
| `incompleteHouseworkList` | `complete`（`id`） / `menu`（`id`・`action`）（家事があるときだけ） | `IncompleteHouseworkListViewModel.Action.completeTapped` / `.menuActionSelected` |
| `dashboard` | `removeAds`（広告を出しているときだけ） / `openHouseworkTemplate`（テンプレートが1件も無いときだけ） | `DashboardViewModel.Action.removeAdsPromotionTapped` / `.templateBannerTapped` |
| `dashboard` | `closePaywall` / `closeHouseworkTemplate`（ペイウォール・家事テンプレートの画面を出している間だけ。ほかの操作は並ばない。テンプレートの画面の中は動かせない） | `.paywallDismissed` / `.houseworkTemplateDismissed` |
| `dashboard` | `retry`（読み込みに失敗したときだけ。ほかの操作は並ばない。読み込み中は何も並ばない） | `.retryTapped` |
| `dashboard` | `completePast`（`id`。やり残している家事があるときだけ。シートの操作は `houseworkComplete` と同じ） / `scrollToEnd`（同じ。プレミアムなら、さらに前の家事を読み込む） | `PastIncompleteHouseworkViewModel.Action.completeTapped` / `.endAppeared` |
| `dashboard` | `dismissReceivedThanks`（励ましのカードに届いたありがとうを出しているときだけ。スナップショットの `encouragement` にカードの中身が出る。AIのコメントの評価は、評価したかをViewが覚えているポップアップの中にあるので並べない） | `EncouragementCommentViewModel.Action.receivedThanksDismissed` |
| `dashboard` | `openThanksPrompt` / `openPastThanksPrompt`（励ましのカードの先頭が、ありがとうの促し・過去のありがとうの促しのときだけ） / `showMoreIncomplete`（今日の家事に並べきれない未完了の家事があるときだけ）。押すと、ダッシュボードの上にありがとうの一覧（今日・過去）・今日の未完了の家事の一覧を重ねる（下の「画面をまたぐpush」） | `EncouragementCommentViewModel.Action.thanksTapped` / `.pastThanksTapped` のあと、`ScreenNavigationPath.push` |
| `dashboard` | `openHouseworkDetail`（`id`。今日の家事に並んでいる未完了の家事） / `openPastHouseworkDetail`（`id`。やり残している家事）。押すと、ダッシュボードの上に家事詳細を重ねる | `ScreenNavigationPath.push(.houseworkDetail)` |
| `dashboard` | `menu`（`id`・`action`: `dashboard.rowMenuActions` のその行の操作のどれか。今日の家事・やり残している家事が並んでいるときだけ。「完了にする」は完了にするシートを出す） / `confirmPostpone` / `cancelPostpone`（まわす前の確認を出している間だけ） / `dismissError`（行の操作のエラーが出ているときだけ）（確認・エラーの間は、ほかの操作は並ばない） | `DashboardViewModel.Action.menuActionSelected`、`HouseworkQuickActionViewModel.Action.postponeConfirmed` / `.postponeConfirmationDismissed` / `.errorDismissed` |
| `incompleteHouseworkList`（ダッシュボードから開いたとき） | `openHouseworkDetail`（`id`）。押すと、さらに家事詳細を重ねる | `ScreenNavigationPath.push(.houseworkDetail)` |
| `thanksTargetList`（ダッシュボードから開いたとき） | `openPastList`（シート・エラー・複数選択モードでないときだけ）。押すと、さらに過去のありがとう漏れの一覧を重ねる | `ScreenNavigationPath.push(.pastThanksTargetList)` |
| `houseworkBoard` | `openDetail`（`id`。表示中のタブに家事が並んでいるときだけ）。押すと、家事ボードの上に家事詳細を重ねる | `HouseworkBoardViewModel.Action.itemTapped` |
| pushで重ねた画面（`screenStack` があるとき） | 重ねた画面の操作に加えて `back`（その画面がシート・アラート・確認を出していないときだけ。`AgentSession.Root.canGoBack`） | `ScreenNavigationPath.pop`（設定画面は `SettingViewModel.Action.pathChanged`） |
| 全画面・シートで重ねた画面（`screenStack` の `fullScreen`・`sheet`） | 重ねた画面の操作（閉じるボタンは、その画面の `close`）。スワイプで閉じられるシート（設定画面のApple連携）だけ、連携中・アラートを出していないときに `dismiss` を足す | 設定画面は `.fullScreenDismissed` / `.accountLinkDismissed` / `.profileSettingDismissed`（開いた画面が閉じたのを、処理が終わった後に伝える） |
| `setting` | `tapMenu`（`item`: `setting.menuItems` のどれか） / `openProfile` / `linkAccount`（匿名のときだけ） / `logout` / `deleteAccount` / `close` | `SettingViewModel.Action.menuItemTapped` / `.profileTapped` / `.accountLinkTapped` / `.logoutTapped` / `.accountDeletionTapped` / `.closeTapped` |
| `setting`（確認のアラート・エラー） | `confirmLogout` / `confirmDeleteAccount` / `manageSubscription`（自動更新中だけ） / `cancel`、`dismissError`（ほかの操作は並ばない） | `.logoutConfirmed` / `.accountDeletionConfirmed` / `.manageSubscriptionInDeletionTapped` / `.alertDismissed` / `.errorDismissed` |
| `settingInvitationShare` | `completeShare` / `cancelShare` | `.shareDismissed`＋`.shareFinished` |
| `settingNotificationGuide` | `enableNotification` / `skip` | `SettingNotificationViewModel.Action.enableNotificationTapped` / `.skipTapped` |
| `settingNotification` | `setReminderEnabled`（`isEnabled`） / `setReminderTime`（`time`: `HH:mm`。オンのときだけ） / `setLiveActivityEnabled`（`isEnabled`。対応している端末だけ） / `openSystemSettings`（設定アプリでLive Activityが許可されていないときだけ） / `setAnnouncementEnabled`（`isEnabled`） | `DailyCompletionReminderSettingViewModel.Action.enabledChanged` / `.timeChanged` / `.liveActivityEnabledChanged` / `.openSystemSettingsTapped` / `.announcementNotificationEnabledChanged` |
| `debugMenu` | `openOnboarding` / `openCohabitantRegistration` / `openPaywall` / `startRegistrationTutorial` / `resetScreenTutorials` / `startLiveActivity` / `endLiveActivity` / `prepareAppReview`（`trigger`: `purchase`・`thanks_count`・`thanks_after_two_weeks`） / `resetAppReview` / `revoke` / `revokeAndRefresh` / `resetAllData`、`confirmReset` / `cancel`（退会の確認を出しているときだけ）、`closeAlert`（ほかのアラートを出しているときだけ）（アラートを出しているときは、ほかの操作は並ばない。退会してデータを消している途中は何も並ばない） | `DebugMenuViewModel.Action.coverTapped` / `.registrationTutorialTapped` / `.resetScreenTutorialsTapped` / `.startLiveActivityTapped` / `.endLiveActivityTapped` / `.prepareAppReviewTapped` / `.resetAppReviewTapped` / `.revokeTapped` / `.revokeAndRefreshTapped` / `.resetAllDataTapped` / `.resetConfirmed` / `.alertDismissed` |
| `debugMenuFullScreen` | `closeCover` | `DebugMenuViewModel.Action.coverDismissed` |
| `announcementListHost` | `openAnnouncements` | 代役が`AnnouncementListViewModel`を作り、`.appeared`を送る（ベルを押す） |
| `announcementList` | `openAnnouncement`（`id`。お知らせがあるときだけ） / `refresh`（お知らせがあるか、取得済みで空のとき） / `retry`（取得に失敗し、まだ取得できていないときだけ） / `close` / `dismiss` | `AnnouncementListViewModel.Action.announcementTapped` / `.refreshPulled` / `.retryTapped` / `.closeTapped`、代役が`.dismissed`を送ってシートを閉じる |
| `announcementDetail` | `back`（リンクを開く操作はブラウザに任せるので並べない） | `.detailDismissed` |
| `cohabitantJoinHost` | `openJoin` | 代役が`CohabitantJoinViewModel`を作り、招待の概要を取得する（`appear()`） |
| `cohabitantJoin` | `join`（参加の確認を出しているときだけ） / `close`（どの状態でも。閉じるボタン・「あとで」・参加を終えたあとのボタン）（全画面で出すので、下へスワイプして閉じる `dismiss` は無い） | `CohabitantJoinViewModel.Action.joinTapped` / `.closeTapped` |
| `launchMaintenance`・`launchForceUpdate`・`launching`・`launchHome`・`launchAccountLink`（アプリの一番下） | なし（案内・Apple連携の画面の中身は、それぞれのシナリオで動かす。ホームは次の行）。説明画面・オンボーディングに入っているときは、`welcome`・`login`・オンボーディングの各画面の操作をそのまま並べ、`appLaunch` に入った画面を添える | iOSのRootViewの `onChange` と同じく、代役が認証・アカウントの変化を `AppLaunchViewModel.Action.authChanged` / `.accountChanged` で渡す。オンボーディングを終えると `.launchStateRequested` |
| ホーム（起動して `launchHome` に入ったとき） | 選んでいるタブの中身（`dashboard`・`houseworkBoard`。グループに入っていなければ `launchHome` で中身は動かさない）の操作に、`selectAppTab`（`tab`: 選んでいないタブ。`dashboard`・`homework`）/ `openJoin`（招待リンクを開く。参加の画面を `fullScreen` の層で重ね、`cohabitantJoin` の操作を並べる）を足す。選んでいるタブは `appTab` に出す | `AppTabViewModel.Action.tabSelected` / `PendingInvitationStore.store` → 閉じたら `.cohabitantJoinDismissed` |
| `welcome` | `start` / `openLogin` | `WelcomeViewModel.Action.startTapped` / `.existingAccountTapped` |
| `login` | `signInWithApple`（`result`: `success`・`canceled`・`failed`） / `dismiss` | `LoginViewModel.Action.signInWithAppleFinished` / `WelcomeViewModel.Action.loginDismissed` |
| `accountLinkHost` | `openAccountLink`（匿名のときだけ） | 代役が`AccountLinkViewModel`を作る |
| `accountLink` | `signInWithApple`（`result`は`login`と同じ） / `close`（閉じられる画面のときだけ） | `AccountLinkViewModel.Action.signInWithAppleFinished` / `.closeTapped` |
| `accountLink` | `switchAccount` / `cancelSwitch`（すでに使われているAppleアカウントの確認を出しているときだけ。ほかの操作は並ばない） | `.switchToExistingAccountTapped` / `.cancelSwitchingTapped` |
| `welcome`・`login`・`accountLink` | `dismissError`（エラーを出しているときだけ。ほかの操作は並ばない） | `.errorDismissed` |
| `inquiryList` | `create`（どの状態でも） / `openInquiry`（`id`。問い合わせがあるときだけ） / `loadMore`（次のページがあるときだけ） / `refresh`（一覧か空の画面を出しているときだけ）、`retry`（一度も取得できていないうちに失敗したときだけ） | `InquiryListViewModel.Action.createTapped` / `.inquiryTapped` / `.endReached` / `.retryTapped` |
| `inquiryCreation` | `selectCategory`（`category`: `bug`・`feature`・`usage`・`account`・`other`） / `inputBody`（`body`） / `submit`（種類と本文がそろったときだけ） / `close`（送信中は `submit`・`close` が並ばない） | `InquiryCreationViewModel.Action.categorySelected` / `.bodyChanged` / `.submitTapped` / `.closeTapped` |
| `inquiryCreation` | `discard` / `cancelDiscard`（破棄の確認を出しているときだけ）、`closeAlert`（送れなかったときだけ）（ほかの操作は並ばない） | `.discardConfirmed` / `.discardConfirmDismissed` / `.failureDismissed` |
| `inquiryDetail` | `inputBody`（`body`） / `submit`（本文があり、送信中でないときだけ） / `loadOlder`（古いメッセージがあり、読み込み中でないときだけ） / `refresh` / `back`。問い合わせをまだ出せていないときは `retry`（取得に失敗したときだけ。見つからないときは並ばない） / `back`、`closeAlert`（送れなかったときだけ。ほかの操作は並ばない） | `InquiryDetailViewModel.Action.messageChanged` / `.submitTapped` / `.loadOlderTapped` / `.retryTapped` / 代役が詳細を外して一覧に `.appeared` を送る / `.failureDismissed` |
| `onboardingRegistration` | `register`（`name`。登録できないニックネームは受け付けない） | `RegistrationAccountViewModel.Action.registerTapped` |
| `partnerRegistration` | `invite` / `sentInvitation`（送れたかを尋ねているときだけ） / `nextAfterShare`（共有を完了した後だけ） / `nearby` / `invited` / `later` / `dismissError`（エラーのときだけ。ほかの操作は並ばない） | `PartnerRegistrationViewModel.Action.inviteTapped` / `.sentInvitationTapped` / `.nextAfterShareTapped` / `.nearbyTapped` / `.invitedTapped` / `.laterTapped` / `.errorDismissed` |
| `onboardingShareSheet` | `finishShare`（`result`: `completed`・`canceled`） | `.shareSheetClosed` → `.shareSheetFinished` |
| `onboardingCohabitantRegistration` | `closeCohabitantRegistration`（`result`: `registered`・`canceled`） | `.cohabitantRegistrationClosed` → `.cohabitantRegistrationDismissed` |
| `onboardingCohabitantJoin` | `closeCohabitantJoin`（`result`: `joined`・`declined`） | `.cohabitantJoinClosed` → `.cohabitantJoinDismissed` |
| `accountLink`（オンボーディング） | `signInWithApple`（閉じるボタンは無い） | `AccountLinkViewModel.Action.signInWithAppleFinished` |
| `onboardingNotificationPermission` | `enableNotification` / `skipNotification`（処理中は並ばない） | `OnboardingNotificationGuideViewModel.Action.enableTapped` / `.skipTapped` |
| `premiumIntroduction` | `showPaywall` / `skipPremium` | `PremiumIntroductionViewModel.Action.showPaywallTapped` / `.skipTapped` |
| `onboardingPaywall` | `closePaywall` | `.paywallClosed` → `.paywallDismissed` |
| `cohabitantRegistrationHost` | `openRegistration` | 代役が`CohabitantRegistrationViewModel`を作り、`.appeared`を送る。落ち着いた後、相手を探す画面の表示・非表示（`.scanningAppeared` / `.scanningDisappeared`）と、閉じることになったときの`.disappeared`を代役が送る |
| `cohabitantRegistration` | 相手がいなければ `invite`、いれば `startRegistration` / `cancelStartRegistration`（「登録を開始する」の確認で「OK」・「キャンセル」。確定する前だけ）、`tick`（登録を終える前。相手の端末の送り直しも進める） / `close`（完了の画面では `finish`）。アラートを出しているときは `closeAlert`、エラーのときは `dismissError`、終了の確認では `confirmClose` / `continueRegistration` だけ。通信中は何も並ばない（全画面で出すので `dismiss` は無い） | `.inviteTapped` / `.membersConfirmed(isOK:)` / `.tick` / `.closeTapped` / `.completionCloseTapped` / `.registrationAlertDismissed` / `.errorDismissed` / `.cancelConfirmed` / `.cancelConfirmDismissed` |
| `cohabitantRegistrationShareSheet` | `finishShare`（`completed`: `true`・`false`） | `.shareSheetClosed` → `.shareSheetFinished` |

Sign in with Appleのシートは出さず、閉じたときの結果を `signInWithApple` の `result` で渡す（`success` なら決まったサインインの情報）。認証との境界の`AccountAuthClient`はfixture（`FixtureAuthBackend`）で、サインインすると認証状態のリスナーへ新しい認証を流す。`login` などの説明画面だけのシナリオでは、サインインに成功しても画面は差し替わらない。通信中の表示のまま、`auth`（`AccountAuthStore.currentAuth`）が変わったことで確かめる。起動状態（launching → login → loggedIn）の切り替えは、`launch-*` のシナリオで、RootViewの代わりの `FixtureAppLaunchHost` が `AppLaunchViewModel` を動かして確かめる。アカウントを取得できなかったときのエラー（`accountLoadFailure`）も、`launch-account-load-fails` で失敗を添えた説明画面に戻るところから再現できる。アカウント連携の画面を開く元は代役で、閉じるボタンはiOSで閉じられる場所（やることリスト・設定・Paywallの前）から開いたときだけ出る。

オンボーディングは、ニックネームの登録から始まる（`onboarding`・`onboarding-apple`・`onboarding-fails`）。OSの共有シートは出さず、閉じたときの結果を `finishShare` の `result` で渡す。通知の許可のダイアログも出さず、`NotificationPermissionClient` のfixtureが許可を返す。招待への参加確認・P2Pでの登録・Paywallは別のFeatureの画面なので、閉じる操作だけの代役を置く。参加確認・P2Pでの登録の代役は、`result` で参加した（登録した）ことにすると、アカウントにグループID `fixture-cohabitant-id` を入れてから閉じる。`onboarding` などのシナリオでは、全ステップを終えてもホームへ差し替えない。入るはずのログイン状態を `onboarding.finished` で見せ、操作は並ばなくなる（ホームに入るところは `launch-not-registered` で確かめる）。ニックネームの登録の失敗は、`RegistrationAccountViewModelTest` で確かめている。

ペイウォールは全画面で出すので、下へのスワイプで閉じる操作は無い。購入・復元の途中は全画面の通信中の表示で、操作が並ばない。iOSでペイウォールの前に出す`PaywallGate`（匿名のときのApple連携、購入者をアカウントに結び付ける準備）はCLIには無く、準備が済んだ状態から始める。StoreKitとの境界の`PurchaseClient`はfixture（`FixturePurchaseBackend`）で、購入・復元の結果はシナリオで決める。

設定画面からpushで開く画面（通知設定・問い合わせ・サブスクリプション管理など）と、全画面で出す画面（家事テンプレート・いつもの家事・ペイウォール）・プロフィール設定のシートの中身は、設定画面のViewModelが持たないので、戻る・閉じる操作だけが並ぶ。通知設定は `setting-notification` などのシナリオで、プロフィール設定は `profile` のシナリオで動かす。規約のページを開く・サインアウトする・退会する・設定アプリを開くといった画面の外で起きることは、代役が数えて `setting`・`settingNotification` に出す。

家事の登録シートで画像を添える操作は、プレミアムプランの `register-premium` で動かす。写真の選択・カメラのシートは出さず、`pickImages` の `count` 枚だけfixtureの画像（`FixtureImageData.png`）を選んだことにする。カメラが使えない端末ではiOSに「カメラ」が出ないが、CLIでは `addImage` の `source` に `camera` を選べる。登録・画像の読み込みの途中は、iOSの全画面の通信中の表示と同じく操作が並ばない。

家事ボードの行を押して家事詳細を開く操作（pushする家事詳細）は、CLIには並べない。家事詳細は `detail` のシナリオで動かす。家事の登録・ありがとう・手伝った人のシートと、家事テンプレート・ペイウォールの全画面の画面は、中身をボードのViewModelが持たないので閉じる操作だけが並ぶ。家事ボードのシナリオはiOSのリアルタイムリスナーを張らず、開いたときに7日前まで遡って家事を取り、選んだ日の家事も取るだけにする（`Scenario+HouseworkBoard.swift`）。

いつもの家事のカテゴリは、カスタムカテゴリだけ `name` を出す。プリセットと「その他」は表示する言語で名前が変わるので、`id` だけを出す。

シートの上でプレミアムプランを購読して戻る操作は、CLIには無い（購読はペイウォールの中で行われ、ViewModelは`.planChanged`を受け取るだけのため）。上限がその場で変わることは`HometeAppCoreTests`の`HouseworkMemoEditViewModelTest`で確かめている。

家事詳細から開く、ありがとうを伝えるシート（`houseworkThanks`）・手伝った人を足すシート（`houseworkAddHelper`）の中身は、詳細の子のViewModelとして動かせる。初めてありがとうを伝えてシートが閉じきると、詳細に演出を出す（`houseworkDetail.thanksFeedbackCount`）。カメラが使えない端末ではiOSに「カメラ」が出ないが、CLIでは `addImage` の `source` に `camera` を選べる。画像を上げている途中は、iOSの全画面の通信中の表示と同じく操作が並ばない。

### シナリオ

| 名前 | 開始時点 |
|---|---|
| `empty` | 今日の家事が無い |
| `today` | 今日の家事が3件（洗濯 `laundry`・掃除 `cleaning` が未完了、料理 `cooking` が完了済み）。自分 `own` とパートナー `partner` の2人 |
| `complete-fails-once` | `today` と同じ。最初の書き込みだけ失敗する |
| `completed-by-partner` | `today` と同じ画面。サーバーでは、洗濯をパートナーが先に完了にしている（画面はまだ未完了のまま） |
| `template-registered-by-partner` | `today` に、未登録のテンプレートの家事（ゴミ出し `template-trash-20260101`）を足した画面。サーバーでは、パートナーが別のID `partner-trash` で同じゴミ出しを登録して完了にしている |
| `memo-new` | メモの編集シートを出した状態。メモが無い家事に新しく書く（無料プラン。上限200文字） |
| `memo-edit` | `memo-new` と同じ画面で、書いてあるメモ（テキスト「駅前のスーパーで」と、チェック済みの牛乳 `milk`・未チェックの卵 `egg`）を直す（無料プラン） |
| `memo-new-premium` | `memo-new` と同じ。プレミアムプランを購読中（上限5,000文字） |
| `template-none` | 家事テンプレートの画面。テンプレートをまだ作っていない（無料プラン・広告あり） |
| `template-weekly` | 家事テンプレートの画面。月曜に洗濯 `laundry`・掃除 `cleaning`、木曜に洗濯、毎月1日に排水口の掃除 `drain`（無料プラン・広告あり。バージョン1） |
| `template-other-editor` | `template-weekly` と同じ。パートナー `partner` も1分前から編集している |
| `template-conflict` | `template-weekly` と同じ。最初に保存しようとすると、先にパートナーが金曜に料理 `cooking` を足して保存していて、バージョンの競合になる |
| `detail` | 家事詳細を開いた状態。今日の未完了の洗濯 `laundry`（メモ: チェック済みの洗剤 `detergent`・未チェックの柔軟剤 `softener`）。ほかにパートナーが完了にした料理 `cooking` がある |
| `detail-completed` | `detail` と同じ家事で、パートナーが完了にした料理 `cooking` の詳細を開く |
| `detail-postpone-same-title` | `detail` と同じ。明日にも洗濯 `laundry-tomorrow` があり、明日へまわすと確認のアラートを出す |
| `detail-thanks-received` | 家事詳細を開いた状態。自分が今日完了にした洗濯 `laundry` に、パートナー（プロフィール画像を登録している）からありがとうが届いている。`houseworkDetail.thanksMessages` に送った人の名前と画像の保存先が出る |
| `detail-requested` | 家事詳細を開いた状態。パートナーから自分にお願いされている今日の未完了の洗濯 `laundry`（2人暮らしなので、お願いし直す相手はパートナーだけ） |
| `detail-images` | 家事詳細を開いた状態。プレミアムプランで、自分の画像 `own-image` と同居人の画像 `partner-image` を添えた今日の未完了の洗濯 `laundry`。足した画像のIDは `image-1` から順に振る |
| `contribution` | ダッシュボード（テンプレート無し）。貢献度のサマリーカードを確かめる。今日に自分の洗濯 `laundry`（10pt）とパートナーの料理 `cooking`（30pt）、40日前に自分の掃除 `cleaning`（20pt）、半年前にパートナーの買い物 `shopping`（15pt）を終えている。起動時に取得済みなのは今日の分だけで、前の期間へ戻ると追加でフェッチする（無料プラン。3ヶ月より前は保存期間の案内を出す） |
| `contribution-premium` | `contribution` と同じ。プレミアムプランを購読中（保存期間の制限と広告が無い） |
| `profile` | プロフィール設定。ユーザー名は「たいち」、プロフィール画像は未登録 |
| `profile-with-image` | `profile` と同じ。プロフィール画像を登録してある（`Account/own/ProfileImages/registered.jpg`） |
| `profile-save-fails` | `profile-with-image` と同じ。アカウント・画像の書き込みがすべて失敗する |
| `frequent-none` | いつもの家事の管理画面。まだ登録していない。テンプレートに洗濯・掃除（月曜）と料理（木曜）がある（無料プラン） |
| `frequent-registered` | いつもの家事の管理画面。洗濯のカテゴリ `preset.laundry` に洗濯 `laundry`・洗濯物をたたむ `folding`、カテゴリ「庭」`garden` に水やり `watering`、「その他」に布団干し `futon`。テンプレートは `frequent-none` と同じ（無料プラン） |
| `frequent-limit` | いつもの家事の管理画面。無料プランの上限の10件（`item1`〜`item10`）まで登録している |
| `frequent-save-fails-once` | `frequent-registered` と同じ。最初の書き込みだけ失敗する |
| `frequent-load-fails` | `frequent-registered` と同じ。最初の購読が失敗し、読み込みに失敗した画面から始まる |
| `register` | 家事の登録シートを開く元の画面。いつもの家事に洗濯 `laundry`（10pt）・風呂掃除 `bath`（20pt）があり、入力履歴にゴミ出し（5pt）がある（無料プラン）。いつもの家事に保存した家事のIDは `frequent-1` から順に振る |
| `register-frequent-limit` | 家事の登録シートを開く元の画面。無料プランの上限の10件（`item1`〜`item10`）までいつもの家事を登録している |
| `register-fails-once` | `register` と同じ。最初の家事の書き込みだけ失敗する |
| `register-frequent-save-fails` | `register` と同じ。いつもの家事への書き込みだけ失敗する（家事は登録できる） |
| `thanks-today` | ありがとうを伝えられる今日の家事の一覧。パートナーが料理 `cooking`（まだ送っていない）・洗濯 `laundry`（ありがとうだけ送った）を終えている。自分が終えた掃除は並ばない |
| `thanks-past` | 過去のありがとう漏れの一覧。昨日にパートナーが買い物 `shopping`・ゴミ出し `trash`、2日前に風呂掃除 `bath` を終えている（どれもまだ送っていない） |
| `thanks-fails-once` | `thanks-today` と同じ。最初の書き込みだけ失敗する |
| `paywall` | ペイウォールを開いた状態（無料プラン）。月額 `$rc_monthly`（¥300）・年額 `$rc_annual`（¥3,000）を並べる。購入はできるが、復元できる購入は無い |
| `paywall-cancel` | `paywall` と同じ。購入の確認でキャンセルする |
| `paywall-pending` | `paywall` と同じ。購入が承認待ちになる |
| `paywall-fails` | `paywall` と同じ。購入も復元も失敗する |
| `paywall-restorable` | `paywall` と同じ。年額の購入を復元できる |
| `paywall-load-fails-once` | `paywall` と同じ。最初のプランの取得だけ失敗する |
| `paywall-plan-change` | `paywall` と同じ。年額を契約中で、プランを変えるために開く（年額は選べない） |
| `subscription-management` | サブスクリプション管理を設定からpushで開いた状態。年額を自動更新で契約中。年額の購入を復元できる。OSのサブスクリプション管理の画面を開くと、代役が数えて `openedManageSubscriptionsCount` に出す |
| `subscription-management-restore-not-found` | `subscription-management` と同じ。復元できる購入が無い（復元すると無料プランになる） |
| `subscription-management-restore-fails` | `subscription-management` と同じ。購入の復元が失敗する |
| `board` | 家事ボード。`today` と同じ今日の家事3件と、昨日の未完了のゴミ出し `trash-yesterday`（無料プラン。日付の一覧の先頭に保存期間の案内を出す） |
| `board-postpone-same-title` | `board` と同じ。明日にも洗濯 `laundry-tomorrow` があり、今日の洗濯を明日へまわすと確認のアラートを出す |
| `board-write-fails-once` | `board` と同じ。最初の書き込みだけ失敗する |
| `board-completed-by-partner` | `board` と同じ画面。サーバーでは、洗濯をパートナーが先に完了にしている（画面はまだ未完了のまま。完了にすると関数が「同居人が先に変更した」で弾く）。エミュレーターでも動く |
| `board-offline` | `board` と同じ。端末がオフラインと分かっていて（`NetworkStatusClient`が`false`を返す）、家事の操作はバックエンドを呼ばずにオフラインのエラーで止まる。エミュレーターでも動く |
| `board-template` | `board` と同じ。今日の曜日の家事テンプレートに、まだ登録していない風呂掃除 `template-bath-20260101`（15pt）がある |
| `board-template-requested` | `board-template` と同じ。今日のテンプレートの風呂掃除は登録済み（`bath-today`）で、自分がはなこさんにお願いしている。別の日へまわしたときのお願いの引き継ぎを、Emulator のドキュメントで確かめるのに使う |
| `incomplete-list` | 今日の未完了の家事の一覧。`today` と同じ家事（洗濯 `laundry`・掃除 `cleaning` が未完了） |
| `dashboard` | ダッシュボード。今日の未完了の洗濯 `laundry`（10pt）とパートナーが完了にした料理 `cooking`（30pt）、昨日のやり残しのゴミ出し `trash`（5pt）、4ヶ月前のやり残しの窓拭き `window`（15pt）。今日より前は3ヶ月分を読み込んだ状態から始めるので、窓拭きはまだ出ない（無料プラン・テンプレート無し） |
| `dashboard-premium` | `dashboard` と同じ。プレミアムプランを購読中で、テンプレートを登録している。やり残しの末尾までスクロールすると窓拭きを読み込む |
| `dashboard-load-fails-once` | `dashboard` と同じ。最初のグループの購読だけ失敗し、読み込みに失敗した画面から始まる |
| `dashboard-thanks-received` | ダッシュボード。今日の家事が2件とも完了済みで、自分の洗濯 `laundry` にはなこさんからありがとうが届いていて、パートナーの料理 `cooking` には自分がありがとうを伝えた。励ましのカードに、ねぎらいのコメント（AIが作った決まった文）と届いたありがとうが出る |
| `dashboard-requested` | `dashboard` と同じ家事に、はなこさんから自分へお願いされた今日の掃除 `cleaning`（未完了）を足す。励ましのカードの先頭にあなたへのお願い（`encouragement.lead` が `receivedRequest`）が出る |
| `setting` | 設定画面。グループに参加している無料プランのアカウント（Apple連携済み）。問い合わせは `inquiries` と同じで、未読が1件ある。招待のトークンは `invitation-token`。開いた画面（push・全画面・シート）を上に重ねて動かせる |
| `setting-anonymous` | `setting` と同じ。匿名のまま（Apple連携の行が出て、招待を送るとApple連携のシートを出す） |
| `setting-premium` | `setting` と同じ。自動更新中のプレミアムプランを契約している（退会の確認に解約手続きへの導線が出る） |
| `setting-invitation-fails` | `setting` と同じ。招待リンクの発行が失敗する |
| `setting-notification` | 通知設定。通知が許可されていて、ふりかえり通知は21:00にオン。Live Activity・お知らせの通知もオン |
| `setting-notification-live-activity-off` | `setting-notification` と同じ。設定アプリでLive Activityが許可されていない |
| `setting-notification-not-determined` | 通知設定。通知の許可をまだ決めていない（案内からダイアログで許可する） |
| `setting-notification-denied` | 通知設定。通知を許可しなかった（案内から設定アプリの通知の設定を開く） |
| `debug-menu` | 設定画面のデバッグメニュー（設定からpushで開いた状態）。アプリの評価の記録があり、ありがとうを3回受け取って課金のきっかけを使い済み。ログイン情報を失効させると、トークンの取り直しは失敗する。退会・Live Activityの開始などの画面の外で起きることは、代役が数えて `debugMenu.effects` に出す。全画面で出す画面（オンボーディング・P2P登録・Paywall）の中身は動かさない |
| `debug-menu-fails` | `debug-menu` と同じ。Live Activityの開始・ログイン情報の失効・退会が失敗する |
| `announcements` | お知らせの一覧を開く元の画面（ベル）。未読のメンテナンスのお知らせ `maintenance`（リンクあり）と、既読のアップデートのお知らせ `release` がある。起動時の取得を終えた状態から始まり、バッジは1 |
| `announcements-empty` | `announcements` と同じ画面。お知らせがまだ1件も無い |
| `announcements-load-fails` | `announcements` と同じ。最初の2回の取得（起動時のベルのバッジと、一覧を開いたとき）が失敗する |
| `announcements-offline` | `announcements` と同じ。起動時の取得を終えた後に、端末がオフラインと分かっている。一覧を開いても既読にしない（fixtureだけ） |
| `welcome` | ログイン前の説明画面（招待なし）。匿名で始めても（`anonymous`）、Apple IDでログインしても（`own`）サインインできる |
| `welcome-invited` | `welcome` と同じ。招待リンクを開いてから起動していて、はなこからの招待を案内する |
| `welcome-fails` | `welcome` と同じ。匿名でのサインインもApple IDでのログインも失敗する |
| `account-link` | 設定から開いたアカウント連携の画面（閉じられる）。匿名（`anonymous`）で使っていて、連携できる |
| `account-link-required` | 匿名のままグループに参加していて、全画面で連携を求められる（閉じられない） |
| `account-link-in-use` | `account-link` と同じ。Appleアカウントがすでに別のアカウント（`existing`）で使われていて、切り替えるかを確認する |
| `account-link-fails` | `account-link` と同じ。連携に失敗する |
| `inquiries` | 問い合わせの一覧（設定からpushで開いた状態）。運営の返信が未読の不具合の報告 `bug-report`（メッセージ4件。最新の2件を出し、残りは `loadOlder`）と、返信の無い使い方の質問 `usage` がある。詳細を開くと、iOSの設定画面のナビゲーションの代わりに代役が積む |
| `inquiries-empty` | 問い合わせの一覧。問い合わせがまだ1件も無い |
| `inquiries-send-fails` | `inquiries` と同じ。問い合わせの作成とメッセージの送信が、送信頻度の上限（`rateLimited`）で失敗する |
| `inquiries-load-fails-once` | `inquiries` と同じ。最初の一覧の取得だけ失敗し、読み込みに失敗した画面から始まる |
| `inquiries-offline` | `inquiries` と同じ。問い合わせの取得は通るが、端末がオフラインと分かっていて、開いても既読にしない（fixtureだけ） |
| `onboarding` | 匿名（`anonymous`）で始めたオンボーディング。ニックネームの登録から始まる。通知の権限は未決定で、クリップボードに招待リンク（`fixture-pasted-token`）がある。パートナー登録で行動すると、Apple連携を求める |
| `onboarding-apple` | Apple IDでログインして（`own`）始めたオンボーディング。通知の権限は決定済みで、Apple連携と通知の案内のステップが出ない |
| `onboarding-fails` | `onboarding` と同じ。招待の発行に失敗し、クリップボードに招待リンクが無い |
| `join` | 招待リンクからグループに参加する画面を開いた状態。はなこさんの招待で、参加するとグループ `invited-cohabitant` の新しいメンバーになる（本人はまだどのグループにも入っていない） |
| `join-already-member` | `join` と同じ画面。開いたのは自分のグループの招待リンクで、参加してもすでにメンバーになっている |
| `join-expired` | 招待リンクの有効期限が切れていて、招待の概要を取得できない（参加ボタンを押す前に失敗を出す） |
| `join-fails` | `join` と同じ画面。参加しようとすると、すでに別のグループに入っていて参加できない |
| `join-offline` | `join` と同じ画面。参加しようとすると、端末がオフラインと分かっていて、`FunctionsService`と同じく関数を呼ばずに `offline` の失敗になる（fixtureだけ） |
| `launch-signed-out` | サインインしていない状態で起動し、説明画面に入る。`start`（匿名）でオンボーディングに、Apple IDでログインすると登録済みの `own` でホームに入る |
| `launch-logged-in` | Apple IDでサインイン済みで、グループに入っているアカウント `own` がある状態で起動し、ホームに入ってダッシュボードのタブを出す（家事は無い）。`selectAppTab` で家事ボードに切り替えられる |
| `launch-not-registered` | 匿名でサインイン済みで、アカウントをまだ登録していない状態で起動し、オンボーディングに入る。全ステップを終えるとホームに入る |
| `launch-account-link-required` | 匿名のままグループに参加しているアカウント `anonymous` で起動し、全画面のApple連携の画面に入る |
| `launch-account-load-fails` | Apple IDでサインイン済みだが、最初のアカウントの取得だけ失敗する状態で起動する。サインアウトして、失敗を添えた説明画面に戻る。ログインし直すとホームに入る |
| `launch-force-update` | `launch-logged-in` と同じ。強制アップデートが必要で、ホームの代わりに案内を出す |
| `launch-maintenance` | `launch-force-update` と同じ。メンテナンス中でもあり、強制アップデートより優先してメンテナンスの案内を出す |
| `launch-not-joined` | Apple IDでサインイン済みで、まだグループに入っていないアカウント `own` で起動し、未登録のホームに入る。`openJoin` で招待リンクの参加画面を全画面で出し、参加するとホームの中身がダッシュボードになる |
| `launch-thanks-received` | `launch-logged-in` と同じ。今日の家事が2件とも完了済みで、ダッシュボードの励ましのカードに届いたありがとうが出る（1日3回まで。タブを往復するたびに1回と数える） |
| `detail-fails-once` | `detail` と同じ。最初の書き込みだけ失敗する（「やらない」・メモのチェック・メモの保存などで、詳細にエラーを出す） |
| `detail-completed-fails-once` | `detail-completed` と同じ。最初の書き込みだけ失敗する（手伝った人の保存で、シートにエラーを出す） |
| `detail-images-fails-once` | `detail-images` と同じ。最初の書き込みだけ失敗する（画像を添える・消すときに、画像の欄・拡大表示にエラーを出す） |
| `incomplete-list-fails-once` | `incomplete-list` と同じ。最初の書き込みだけ失敗する（行のメニューの操作で、一覧にエラーを出す） |
| `p2p-registration` | 近くの相手とP2Pで登録する画面を開いた状態。相手の端末はfixture（`FixtureP2PBackend`）が状態機械をもう1つ動かして演じ、探し始めるとはなこさん（`はなこ_partner`）が見つかってつながる。登録を開始すると相手も開始し、自分がリーダーになる。`tick`で役割を送り合うと、招待の受け渡しと相手の参加を経て、自分のアカウントにグループのID `p2p-cohabitant` が入る |
| `p2p-registration-follower` | `p2p-registration` と同じ。相手があいこさん（`あいこ_partner`）で、相手がリーダーになり、自分は相手の招待で参加する |
| `p2p-registration-partner-cancels` | `p2p-registration` と同じ。登録を開始すると、相手は確認でキャンセルする |
| `p2p-registration-partner-leaves` | `p2p-registration` と同じ。登録を開始すると、相手との接続が切れる |
| `p2p-registration-send-fails` | `p2p-registration` と同じ。相手への送信が失敗し、接続が切れる |
| `p2p-registration-join-fails` | `p2p-registration-follower` と同じ。相手の招待でグループに参加しようとすると失敗する |
| `board-empty` | 家事ボード。家事が1件も無い（無料プラン）。完了にする・メニューの操作は並ばない |
| `incomplete-list-empty` | 今日の未完了の家事の一覧。家事が1件も無く、操作は並ばない |
| `thanks-today-empty` | ありがとうを伝えられる今日の家事の一覧。パートナーが終えた家事が無く、操作は並ばない |
| `thanks-past-empty` | 過去のありがとう漏れの一覧。ありがとう漏れが無く、操作は並ばない |
| `template-load-fails-once` | `template-weekly` と同じ。最初のテンプレートの取得だけ失敗し、読み込めなかった画面を出す（`retry` で読み直す） |
| `template-save-fails-once` | `template-weekly` と同じ。最初の保存だけ失敗し、変更を残したままエラーを出す |
| `dashboard-many-incomplete` | ダッシュボード。今日の未完了の家事が5件あり、「もっと表示する」から今日の未完了の家事の一覧を開ける。明日にも洗濯があり、今日の洗濯を明日へまわすと確認のアラートを出す |
| `dashboard-write-fails-once` | `dashboard` と同じ。最初の書き込みだけ失敗する（行のメニューの操作で、ダッシュボードにエラーを出す） |
| `register-premium` | `register` と同じ。プレミアムプランで、入力中の家事に画像を添えられる（画像のIDは `id-1` から順に振る） |

現在日時は2026/1/1 12:00（JST）に固定している。プロセスごとに新しい保存先を作るので、起動をまたいで完了は残らない。

### 外部依存と保存先

| 外部依存 | CLI・行動テストでの扱い |
|---|---|
| 端末内の保存（GRDBのDB・UserDefaults） | 本物（InfraPackageの `HometePersistence`）。シナリオの環境ごとに分けた保存先（`ScenarioStorage`）を使う |
| Firestore・Cloud Functions・Storageなど | fixture（`FixtureHouseworkBackend`・`FixtureProfileBackend` など）。成功・失敗はシナリオで決める。`FixtureProfileBackend` は上げた画像の保存先だけを持ち、画像のIDを `image-1` から順に振る。写真の切り抜きは、範囲によらず決まったJPEGを返す |

fixtureと代役は `HometeScenarioSupport` にある。外部依存の境界のClientを差し替えるもの（`FixtureXxxBackend`）と、開く元の画面がCLIに無いときに、開く・閉じた結果を受けるだけをする代役（`FixtureXxxHost`）がある。

| fixture | 代わりにするもの |
|---|---|
| `FixtureHouseworkBackend` | 家事のFirestore・Functions。`writeFailures` の回数だけ書き込みを失敗させる |
| `FixtureHouseworkTemplateBackend` | 家事テンプレートのFirestore。保存はバージョンの楽観ロックで、取得・保存を決めた回数だけ失敗させられる |
| `FixtureFrequentHouseworkBackend` | いつもの家事のFirestore。リスナーは始めたときと書き込みのたびに値を流す |
| `FixtureHouseworkEntryHistory` | 端末内に保存する家事の入力履歴（シナリオごとに作り直す） |
| `FixtureCohabitantBackend` | グループの購読。購読のたびにグループを1回届けて終わる |
| `FixtureCohabitantInvitationBackend` | 招待リンクを受け付けるFunctions |
| `FixtureAccountBackend` | アカウントのFirestore |
| `FixtureAuthBackend` | Firebase Auth（Sign in with Appleでのログイン・連携を含む）。サインインすると認証状態のリスナーへ流す |
| `FixtureProfileBackend` | アカウントと、プロフィール画像のStorage |
| `FixtureAnnouncementBackend` | お知らせを配信するサーバー |
| `FixtureInquiryBackend` | 問い合わせのFunctions |
| `FixturePurchaseBackend` | StoreKit・RevenueCatとの境界（ペイウォール・サブスクリプションの管理） |
| `FixtureP2PBackend` | `P2PSessionClient`（Multipeer Connectivity。[ADR-0084](../adr/0084-p2p-session-client-boundary.md)）。相手の端末は、同じ状態機械をもう1つ動かして演じる |

| 代役（画面名） | 開く画面 |
|---|---|
| `FixtureMemoEditHost`（`memoEditHost`） | 家事メモの編集シート |
| `FixtureHouseworkDetailHost`（`houseworkDetailHost`） | 家事詳細 |
| `FixtureRegisterHouseworkHost`（`registerHouseworkHost`） | 家事の登録シート |
| `FixturePaywallHost`（`paywallHost`） | ペイウォール |
| `FixtureAnnouncementListHost`（`announcementListHost`） | お知らせの一覧（ダッシュボードのベルの代わり） |
| `FixtureAccountLinkHost`（`accountLinkHost`） | アカウント連携 |
| `FixtureCohabitantJoinHost`（`cohabitantJoinHost`） | 招待リンクからグループに参加する画面（`AppTabView` の代わり） |
| `FixtureCohabitantRegistrationHost`（`cohabitantRegistrationHost`） | 同居人の登録 |
| `FixtureAppLaunchHost` | 起動（`RootView` の代わりに、認証・アカウントの変化を `AppLaunchViewModel` へ渡す） |
| `FixtureSettingHost`・`FixtureSettingNotificationHost`・`FixtureInquiryHost`・`FixtureSubscriptionManagementHost`・`FixtureDebugMenuHost` | 設定・通知設定・お問い合わせ・サブスクリプションの管理・デバッグメニュー。外へ出る操作（サインアウト・設定アプリ・OSの管理画面を開くなど）を数える。お問い合わせの代役は、詳細を設定画面のナビゲーションの代わりに自分へ積む |

外部依存の向き先（`ScenarioBackend`）には、fixtureのほかにFirebase Emulator Suite（`emulator`）がある（[ADR-0081](../adr/0081-switch-behavior-test-backend-between-fixture-and-emulator.md)）。
エミュレーターでは、`HometeFirebaseClients` の本物のClientを通して、クエリ・データの変換・セキュリティルール・Callableまで確かめられる。
エミュレーターに向けて動かせる入口は、iOSシミュレーターの行動テストと、macOSのCLI・行動テスト（下の「エミュレーターに向けて行動テストを流す」「macOSのCLI・行動テストをエミュレーターに向ける」）。Linuxでは動かせない。

- シナリオごとに、どの向き先で動くか（`Scenario.supportedBackends`）。書き込みの失敗を注入するシナリオ（`writeFailures`）と、家事テンプレートの画面のシナリオ（`template-*`。テンプレートのClientを`FixtureHouseworkTemplateBackend`にしか向けていない）・いつもの家事の管理画面と家事の登録シートのシナリオ（`frequent-*`・`register*`。いつもの家事のClientを`FixtureFrequentHouseworkBackend`にしか向けていない）と、Storageを使うプロフィール設定のシナリオ（`profile*`。エミュレーターの向き先にStorageが無い）はfixtureだけで動く
- エミュレーターに入れるユーザーとドキュメント（`Scenario.makeSeed()`）。fixtureと同じメンバー・サーバーに保存されている家事から作り、`ScenarioSeed.apply(to:)` でエミュレーターの中身を消してから入れる
- エミュレーターのREST API（InfraPackageの `HometeEmulatorSupport`）。ホストはFirebaseの標準の環境変数（`FIRESTORE_EMULATOR_HOST`・`FIREBASE_AUTH_EMULATOR_HOST`）と `FIREBASE_FUNCTIONS_EMULATOR_HOST` から読む
- エミュレーターに向けたFirebaseの構成（InfraPackageの `HometeEmulatorClients`）。`EmulatorFirebase.configure()` が `demo-homete` の `FirebaseApp` を作ってAuth・Firestore・Functionsを向け、ダミーのApp Checkのトークンを付ける。`signIn(uid:)` は署名の無いカスタムトークンでサインインする
- エミュレーターに向けたシナリオの環境（AgentToolsPackageの `HometeScenarioEmulator`）。`Scenario.makeEmulatorEnvironment(storage:firebase:)` がシードを入れて本人（`own`）でサインインし、本物のClientで `AgentSession` を作る
  - シードを入れたら、シードした家事すべてにFunctions（`sethouseworkexpiredat`）が保持期限（`expiredAt`）を付けるまで待ってから始める（20秒で失敗）。このトリガーは家事・グループ・メンバーのAccountをトランザクションで読むので、付け終わる前に進めると、同じAccountに書く次のシナリオのシードとぶつかる
  - グループのIDはシナリオを始めるたびに変える（`fixture-cohabitant-<UUID>`、`Scenario.inCohabitant(_:)`）。前のシナリオの家事で動いているトリガー（`sethouseworkexpiredat` のトランザクションなど）が、同じパスに書く次のシードとぶつかって `Transaction lock timeout` になるため。画面の出力（JSON）にグループのIDは出ないので、fixtureと同じ出力になる。メンバー・家事のIDは変えない
- `AgentSession.settle()` は、エミュレーターでは書き込みがサーバーに届くまで（`EmulatorFirebase.waitForSync`）も待つ。操作のあと非同期に進む変化は `AgentSession.waitUntil(timeout:_:)` で条件が満たされるまで待つ
- シナリオの環境は、fixtureでもエミュレーターでもFirestoreを購読しない。`completed-by-partner` のように、サーバーより古い画面から始めるシナリオがあるため。サーバー側だけで起きた変化（パートナーの操作・Functionsが書いたドキュメント）は画面に届かないので、確かめるときは `driver.serverItems()` でサーバーを読む。画面で確かめたいシナリオを足すときは、購読と、環境を手放すときの解除を足す

起動したエミュレーターに向けるテスト（`ScenarioSeedEmulatorTests`・InfraPackageの `EmulatorRoundTripTest`）は、`FIRESTORE_EMULATOR_HOST` があるときだけ流れる。CIでは飛ばされる。

- CLIは、起動ごとに一時ディレクトリへDBのファイルを作り、そのパスを標準エラー出力に出す。動かしている間は `sqlite3 <パス>` で中身を見られる。終了すると、DBのファイルとUserDefaultsのsuiteを消す
- 行動テストは、テストごとにメモリ上のDBと使い捨てのsuiteを使う（`BehaviorDriver` が作る）
- いまCLIから動かせる画面は、端末内の保存を使っていない。使う画面を足すときは、fixtureを作らず、`Scenario` の中で `storage.database`・`storage.userDefaults` から本物のClientを作って渡す（`HouseworkEntryHistoryClient.live(database:userDefaults:)`・`ScreenTutorialStateClient.live(userDefaults:)` など）

## 行動テストを書く・流す

```bash
make test-behavior                                      # 全部
make test-behavior FILTER=HouseworkCompleteBehaviorTests
```

テストは `AgentToolsPackage/Tests/HometeBehaviorTests/` に置き、`BehaviorDriver` でCLIと同じ `AppIntrospector` を通して操作する。

```swift
let driver = try await BehaviorDriver(.today)
try driver.perform("complete", ["id": "laundry"])
try await driver.performAndSettle("save")

#expect(driver.snapshot == AppSnapshot(…))   // 状態は丸ごと比べる（swift-test-implementation スキル）
```

- 非同期の処理の完了は `performAndSettle` / `introspector.settle()` で待つ。固定時間のsleepは使わない
- サーバーに書かれた家事は `driver.serverItems()` で確かめる（fixtureなら手元の家事、エミュレーターならFirestoreから読んだ家事）
- `BehaviorDriver` は `try await BehaviorDriver(.today)` で作る。向き先は環境変数 `HOMETE_BACKEND`（`fixture`・`emulator`）で決まり、既定はfixture
- fixtureでしか動かないシナリオ（失敗を注入するもの・家事テンプレートの画面）のテストには、`@Test(…, .supported(by: .completeFailsOnce))` を付ける（Suiteの全部が当てはまるなら`@Suite`に付ける）。エミュレーターに向けたときは飛ばされる
- iOSでは家事のリスナーが書き込んだ家事を届けるが、CLI・行動テストにはリスナーが無い。`settle()` は処理が終わった後、書き込みがサーバーに届くのを待ち、サーバーの家事が前に見たときから変わっていれば、変わった家事の日の家事を取り直してStoreへ届ける（`ScenarioStoreRefresher`。fixtureでもエミュレーターでも同じ。メモの保存・別の日へまわす・画像を添えるのように、書いた後に一覧を取り直さない操作も反映するため）。変わっていなければ取り直さないので、競合のシナリオは操作する前の古い画面のまま始まる
- CLIのプロセスそのもの（JSONの入出力）は `CLIProcessTests` で確かめている。操作を足しただけなら、行動テストはIntrospection経由で書けばよい

### エミュレーターに向けて行動テストを流す

同じ行動テストを、iOSシミュレーターでFirebase Emulator Suiteに向けて流せる。CIでは流さないので、Clientの実装・シナリオのシード・セキュリティルール・Callableに関わる変更をしたら手元で流す。

FirebaseAuthはサインインをKeychainに保存するので、ホストアプリのないシミュレーターのテストでは `-34018` で失敗する。
そのため専用のxcodeproj（`hometeEmulator.xcodeproj`）のホストアプリ `hometeEmulatorHost` の中で、`AgentToolsPackage/Tests/HometeBehaviorTests` と同じソースを動かす（`CLIProcessTests` だけは外している）。
向き先（`HOMETE_BACKEND=emulator` とエミュレーターのホスト）はテストプラン `hometeEmulatorTests.xctestplan` で渡す。

前提:

- homete_backendのチェックアウト。場所は `HOMETE_BACKEND_DIR`（既定はこのリポジトリの隣の `../homete_backend`）。**homete_backendの最新のmainで `npm run build` 済みのもの**を指すこと（`firebase/functions` で `npm ci && npm run build`）。エミュレーターはビルドしたJSを読むので、既定の `../homete_backend` が古いブランチのままだと、家事の完了のCallableなどが無くて行動テストが失敗する（ソースのほうが新しいと警告は出すが、ブランチが古いことは検知できない）
- Node・Java・Firebase CLI

```bash
make emulator-start HOMETE_BACKEND_DIR=~/work/homete_backend   # バックグラウンドで起動し、使えるようになるまで待つ
xq run --label "homete エミュレーターの行動テスト" --sim "iPhone 17" -- make test-behavior-simulator
xq run --label "homete エミュレーターの行動テスト" --sim "iPhone 17" -- make test-behavior-simulator FILTER=HouseworkCompleteBehaviorTests
make emulator-stop                                               # startで起動したものだけを止める
```

- エミュレーターのプロジェクトIDは `demo-homete`。ログ・PIDはworktreeの `Build/firebase-emulator/`、DerivedDataは `Build/EmulatorDerivedData` に置く。homete_backendのファイルは書き換えない
- Auth・Firestore・Functions・Storageを起動する。Storageはアプリからは使わないが、Functionsのトリガー（`deleteuserdata`・`deletehouseworkimages`）が消す画像の置き場所として要る。無いとトリガーが1件ずつ失敗に時間をかけてFunctionsのエミュレーターが詰まり、ほかのトリガーが遅れる
- ポート（Auth 9099・Firestore 8080・Functions 5001・Storage 9199）をほかのエミュレーターが使っていれば、起動せずに止まる。ほかの人が起動したエミュレーターは止めない
- シミュレーターはxqで借りたもの（`XQ_SIM_UDID`）を使う。xqを通さないときは `SIMULATOR=<名前>`（既定は `iPhone 17`）
- テストは並べずに1件ずつ流す（テストプランで並列を切っている）。シナリオを始めるたびにエミュレーターの中身を消してシードを入れ直す
- エミュレーターに向けるテスト（`make test-behavior-simulator`・`make test-behavior BACKEND=emulator`・`make test-emulator-clients`）は、Mac全体で1本ずつ流れる（`scripts/with-emulator-lock.sh`）。ほかのworktreeなどで流れていれば、終わるまで待つ

### macOSのCLI・行動テストをエミュレーターに向ける

CLIと行動テストは、macOSでもシミュレーターを使わずにエミュレーターに向けられる。前提とエミュレーターの起動・停止は、上の「エミュレーターに向けて行動テストを流す」と同じ。

```bash
make emulator-start HOMETE_BACKEND_DIR=~/work/homete_backend
make run-cli SCENARIO=today BACKEND=emulator
xq run --label "homete エミュレーターの行動テスト（macOS）" -- make test-behavior BACKEND=emulator
xq run --label "homete エミュレーターの行動テスト（macOS）" -- make test-behavior BACKEND=emulator FILTER=HouseworkCompleteBehaviorTests
make emulator-stop
```

署名していないmacOSのプロセスでは、FirebaseAuthのKeychainへの保存が `-34018` で失敗する。そのため `AgentToolsPackage/KeychainShim` のCのライブラリ（`libHometeKeychainShim.dylib`）が、`SecItemAdd`・`SecItemCopyMatching`・`SecItemUpdate`・`SecItemDelete` を、汎用パスワードの項目だけプロセスの中のメモリ上の保存に差し替える（dyldのinterpose。[ADR-0081](../adr/0081-switch-behavior-test-backend-between-fixture-and-emulator.md)）。ログインキーチェーンには何も書かず、許可のダイアログも出ない。

- CLIは、実行ファイルにこのライブラリをリンクしているので、そのままで差し替わる。`--backend emulator` を直接渡してもよい（`homete-cli --scenario today --backend emulator`）
- 行動テストのテストバンドルは起動の後に読み込まれるので、リンクしても差し替わらない。`make test-behavior BACKEND=emulator` は、ツールチェーンの `swift-test` を直接呼んで `DYLD_INSERT_LIBRARIES` で読み込ませる。`/usr/bin/swift` はSIPで守られていて、子プロセスに `DYLD_*` を渡さないので、`swift test` に環境変数を付けるだけでは効かない
- 差し替わっていないままエミュレーターに向けると、CLIは起動を止め、行動テストは `keychainShimNotLoaded` で失敗する
- 行動テストは並べずに1件ずつ流す（`--no-parallel`）。`FIRESTORE_EMULATOR_HOST` などを既定のホストで渡すので、`ScenarioSeedEmulatorTests` も流れる
- fixtureでしか動かないシナリオ（失敗を注入する `complete-fails-once`・家事テンプレートの画面の `template-*`）は、CLIでは起動できず、行動テストでは飛ばされる
- 差し替えの単体テストは `swift test --package-path AgentToolsPackage/KeychainShim` で流す（macOSだけ。CIでは流れない）

### HometeFirebaseClientsのClientをエミュレーターで確かめる

`InfraPackage/Tests/HometeFirebaseClientsTests` は、`HometeFirebaseClients` のClient（`liveValue`）を、エミュレーターに向けて本物のSDK・homete_backendのセキュリティルール・Functionsで確かめる。読み書き・購読・ルールで拒否されるケースを、Clientごとに置く。CIでは流さない。前提とエミュレーターの起動・停止は、上の「エミュレーターに向けて行動テストを流す」と同じ。

```bash
make emulator-start HOMETE_BACKEND_DIR=~/work/homete_backend
xq run --label "homete Clientのエミュレーターのテスト" -- make test-emulator-clients
xq run --label "homete Clientのエミュレーターのテスト" -- make test-emulator-clients FILTER=HouseworkClient
make emulator-stop
```

- macOSだけで流す。Keychainの差し替えは、KeychainShimのパッケージだけでビルドした `libHometeKeychainShim.dylib` を `DYLD_INSERT_LIBRARIES` で読み込ませる（行動テストと同じ理由）
- InfraPackageはmacOSで `AppRoot` をビルドできないので、テストバンドル（`InfraPackagePackageTests`）だけをビルドし、`HometeFirebaseClientsTests` だけを流す（`HometeEmulatorSupportTests` はエミュレーターの中身を消すので混ぜない）。`FILTER` はSuite名などの正規表現で、`HometeFirebaseClientsTests.` の後ろに付く
- テストは `FirebaseClientsEmulatorTests` の中にSuiteとして置き、1件ずつ流れる（サインイン中のユーザーがプロセスに1つのため）
- テストごとに `EmulatorTestGroup.seed(namespace: UUID().uuidString)` で、名前空間を付けたグループと3人のユーザー（`own`・`partner`・グループ外の `outsider`）を入れる。エミュレーターの中身は消さないので、起動し直さずに何度でも流せる
- ルールで本人にも読めないドキュメントや、ルールを通さずに確かめたい結果は、エミュレーターのREST API（`FirestoreEmulator.document(at:)`）で読む。同居人の端末やFunctionsが書いたことに見立てる書き込みも、REST APIで直接書く
- 購読は `StreamRecorder` で届いた値をため、`waitUntil` で期待どおりになるまで上限つきで待ってから比べる。終わったら購読を解除する

CI（`ci_agent_tools.yml`）は、Ubuntuで、Dockerの公式イメージ `swift:6.3-noble` を使って流す。端末内の保存先とエミュレーターのREST APIの道具のテスト（InfraPackageの `HometePersistenceTests`・`HometeEmulatorSupportTests`）も同じジョブで流す。

- Linuxでは文言の訳を引かない。文言を比べるときは日本語（String Catalogのキー）になる
- CLI・行動テストが通る経路に、Apple専用のフレームワーク（CoreGraphics・AuthenticationServicesなど）を使うコードを入れると、CIのビルドが落ちる。`#if canImport(...)` で分けるか、経路の外に置く
- 手元で同じことを確かめるなら、Docker（colima）で `swift:6.3-noble` を使う。GRDBのビルドに `libsqlite3-dev`、`make test-behavior` に `make` が要る（イメージに入っていない）。依存は `Package.linux.resolved` を `Package.resolved` に置いてから解決する（CIと同じ手順は `ci_agent_tools.yml` を見る）

## モンキーテストで探す

`make cli-monkey` は、全シナリオで `ls` に並んだ操作をランダムに選んで `do` し続け、次を探す（方式の判断は [ADR-0088](../adr/0088-cli-monkey-test-as-subprocess-script.md)）。ローカル専用で、CIでは流さない。

| 種類（`kind`） | 見つけるもの |
|---|---|
| `crash` | プロセスの異常終了（`fatalError`・`precondition` を含む） |
| `hang` | 1つのコマンドが `--timeout`（既定20秒）以内に返らない |
| `notAvailable` | `availableActions` に並んだ操作が `actionNotAvailable`・`unknownAction` で返る |
| `invalidArguments` | 妥当なつもりの引数が拒否された（推測の外れのこともある。下を参照） |
| `unexpectedError` | それ以外の `ok:false`、JSONとして読めない出力 |
| `deadEnd` | 操作が1つも並ばない |
| `unsettled` | `do` が返したスナップショットと、直後の `ls` が食い違う |
| `internalError` | モンキーのスクリプト自身の想定外の例外（ほかのシナリオ・シードの結果は残して報告に書く） |

```bash
make cli-monkey                                    # 全シナリオ × 5シード × 200ステップ（30秒ほど）
make cli-monkey SEEDS=20 START_SEED=5 STEPS=300    # シードを変えて深く流す
make cli-monkey SCENARIOS="board dashboard"        # シナリオを絞る
make cli-monkey-replay INDEX=3                     # report.json の issues[3] の最小の手順を流し直す
```

- 結果は `Build/cli-monkey/report.json` に、問題の種類・画面ごとにまとめて書く。各件の `scenario`・`seed` と、縮めた手順 `minimal_steps`（`do <JSON>` の並び）があれば、同じことを起こせる。乱数はシナリオ名とシードから作るので、同じシナリオ・シードなら同じ手順になる
- 引数の値は、スナップショットの値と操作の説明（`summary`）に書いた候補から選び、5%（`--invalid-rate`）はわざと不正な値（空文字・範囲外など）にする。わざと不正にした値の `invalidArguments` は数えない。推測が外れたときは、`invalidArguments` のメッセージが挙げた値（`（a・b）` など）で押し直し、それでも通らないものだけを残す。残った `invalidArguments` は、説明に候補が書かれていない・メッセージに候補が無い操作で推測が外れただけのことが多いので、CLIが正しく拒否しているかを見て切り分ける
- `deadEnd` には、閉じた後（`isDismissed`・`finished`）・説明画面の通信中・起動の案内画面・空の一覧のように、意図して操作が並ばない終わりも入る
- 見つけた問題を直したら、その手順を行動テストに書いて固定する

エミュレーター向けは `make emulator-start` の後に `make cli-monkey BACKEND=emulator SCENARIOS="…"` で流す（対象は `ScenarioBackendTests` でエミュレーターに対応させたシナリオ）。CLIは起動のたびにエミュレーターの中身を消すので、`JOBS` に関係なく1本ずつ順に流す。1ステップ0.5秒ほどかかるので、シード・ステップは減らす（27シナリオ × 2シード × 100ステップで20分ほど）。エミュレーターが読む homete_backend は、上の「エミュレーターに向けて行動テストを流す」と同じく、**最新のmainで `npm run build` 済み**のものを指すこと。

## 画面をまたぐpush

ダッシュボードから開く画面（ありがとうの一覧・今日の未完了の家事の一覧）は、iOSと同じく `HometeAppCore` の `ScreenNavigationPath` に積んだ値から作り、ダッシュボードの上に重ねる（[ADR-0086](../adr/0086-cross-screen-navigation-in-cli-screen-stack.md)）。
開く画面は、その画面を一番下に出すシナリオと同じ作り方で作るので、状態・操作はそのシナリオと同じものが出る。重ねている間は、スナップショットに一番下から一番上までの画面の並びが出る。

```json
"screenStack": [{"screen": "dashboard", "presentation": "root"}, {"screen": "thanksTargetList", "presentation": "push"}]
```

`screenStack` は画面をまたいで2つ以上重ねているときだけ出る。画面の中のシート（完了にするシートなど）は、今までどおり `currentScreen` だけで表す。
家事詳細も、ダッシュボード（今日の家事・やり残している家事の行）・今日の未完了の家事の一覧・家事ボードの行から、開く元の画面の上に重ねて開ける。
詳細は代役（`FixtureHouseworkDetailHost`）と同じ作り方で作り、詳細の戻るボタン（`back`）や、やらないにした後に閉じると、開く元の画面の並びから外す。
家事ボードはpushの並びをViewModelの状態（`detailPath`）で持つので、`AgentSession.Root.pushing(onto:path:pop:destination:)` に、pathを読む処理と戻る処理を渡している。

設定画面（`setting`）からは、pushした画面のほか、全画面（`presentation` が `fullScreen`）・シート（`sheet`）で出した画面も重ねる。
pushの並びは `SettingViewModel` の `state.path` から決める。問い合わせの一覧と詳細は1つの画面として重ね、詳細を開くと設定画面の `path` に積む。
iOSで設定画面と同じ実体を使うもの（アカウント・認証・問い合わせの一覧・サブスクリプション）は、fixtureでも開いた画面と共有する。
テンプレート・いつもの家事の保存先とStoreも、iOSのタブの画面と同じく設定画面と同じ間使い続ける（閉じて開き直しても保存した内容が残る）。
開いた画面で連携・購入して画面の外の値が変わると、設定画面のメニューと、後から開く画面にも出る（Apple連携を終えると `linkAccount` が消える、購入後に開いたテンプレートは広告を出さないなど）。

```json
"screenStack": [{"screen": "setting", "presentation": "root"}, {"screen": "paywall", "presentation": "fullScreen"}]
```

起動してホームに入ると（`launch-logged-in` など）、選んでいるタブの中身が `screenStack` の一番下になる。タブは層にせず、選んでいるタブはスナップショットの `appTab`（`selectedTab`）に出す。
タブの中身は初めて選んだときに作って持ち続けるので、タブを切り替えても、pushした画面やシートはそのまま残る。
タブの中身が全画面・シート・アラート・確認を出している間は、iOSではタブバーを押せないので、`selectAppTab`・`openJoin` を並べない（`AgentSession.Root.coversTabBar`）。
招待リンクの参加画面は、アプリの外から届くできごととして `openJoin` で開き、タブの画面ごと覆う `fullScreen` の層で重ねる。

```json
"screenStack": [{"screen": "houseworkBoard", "presentation": "root"}, {"screen": "cohabitantJoin", "presentation": "fullScreen"}]
```

画面の表示のライフサイクル（iOSの `onAppear`・`onDisappear`）は、見えている画面の変化から伝える。各画面が、今見えているときに出入りを受け取るViewModelを答え（`AgentSession.Root.visibleLifecycles`）、`AppIntrospector` が操作の後と処理を待ち終えた後に前と比べて、見えなくなったものに `disappeared`、見えるようになったものに `appeared` を送る。
タブ・push・全画面・分析画面のどれでも同じで、pushした画面・全画面の下は隠れ、シートの下は見えたまま（iOSと同じ）。届いたありがとうを1日3回まで出す数え方（`launch-thanks-received`）は、これで「ダッシュボードが出た回」を数えている。

## 画面・操作・シナリオを足す

1. 画面の状態と操作を `HometeAppCore` のViewModel（`State`・`Action`・`Message`・`update`）に足し、`HometeAppCoreTests` でテストする。
   UIPackageの `XxxScreen` は状態を読んで `send(_:)` するだけにする（[multimodules_structure.md](../multimodules_structure.md)）
2. `HometeIntrospection` の `AppSnapshot` に状態を、`AppIntrospector` の `availableActions()` と `allActionNames` に操作を足す。ここではActionへ渡すだけにし、判断はViewModelに置く
   操作が多い画面は `AppIntrospector+HouseworkTemplate.swift` のようにファイルを分け、操作の名前は画面ごとの集合（`houseworkTemplateActionNames`）にまとめてよい
3. 外部依存の振る舞いを変えたいなら、`HometeScenarioSupport` のfixture（`FixtureHouseworkBackend` など）に制御を足し、`Scenario` に名前付きのシナリオを足す（CLIから選べるのは `Scenario.all` に入れたものだけ）。
   `FixtureHouseworkBackend` の家事の状態を変える関数は、サーバー（homete_backend の `docs/api.md`）と同じ規則（`expectedState`・担当者の割合の検査とポイントの計算・テンプレートの家事の重複・ありがとうの判定）で検査する。サーバーの規則を変えたら、fixtureもそろえる
   端末内の保存はfixtureにせず、`ScenarioStorage` から本物のClientを作る（上の「外部依存と保存先」）。
   いくつもの画面から開くシートのように、開く元の画面がViewModelになっていない画面は、`AgentSession.Root` に一番下の画面を足し、開く元の画面の代役（`FixtureMemoEditHost` など）から始める。
   一番下の画面は、`AgentSession.Root` の作り方（`static func dashboard(_:calendar:)` など）を、その画面の操作と同じファイル（`AppIntrospector+Dashboard.swift`）に足す。
   画面の名前・状態・操作の求め方をそこで渡すので、`AppIntrospector` に分岐は足さない（[ADR-0085](../adr/0085-introspection-root-as-per-screen-closures.md)）。シナリオ側は `Scenario.makeRoot` の振り分けに1行足し、作り方は `Scenario+Xxx.swift` に置く
4. 一連の振る舞いを `HometeBehaviorTests` に足し、このドキュメントの「今ある操作」「シナリオ」の表を更新する

Introspectionに業務ロジックや画面ごとの分岐を書き足さない。CLIからDomainのStoreを直接呼んでViewModelを迂回しない。
