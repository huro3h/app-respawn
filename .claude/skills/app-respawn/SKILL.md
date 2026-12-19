---
name: app-respawn
description: 外部モニターを外した時に、プリセット指定した macOS の GUI アプリを graceful quit する個人ツール app-respawn の使い方・設定・launchd 常駐。「モニターを外すとウィンドウが散る/重なる」「アプリを一括終了したい」「バーチャルデスクトップ(Space)」「ディスプレイ切断で自動実行」の話題、force_quit やプリセットの編集、および macOS の Apple Event(自動化)権限・launchd 常駐・CoreGraphics でのディスプレイ判定を扱う時に参照。
---

# `app-respawn` — プリセットのアプリを graceful quit（既定は終了のみ）

実体: `~/projects/app-respawn/`（本体・設定・plist テンプレート・`setup` を同階層に置いた自己完結ディレクトリ）

> [!IMPORTANT]
> LaunchAgent は `--max-spaces 3` を渡す形で稼働し、起動時ログの許可3行はすべて OK になる構成。
>
> `--watch` からの発火で削減まで通ることを、実際に外部モニターを抜いて確認済み。
> 13枚 → 3枚が 12 秒で完了する。うち先頭の約5秒は plist が UI に追いつくのを待つ時間で、
> 削除10回は約6秒。
>
> **この機能は手動実行では検証できない。** `--max-spaces` まわりの不具合は
> 「launchd 配下」「外部モニターを外した直後」という本番条件でしか出ず、
> ターミナルから `--max-spaces` を直接叩く検証はすべて通ってしまう。
> 詳細は max-spaces.md の「操作スペースの削減」と、下の「ハマりどころ」に集約してある。
>
> 検討したが**採用しなかった**代替案: AeroSpace（ネイティブ Space を使わないため散乱自体が
> 起きないが、タイル型で作業様式が変わる。フローティング主体の運用は既知の弱点）、
> yabai（SIP の部分無効化と macOS 更新ごとの `--load-sa` 再実行が必要）。

外部モニターを外すと、そこに置いていたウィンドウが1画面に大量に重なったり、別の Space に
散らばって毎回探すことになる。macOS の Space（バーチャルデスクトップ）はプライベートAPI
（`SkyLight.framework`）＋ Dock への注入（SIP 部分無効化）でしか操作できず、SIP を切る前提の
ツールは採れない（SIP は有効なままにする方針）。そこで**ウィンドウを追いかけるのをやめて、対象アプリを
きれいに終了する**アプローチを取る。既定は**終了だけ**で、開き直しは手作業。
`--relaunch` を付けたときだけ、いまアクティブな画面/Space で自動的に起動し直す。

## 読み方

この SKILL.md には、どの作業でも要ることだけを書いている。詳しいことは `references/` に分けてあるので、**触る場所に合うファイルだけを読む**。

| 読むとき | 読むファイル |
|---|---|
| `--max-spaces` を触るときに読む | `references/max-spaces.md` |
| `--log-window` を触るときに読む | `references/log-window.md` |
| 対話設定の画面(`--config`)を触るときに読む | `references/config-tui.md` |

`references/` に書き足すときも、コードを読めばわかる値(色・大きさ・並び)は書かず、理由・ハマりどころ・採らなかった案を書く。SKILL.md は 20KB を超えないようにする。

## セットアップ

`setup` が LaunchAgent の生成と PATH へのリンク作成をまとめて行う。既定はドライラン。

```bash
~/projects/app-respawn/setup            # 生成先/リンク先の確認
~/projects/app-respawn/setup --apply    # 実行
```

リンク先は `/opt/homebrew/bin` → `/usr/local/bin` → `~/bin` の順に、**PATH に入っていて
書き込めるものを1つ**選ぶ（`setup` の `LINK_CANDIDATES`）。PATH を総当たりしないのは、
rbenv/pyenv の shims や conda の bin が書き込み可能なまま先頭に来ており、そこへ置くと
rehash や環境切り替えで消えるため。同名のファイルが既にある場合は**上書きせず警告だけ**出す。

> [!NOTE]
> Homebrew の prefix に置くので `brew doctor` が "Unbrewed symlinks" として警告する。実害はない。
> 気になるなら `--no-link` を付けてリンクを作らず、フルパスで実行する。

