# Ceyrad

[English version is here](README.md)

Apple Musicで再生中の曲をDiscordのステータス（Rich Presence）に表示するmacOSメニューバーアプリ。Windows版もあります → 下記の[Windows](#windows)を参照。

- 曲名・アーティスト・アルバムアート・再生プログレスバーを「〜を再生中」として表示
- ボタン最大2個（曲/アーティスト/アルバムページ、カスタムURL、リポジトリ）
- **Apple Musicが起動していないときは何もしない**（ポーリングなし・完全イベント駆動）
- 任意で、ブラウザで再生中のYouTube Musicも表示できる。ブラウザ拡張は不要（既定はオフ。[YouTube Music（ブラウザ）](#youtube-musicブラウザ)を参照）

## 動作環境

- macOS 13以降
- Discordデスクトップアプリ

## インストール

1. [Releases](https://github.com/Narcissus-tazetta/Ceyrad/releases) から最新の `Ceyrad.app` をダウンロードし、`/Applications` に移動する
2. `Ceyrad.app` を開く
   - 野良アプリ（ad-hoc署名でApple公証なし）のため、初回起動時に「開発元を確認できません」と表示されることがある。その場合は以下のいずれかで開く
     - Finderでアプリを右クリック→「開く」
     - それでもブロックされる場合は「システム設定 > プライバシーとセキュリティ」を開き、下の方にある「"Ceyrad"は開発元を確認できないため使用がブロックされました」の表示から「このまま開く」を選択する
3. メニューバーに ♪ アイコンが表示されれば起動完了

## 使い方

1. Apple Musicで曲を再生する
2. 初回はmacOSが「Apple Musicの制御を許可しますか」と聞いてくるので **許可** する
   （通知に含まれない再生位置やアートワークの取得に使う。拒否してもアプリは動くが、表示できる情報が減る）
3. Discordを起動していれば数秒でステータスに反映される。Discordを後から起動した場合も自動で検知して接続する

## メニューバーからの設定

| 項目 | 内容 |
|---|---|
| ボタン1 / ボタン2 | 遷移先: 曲ページ / アーティストページ / アルバムページ / カスタムURL / リポジトリ / 無効。「ラベルを変更…」でボタンの表示文言（32文字まで）も変えられる |
| Set Custom URL… | リンク先「カスタムURL」で使うURL |
| Set Repository URL… | リポジトリボタンのリンク先URL |
| Status Badge | メンバーリストやDMサイドバー等の簡易バッジ「〜を再生中」に表示する内容: アプリ名 / アーティスト名 / 曲名（既定: アーティスト名） |
| When Paused | 一時停止時の挙動: 表示継続 / 即消す / 1・3・5・10分後に消す（既定: 5分後） |
| Launch at Login | ログイン時にCeyradを自動起動する（クリックでオン/オフ切り替え） |
| Detect YouTube Music (browser) | ブラウザで再生中のYouTube Musicを表示する（既定: オフ）。[YouTube Music（ブラウザ）](#youtube-musicブラウザ)を参照 |
| Language | メニュー（この設定画面）の表示言語を English / 日本語 で切り替える。Discord側に表示される文言（接続ステータスやボタンラベルなど）は対象外で常に英語のまま |
| Reconnect to Discord | Discordへの接続をやり直す |
| Check for Updates… | [Sparkle](#自動更新sparkle)で最新版を確認・インストール |

## YouTube Music（ブラウザ）

メニューの「YouTube Musicを検知（ブラウザ）」をオンにすると、ブラウザで再生中のYouTube Musicも「YouTube Musicを再生中」として表示する。ブラウザ拡張は不要。

- システム全体の「いま再生中」の情報を読む。macOS 15.4以降はシステムの`/usr/bin/perl`だけが読めるため、[mediaremote-adapter](https://github.com/ungive/mediaremote-adapter)（BSD-3-Clause）を同梱し、`perl`に読み込ませている。オンの間は`perl`が1プロセス常駐する（約6MB・CPUはほぼ0%）。オフの間は何も追加で動かない。
- 再生元が**ブラウザ**で、そのブラウザに`music.youtube.com`の**タブがあり**、**かつ**曲にアルバム名が付いているか、曲名がそのタブのタイトルと一致するときにYouTube Musicとみなす。通常のYouTube動画は表示しない。
- ブラウザのタブを読むため、そのブラウザへのオートメーション権限が必要（「システム設定 > プライバシーとセキュリティ > オートメーション」）。未許可のときはメニューに「Browser Control: Not Authorized ⚠️」と出る。
- 対応ブラウザ: Chrome・Firefox・Zen・Edge・Brave・Vivaldi・Opera（動作確認済み）。同じ仕組みで未確認: Chromium、Chrome/Edge/Brave の Beta/Dev/Canary/Nightly、Safari（Technology Preview 含む）、Arc、Opera GX、Firefox 系のうち Firefox と Zen 以外（Developer Edition・Nightly・Floorp・LibreWolf・Waterfox）。Zen などの Firefox 系は Firefox と同じくセッションファイルから読むので、「ファイルとフォルダ」で該当ブラウザの項目をオンにする。
- Firefoxはオートメーションでタブを読めないため、Firefoxが書き出すセッションの復元用ファイルから読む。macOSはこれを「他のアプリのデータへのアクセス」として扱い、最初は確認なしでブロックして通知だけ出す。「システム設定 > プライバシーとセキュリティ > ファイルとフォルダ」でCeyradの「Firefox」をオンにする。未許可のときはメニューに「Firefox Data: Not Authorized ⚠️」と出る。
- Firefoxはこのファイルを約15秒おきにしか書かないため、曲が替わってから表示されるまで最大20秒ほどかかる。プライベートウィンドウでの再生は検知できない。
- Apple MusicとYouTube Musicは同じステータスを共有する。後から再生を始めた方を表示し、再生中は一時停止より優先する。表示するソースに合わせてDiscordへの接続も切り替わるため、2つは別の名前で表示される。
- 曲ボタンは、YouTube Musicのタブが曲のページ（`/watch`）を開いているときだけそのURLになり、そうでなければ非表示。アーティスト/アルバムのボタンはYouTube Musicでは出ない。アートワークはYouTube Music自身の検索（ウェブクライアントが叩くエンドポイント。鍵は不要）で引く。新曲やYouTube Musicだけのアップロードも引ける。アーティスト名の表記は検索リクエストの言語に従うので、曲のかな・ハングル、メニューの言語、英語の順に試す。見つからないときはiTunes Search API（マシンの地域のストア+US・JP）で引き、それでも無ければ、曲のページが分かっていればその動画のサムネイルを出す。タブが曲のページを開いていないときは、この検索で見つかった曲をボタンに使う。
- Apple Musicの広告は表示しない。曲名が数字だけで、アーティストとアルバムが空の曲を広告とみなし、メニューに「広告(非表示)」と出す。この条件は広告が出たときの表示から推測したもので、実測ではない。
- `perl`が「いま再生中」を読めないとき（Appleがこの経路を塞いだ場合や、`Ceyrad.app`ではなく素の実行ファイルで起動した場合）は、メニューに理由つきで「YouTube Music: Unavailable ⚠️」と出る。

## ログイン時に自動起動（任意）

メニューバーの「ログイン時に自動起動」をクリックしてオンにする。
（「システム設定 > 一般 > ログイン項目」に `Ceyrad.app` を手動で追加しても同じ）

## よくある質問

**再生中に本アプリを起動（再起動）しても曲が反映されない**
起動時の曲情報の取得にはオートメーション権限が必要です。「システム設定 > プライバシーとセキュリティ > オートメーション」で「ミュージック」がオンになっているか確認してください。オンにできない・一覧にない場合は一度アプリを再起動すると許可ダイアログが再表示されます。権限がない間も曲の切り替え・一時停止などの通知は届くため、次の操作からは反映されます（再生位置のプログレスバーは出ません）。メニューバーに「Music Control: Not Authorized ⚠️」と出ている場合はこの状態です。

**ボタンが自分のプロフィールに表示されない**
Discordの仕様で、RPCのボタンは自分自身からは見えません。別アカウントか他の人に確認してもらってください。

**アルバムアートが出ない曲がある**
アートワークとリンクはiTunes Search API（Apple Musicカタログ）で解決しています。ローカル取り込み曲やカタログに存在しない曲はアートなし・カタログ由来のボタン（曲/アーティスト/アルバム）は非表示になります。feat.表記や「- Single」などの表記揺れは吸収しますが、macOSの「言語と地域」の地域とApple Musicのストアフロント（国）が違う場合も、その国のカタログに曲がなく解決できないことがあります。

**Discordを後から起動した**
自動で検知して接続します（プレイヤーが再生中なら数秒でステータスが出ます）。出ない場合はメニューの「Reconnect to Discord」。

## Windows

[`windows/`](windows/README.md) にWindows向けのRust移植版があります。考え方は同じ（通知領域のアイコンからDiscordのRich Presenceを駆動）で、Apple Musicの通知の代わりにSMTCから再生中の曲を読み取ります。単体`ceyrad.exe`（またはインストーラ）として、macOS版と同じ[Releases](https://github.com/Narcissus-tazetta/Ceyrad/releases)に添付されます。アートワークと曲/アーティスト/アルバムのボタンは、macOS版と同じiTunes Search APIから解決します。機能一覧・ビルド方法・現状は[windows/README.md](windows/README.md)を参照してください。

## パフォーマンス

Ceyradは完全イベント駆動（ポーリングなし）のため、何も起きていない間はほぼゼロコストで待機する。

**macOS**

| | アイドル時（Apple Music未再生） | 再生中 |
|---|---|---|
| CPU | 0%前後 | 0%前後 |
| メモリフットプリント | 約29MB | 約20〜29MB |
| スレッド数 | 3 | 3 |

Apple Silicon（macOS 26.6）上で、CPUとスレッド数は`top -pid <pid>`、メモリは`footprint <pid>`の`phys_footprint`（アクティビティモニタが表示するのと同じ値）で計測。再生中でも常駐コストは増えない — 新規スレッドは立ち上がらず、フットプリントもアイドル時と同じ範囲に収まる。

**Windows**

| | アイドル時（曲間） | 再生中（Apple Music for Windows） |
|---|---|---|
| CPU | 0%前後 | 0%前後 |
| Working Set | 約28.9MB | 約29.2MB |
| Private Memory | 約4.8MB | 約5.0MB |
| スレッド数 | 6 | 11 |

`ceyrad.exe`を`Get-Counter`（1秒間隔サンプリング）で計測。プレイヤー検知後はSMTC/カタログ処理のためスレッド数が増えるが、CPUはこのサンプリング粒度では0%に張り付く — [windows/README.md](windows/README.md#what-this-costs-while-it-sits-there)にある通り、280msごとの`TimelinePropertiesChanged`処理も1秒粒度では検出限界以下のため。

---

## 開発

ここから先はソースからビルドする人・コントリビュートする人向け。

設計の詳細は [DESIGN.md](DESIGN.md) を参照。

### ビルド

アプリバンドルのビルドには、Icon Composer形式のアイコンを扱えるXcode 26以降が必要。`sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`でXcodeを選択する。実行ファイル単体のビルドはXcode Command Line Tools（Swift 5.9+）で行える。

```sh
./make-app.sh
mv Ceyrad.app /Applications/
```

`.app` にするとオートメーション権限がアプリ自体に紐づき（ターミナル起動時の権限問題が起きない）、システム設定の「ログイン項目」にも登録できる。

素の実行ファイルだけ欲しい場合は `swift build -c release`（`.build/release/Ceyrad`）。ログイン時の自動起動をLaunchAgentで行う場合は以下のようなplistを `~/Library/LaunchAgents/local.ceyrad.plist` に作成する。

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>local.ceyrad</string>
	<key>ProgramArguments</key>
	<array>
		<string>/path/to/.build/release/Ceyrad</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<false/>
</dict>
</plist>
```

```sh
launchctl load ~/Library/LaunchAgents/local.ceyrad.plist
```

### Discord Application ID

Discordに接続するためのApplication IDはこのアプリ専用のものを [Sources/Ceyrad/SettingsStore.swift](Sources/Ceyrad/SettingsStore.swift) に固定で埋め込んである（Apple Musicは`SettingsStore.discordClientId`、YouTube Musicは`SettingsStore.youtubeMusicClientId`）。「〜を再生中」の名前はApplication名で決まる（名前 **Apple Music** と **YouTube Music**）。フォークして自分用に使う場合は、[Discord Developer Portal](https://discord.com/developers/applications) でその名前のApplicationを作り、そのApplication IDに書き換える。

### テスト

```sh
swift test
```

ActivityBuilderのペイロード生成、iTunes検索のマッチング、Apple Eventの返信の読み取りなど、純粋なロジックを`Tests/CeyradTests`でカバーしている。

### Lint

```sh
./scripts/lint.sh          # swift-format lint + swiftlint
./scripts/lint.sh --fix    # swift-format format -i + swiftlint --fix
```

[SwiftLint](https://github.com/realm/SwiftLint)（`.swiftlint.yml`）と[swift-format](https://github.com/swiftlang/swift-format)（`.swift-format`、Swiftツールチェーン同梱の`swift format`コマンドを使用）で構成。PR・pushのたびに [`ci.yml`](.github/workflows/ci.yml) がlint・テスト・ビルドを実行する。

### 自動更新（Sparkle）

[Sparkle](https://sparkle-project.org/)でアプリ内から更新を確認できる（メニューの「Check for Updates…」、または`SUEnableAutomaticChecks`により1日1回のバックグラウンドチェック）。

- 更新情報は [`appcast.xml`](appcast.xml) から取得する（`main`ブランチをraw.githubusercontent.com経由で参照）
- 配布物自体はEdDSA署名で検証する（コード署名はad-hocのため、こちらが実質的な改ざん検知の要）

#### メンテナ向け: 署名鍵のセットアップ（初回のみ）

新しいバージョンをリリースするたびに`appcast.xml`へ自動反映させるには、EdDSA署名鍵をGitHub Actionsのシークレットに登録する必要がある。

1. Sparkleのリリース（[Sparkle-*.tar.xz](https://github.com/sparkle-project/Sparkle/releases)、または`swift package resolve`後の`.build/artifacts/sparkle/Sparkle/bin/`）にある`generate_keys`を実行する

   ```sh
   ./generate_keys
   ```

   鍵はmacOSキーチェーンに保存され、公開鍵が表示される。**この公開鍵は既に`Support/Info.plist`の`SUPublicEDKey`に設定済み**（このセットアップを行った時点のもの）。もし鍵を作り直した場合はここを更新すること。

2. 秘密鍵をエクスポートする（ファイルの中身は絶対にコミットしない）

   ```sh
   ./generate_keys -x /tmp/sparkle_private_key.txt
   ```

3. GitHubリポジトリの **Settings > Secrets and variables > Actions** で `SPARKLE_PRIVATE_KEY` という名前のシークレットを作り、上記ファイルの中身を貼り付ける。登録が終わったら `/tmp/sparkle_private_key.txt` は削除する。

シークレット未設定の場合、リリースワークフローは通常通りzip/dmgを公開するだけで、`appcast.xml`の更新はスキップされる（アプリは起動するが自動更新は機能しない）。

### リリース

`v*.*.*` 形式のタグをpushすると、GitHub Actions（`.github/workflows/release.yml`）が自動でビルドし、`Ceyrad.app` をzipにしてGitHub Releaseへ添付する。

```sh
git tag v1.0.0
git push origin v1.0.0
```

配布されるzipはad-hoc署名（Apple Developer証明書での署名・notarizeなし）のため、ダウンロードして初回起動する際はGatekeeperに「開発元を確認できません」と表示される。その場合はFinderでアプリを右クリック→「開く」から起動するか、`xattr -cr Ceyrad.app` でquarantine属性を外す。

タグを打つと`Support/Info.plist`の`CFBundleShortVersionString`/`CFBundleVersion`がタグのバージョン（例: `v1.2.0` → `1.2.0`）に自動で書き換えられてからビルドされる。`SUPublicEDKey`が設定済みで`SPARKLE_PRIVATE_KEY`シークレットが登録されていれば、更新用zipの署名と[appcast.xml](#自動更新sparkle)への追記・pushも同じワークフローで行われる。

## ライセンス

[MIT](LICENSE)
