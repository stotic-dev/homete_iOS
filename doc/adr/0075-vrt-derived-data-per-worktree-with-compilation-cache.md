## タイトル: ローカルVRTのDerivedDataをworktreeごとに分け、Compilation Cacheでworktree間のビルドを共有する

* **承認済**
* 意思決定者: stotic-dev
* 日付: 2026-12-05
* 関連: [ADR-0047](0047-vrt-dedicated-xcode-project.md)、[ADR-0048](0048-verify-only-affected-modules.md)、Issue #562

## 文脈、背景や問題点の説明

ローカルVRT（`make snapshot-affected`、`scripts/run-affected-snapshots.sh`）のDerivedDataは`~/Library/Developer/Xcode/DerivedData/hometeVRT-affected`に固定されていて、
どのworktreeから流しても同じ場所を使っていた。エージェントが複数のworktreeで並行して作業し、それぞれでVRTを流すと、互いのビルド成果物を消し合って
作り直しになり（`Removed stale file …`が大量に出る）、片方のVRTがもう片方のブランチでビルドした成果物でテストして結果が当てにならなくなった。

## 決定事項

* DerivedDataをworktreeごとに分ける
  * パスは`scripts/vrt-derived-data-path.sh`が出す`hometeVRT-affected-<worktreeのディレクトリ名>-<ルートの絶対パスのハッシュ8桁>`。ディレクトリ名だけだと別の場所にある同名のworktreeと衝突するのでハッシュも付ける
  * DerivedDataの中に、どのworktreeのものかを書いた`.worktree-path`を置く（掃除に使う）
* 分けたぶん新しいworktreeでは毎回クリーンビルドになるので、Xcode 26からのCompilation Cache（入力の中身をキーにするキャッシュ）で補う
  * `COMPILATION_CACHE_ENABLE_CACHING=YES`。保存先`COMPILATION_CACHE_CAS_PATH`は、DerivedDataを分けても全worktreeで同じ場所になるよう`~/Library/Developer/Xcode/DerivedData/CompilationCache.noindex`を明示する
  * キャッシュのキーには絶対パスが入るので、Prefix Mappingで仮想パスに置き換える。`SWIFT_/CLANG_ENABLE_PREFIX_MAPPING`・`SWIFT_/CLANG_ENABLE_PROJECT_PREFIX_MAPPING`に加え、
    SwiftPMのターゲットはカレントディレクトリが`PROJECT_DIR`の外にあって置き換わらないので、`SWIFT_/CLANG_OTHER_PREFIX_MAPPINGS`でworktreeのルートを`/^workspace`、DerivedDataを`/^dd`に置き換える
  * 設定はxcodeprojに書かず、スクリプトからxcodebuildのコマンドラインで渡す。ローカルVRTにだけ効かせ、Xcode CloudのVRT（DerivedDataは毎回まっさら）を変えないため
* 古いDerivedDataは`wt remove`の`pre-remove`フック（`.config/wt.toml`）でworktreeと一緒に消す。フックを通さずに消した分は`make clean-vrt-derived-data`（`.worktree-path`のworktreeが無いものを消す）で掃除する
  * `wt`はフックを、コマンドを実行したworktreeの`.config/wt.toml`から読む。この設定を持たないブランチのworktree（例えばmainに取り込まれる前のメインのチェックアウト）から`wt remove`すると、フックは走らない。その分も`make clean-vrt-derived-data`で拾う
  * `wt`のプロジェクトのフックは、初めて走るときに承認が要る（`wt config approvals`）。承認しなければフックは走らず、その分も`make clean-vrt-derived-data`で拾う
  * これまで共有していた`~/Library/Developer/Xcode/DerivedData/hometeVRT-affected`（サフィックスなし）は、移行の時点で別のworktreeが使っているかもしれないので自動では消さない。移行後、各自が手で消す
  * Compilation Cacheは共有しているので消さない。大きさはXcodeの既定の上限（`COMPILATION_CACHE_LIMIT_*`）に任せる

## 考慮した選択肢

* **DerivedDataを共有したまま、ロックで同時実行させない**: 衝突は防げるが待ち時間が出る。mtimeで判定する差分ビルドはworktreeが変わると効きにくく、共有しても速くなる分は小さい
* **DerivedDataを分けるだけ**: 衝突はなくなるが、worktreeごとの初回が毎回クリーンビルドになる
* **Compilation Cacheをxcodeprojのビルド設定に書く**: Xcodeから開いたビルドにも効くが、Xcode CloudのVRTの挙動まで変わる。worktreeのルートの絶対パスはプロジェクトに書けず、`OTHER_PREFIX_MAPPINGS`はどのみちコマンドラインで渡す必要がある

## 決定結果

Xcode 27.1・`hometeVRT.xcodeproj`の`build-for-testing`で計測した（ヒット率はコンパイルのタスク単位。`COMPILATION_CACHE_ENABLE_DIAGNOSTIC_REMARKS=YES`で出る`Cache hit/miss`・`replay cache hit/miss`を数えた）。

| 条件 | 時間 | ヒット |
|---|---|---|
| 導入前（新しいworktreeでクリーンビルド） | 84秒 | – |
| 導入後・キャッシュが空の状態で1つ目のworktree | 103秒 | 0/461 |
| 導入後・2つ目のworktree | 28秒 | 459/461（99%） |

* 参考にした記事（Xcode 27.0）ではマクロを使うターゲットのキャッシュが当たらなかったが、Xcode 27.1では`@Observable`・`#Preview`を使うLocalPackage・UIPackageのターゲットも全部当たった。
  当たらなかった2件は、Prefireが生成する`PreviewTests.generated.swift`（中身がworktreeごとに違う）
* キャッシュから復元したビルドで全プレビュー（400件）のVRTを流し、キャッシュなしのビルドと同じ結果になることを確かめた

### 決定にあたり考慮したメリット

* 複数のworktreeで同時にVRTを流しても、成果物を消し合わず、他のブランチの成果物でテストすることもない
* 2つ目以降のworktreeの初回ビルドが、導入前のクリーンビルドの3分の1ほどになる

### 決定にあたり考慮したデメリット

* キャッシュが空の状態での最初のビルドは、キャッシュへの書き込みのぶん2割ほど遅くなる
* worktreeの数だけDerivedData（1つで1.5GBほど）と、共有のキャッシュ（1回のビルドで500MBほど）がディスクを使う
* SwiftPMの依存のclone（DerivedDataの`SourcePackages`）もworktreeごとに取り直す。SwiftPMのキャッシュ（`~/Library/Caches/org.swift.swiftpm`）から取るのでネットワークにはほぼ出ないが、新しいworktreeの初回はその分の時間がかかる
* 空のキャッシュに2つのworktreeから同時に書き込むと、同じキーに違う出力を書こうとして`failed to update cache: cache poisoned`が出る（SwiftCompileの出力が完全には決定的でないため）。
  ビルドは失敗せず、キャッシュは先に書かれた出力を残す。その後のビルドは全部当たり、VRTの結果もキャッシュなしと同じだった
* Xcodeが変わるとヒット率も変わりうる。Xcodeを上げたら計り直す

## 参考

* https://zenn.dev/sryu/articles/worktree-compilation-cache（worktree間でCompilation Cacheを当てる設定と計測。Xcode 27.0）
* swiftlang/swift-build PR #1836（マクロを使うターゲットのキャッシュ）