設置後は常駐を入れ直して、起動時ログの許可3行を見る。ここが揃っていれば設置は完了。

```bash
launchctl kickstart -k gui/$(id -u)/local.app-respawn && tail -4 ~/Library/Logs/app-respawn.log
```

```
watch 開始: ディスプレイ 2枚(外部 1枚) preset=default interval=3.0s settle=5.0s
自動化(Apple Event)の許可: OK
対象アプリへの Apple Event 許可: OK (起動中 9件を確認)
アクセシビリティ(UI スクリプティング)の許可: OK
```

必要な許可は2種類で、**アクセシビリティは `--max-spaces` を使う時だけ**要る（無くても終了処理は
動き、削減だけがスキップされる）。ダウンロードで持ち込んだ場合は `com.apple.quarantine` も外す。
それぞれ max-spaces.md の「操作スペースの削減」、log-window.md の「実行中のログをターミナルに出す」の節を参照。

## 使い方

```bash
app-respawn --list                      # 起動中の GUI アプリと bundle id を確認
app-respawn                             # ドライラン(対象の確認だけ)
app-respawn --apply                     # 終了のみ実行(確認プロンプトあり)
app-respawn --apply --relaunch          # 終了して現在の画面で開き直す
app-respawn --preset all --apply        # 別プリセット
app-respawn --config                    # 対話的にプリセットを編集(絞り込み UI)
app-respawn --init                      # いま起動中のアプリから設定を生成(表示のみ)
app-respawn --init --apply              # 設定ファイルに書き込み
```

その他: `--stagger SEC`(再起動間隔, 既定0.8) / `--timeout SEC`(終了待ち, 既定20) /
`--term-fallback` / `--require-single-display`(ディスプレイが1枚のときだけ動く)

exit: 0=全て終了できた / 1=ドライラン or 残存・失敗あり / 2=エラー

## 設定ファイル `app-respawn.json`

`presets` にプリセット名 → bundle id の配列。並び順は終了/起動の順序で、
`--relaunch` 時は**先頭のアプリが最後に前面へ戻る**。既定のプリセット名は `default`。
環境変数 `APP_RESPAWN_CONFIG` でパスを上書き可能。

> [!IMPORTANT]
> `app-respawn.json` は**手元のアプリ構成そのもの**なので `.gitignore` 済み。
> リポジトリに入るのは雛形の `app-respawn.example.json` だけ。
> 設定の書式を変えたときは雛形も直すこと（`--init` の生成結果とズレる）。
> 実際のプリセット内容をこの skill や README に転記しないこと（public リポジトリのため）。

clone 直後は `--init --apply`（起動中のアプリから生成）か、雛形のコピーで用意する:

```bash
cp app-respawn.example.json app-respawn.json
```

パスは**スクリプトの実体位置から相対で解決**している（設置場所を直書きしていない）ので、
ディレクトリごとどこへ移動しても動く。PATH に置く `app-respawn` はシンボリックリンクなので、
`File.realpath(__FILE__)` を挟んでからルートを求める。これを忘れると設定ファイルを見失う。

## リリース

方式はワークスペース共通（Keep a Changelog + SemVer、`CHANGELOG.md` の `[Unreleased]`、
**注釈付きタグ・`v` なしの数字のみ**）。手順は `projects-workspace` skill の **ルール4** を見ること。

このプロジェクト固有の点:

- Chrome 拡張の `manifest.json` にあたるものが無いので、**バージョンは `app-respawn` 冒頭の
  `VERSION` 定数**が持つ（`--version` で表示）。リリース時は定数・CHANGELOG・タグの3つを揃える
- CHANGELOG の **1.0.0 はブートストラップリリース**で、全機能を「初回リリース」の1エントリに
  まとめてある。`[x.y.z]: <url>` の比較リンク定義は置いていない

## 安全装置

- **自ターミナルの自動除外**: 親プロセスを遡って実行元アプリ（iTerm2 等）を特定し対象から外す。
  これを終了すると待機中にスクリプトごと殺され、後続処理に到達できないため
- **OS コンポーネントの除外**: Dock / SystemUIServer / ControlCenter / loginwindow は
  プリセットに書いても quit しない（`DENY_BUNDLE_IDS`）。メニューバーや Space の操作系が壊れるため。
  Finder は終了してもデータを失わず再起動も速いので除外しない
- **既定では強制終了しない**: `quit`（Apple Event）のみ。`--timeout` 内に終了しないアプリは
  保存ダイアログが出ている可能性があるものとして「要対応」に出し、**開き直しもしない**
- 既定ドライラン。`--apply` + 確認プロンプト（`--yes` で省略）

## `force_quit` — 未保存でも構わず閉じるアプリ

> [!NOTE]
> `force_quit` は**プリセットに対する修飾**であって、終了対象のリストではない。
> ここに書いただけでは何も起きず、`presets` 側にも入っていて初めて効く。

保存確認ダイアログで止まりやすく、かつ「止められるくらいなら破棄したい」アプリを bundle id で
指定する（Office 系・Preview・JetBrains IDE などが典型）。段階的に上げる:

1. **`quit saving no`**（Apple Event）— 保存ダイアログを出さずに破棄して**正常終了**する。
   Excel / Word / Numbers は `CocoaStandard.sdef` を include、Preview は独自 sdef を持たない
   （＝Cocoa 標準 Suite のみ）ため、いずれも `saving` パラメータに対応している
2. それでも残る場合 **SIGTERM** → 3秒待つ
3. まだ残る場合 **SIGKILL**

いきなり kill しないのは、**Office 系を強制 kill すると次回起動時に「ドキュメントの回復」
ダイアログが出て**、ウィンドウを畳み直す目的が台無しになるため。

ただし quit が **`-128`（終了確認ダイアログでキャンセルされた）** を返した場合は、待っても
状況が変わらないので `--timeout` を待たずに即 2. へ進む。RubyMine のように
*Confirm before exiting the IDE* が有効なアプリがこれに該当する。実測:

```
quit を拒否されました: rubymine (... ユーザによってキャンセルされました。 (-128))
終了を拒否されたまま動かないため、タイムアウトを待たずに強制終了へ移ります
強制終了に切り替えます(force_quit 指定)...
  SIGTERM: rubymine (pid 95424)
→ exit 0 / 所要 5秒（SIGKILL までは不要だった）
```

JetBrains IDE は sdef を持たないので `saving no` は効かず、確実に SIGTERM 経路になる。
JVM のシャットダウンフックが走るため状態は保存される（SIGKILL まで上がると保存されない）。

## 外部モニター切断時の自動実行（launchd）

`--watch` で常駐し、**外部ディスプレイが全て外れて内蔵のみになった瞬間**に本体を自動実行する。
plist は `--relaunch` を渡していないので、**自動実行も「終了のみ」**。開き直しは自分で行う。

| 項目 | 値 |
|---|---|
| Label | `local.app-respawn` |
| plist テンプレート | `local.app-respawn.plist.template` |
| 生成先 | `~/Library/LaunchAgents/local.app-respawn.plist` |
| ログ | `~/Library/Logs/app-respawn.log` |
| 監視間隔 | 3秒（`--interval`）/ 検出後の待ち 5秒（`--settle`）/ 連続実行抑止 60秒（`--cooldown`） |

plist は **`setup` がテンプレートから生成する**。launcher・ruby(rbenv の shim)・スクリプトの絶対パスを
埋める必要があり、静的ファイルでは別マシンへ持ち運べないため。shim は rbenv 本体を絶対パスで呼ぶので、
launchd の痩せた PATH でも global のバージョンに解決できる(`launchctl submit` で確認済み)。

```bash
# 停止して削除(PATH のリンクも消える)
~/projects/app-respawn/setup --uninstall --apply

# 状態確認 / ログ追尾
launchctl print gui/$(id -u)/local.app-respawn | grep -E 'state|pid'
tail -f ~/Library/Logs/app-respawn.log

# 設定変更後の再起動
launchctl kickstart -k gui/$(id -u)/local.app-respawn
```

プリセットの中身を変えるだけなら再起動不要（発火のたびに設定を読み直す）。ただし
**新しく追加したアプリへの Apple Event 許可の事前取得は常駐の起動時にしか行わない**ので、
アプリを足したら一度 `kickstart -k` しておくと、実際に外した時に許可ダイアログで詰まらない。

**検出方法**: `CGGetOnlineDisplayList` / `CGDisplayIsBuiltin` を Fiddle（標準ライブラリ）で直接呼ぶ。
`system_profiler` は遅く、System Events（Apple Event）は数秒ごとに投げたくない上に自動化の許可が要る。
CoreGraphics なら**許可不要・1回あたり1ms未満**で、しかも内蔵/外部を区別できるので
「枚数が1になった」ではなく「**外部が0になった**」を正確に判定できる。

## ハマりどころ（同種のツールを作る時に必ず効く）

> [!IMPORTANT]
> **手動実行では再現しない不具合が繰り返し出る。** このツールの本番は「launchd 配下」かつ
> 「外部モニターを外した直後」で、ターミナルからの手動実行はそのどちらも満たさない。
> 該当するのは `LANG` が渡らない件、Apple Event の許可主体、アクセシビリティの責任プロセス、
> 切断直後の UI と plist のずれ、plist の書き出し遅延で、**いずれも手動実行では通ってしまう**。
> 検証は `launchctl submit` などで launchd 相当の文脈を作るか、実際にモニターを抜いて行うこと。
> `--watch` の起動時チェックがログに残す3行は、この文脈でしか分からない情報を先出しするためにある。

> [!IMPORTANT]
> **`CGGetActiveDisplayList` ではなく `CGGetOnlineDisplayList` を使うこと。**
> active は「いま描画可能」なので、**モニターがスリープしただけで一覧から外れる**。
> これで判定すると省電力で画面が消えた瞬間に「全部引き抜かれた」と誤認して暴発する。
> online は接続されていればスリープ中・ミラー中でも残るので、「物理的に外れたか」を正しく表す。

> [!IMPORTANT]
> **Apple Event の許可は (呼び出し元, 対象アプリ) の組ごと**に必要。ターミナルから手で実行したときの
> 許可は iTerm2 に対して付くので、launchd 配下の ruby には引き継がれない。そのため `--watch` は
> **起動時に対象アプリへ無害なイベントを1回ずつ投げて許可状態を確定させる**（未起動アプリは
> tell すると起動してしまうので対象外）。結果はログに出る:
> ```
> 自動化(Apple Event)の許可: OK
> 対象アプリへの Apple Event 許可: OK (起動中 9件を確認)
> ```
> ここが NG のまま放置すると、実際にモニターを外した瞬間に許可ダイアログが並んで終了に失敗する。

> [!CAUTION]
> **launchd 配下は `LANG` が渡らない。** 何も対策しないと Ruby の `Encoding.default_external` が
> `US-ASCII` になり、osascript が返す日本語のエラー文（例: `-609 接続は無効です`）を掴んだ瞬間に
> `String#strip` すら `Encoding::CompatibilityError` で落ち、「全アプリに quit は送ったが、
> 待機もせず異常終了」になる。対策は二重に入れてある:
> 1. スクリプト冒頭で `Encoding.default_external = Encoding::UTF_8`、外部コマンド出力は
>    すべて `utf8()`（`force_encoding` + `scrub`）を通す
> 2. plist の `EnvironmentVariables` に `LANG=ja_JP.UTF-8`
>
> 動作確認は `env -u LANG -u LC_ALL -u LC_CTYPE app-respawn ...` で launchd 相当を再現できる。
> ターミナルから普通に実行しても `LANG` があるため、この不具合は絶対に再現しない。

> [!CAUTION]
> **終了待ちの生存確認に System Events を使ってはいけない。** 一覧を
> `repeat with p in (every application process ...)` で舐めている最中にアプリが終了すると、
> `item N を取り出せません (-1719)` で落ちる。終了処理中は毎回この状況なので高確率で踏む。
> 生存確認は `Process.kill(0, pid)`（シグナル0＝権限チェックのみ、プロセスには何もしない）で行う。
> Apple Event の往復も無くなるので速い。一覧取得側も1件ずつ `try` で囲み、3回までリトライする。

> [!NOTE]
> Chrome は「前回開いていたタブを復元」設定でないと、終了でタブが失われる（`Cmd+Shift+T` か
> 「履歴 > 最近閉じたタブ」で手動復元は可能）。また RubyMine / iTerm2 のように**ウィンドウ位置を
> 自前で復元する**アプリは、外部モニター時代の座標を覚えていて期待した位置に来ないことがある。
