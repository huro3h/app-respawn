# 実行中のログをターミナルに出す(`--log-window`)

`--log-window` を触るときに読む。

## 実行中のログをターミナルに出す（`--log-window`）

発火した瞬間に Terminal.app が開いてログが流れ、完了 1 秒後に自動で閉じる。普段は何も出ない。
plist に `--log-window` を渡してあるので自動実行時は既定で有効。

- ウィンドウ本体: `app-respawn-log.command`
- 追尾するファイル: `~/Library/Logs/app-respawn-current.log`（**その回専用**。毎回切り詰める）
- 起動判定マーカー: `~/Library/Logs/app-respawn-quit-terminal`

> [!CAUTION]
> **`com.apple.quarantine` が付いているとウィンドウが開かない。** `open` 経由で `.command` を
> 起動するので Gatekeeper の検査対象になり、「開いていません／検証できませんでした」の
> ダイアログで止まる。本体は `ruby app-respawn` として直接動くため同じ属性があっても素通りし、
> **ログウィンドウだけが出ない**という分かりにくい壊れ方をする。
> `xattr -d com.apple.quarantine app-respawn app-respawn-log.command` のようにファイルを名指しして外す。
> ディレクトリごと `-dr` で外すと read-only の `.git/objects` で `Permission denied` が大量に出て、
> 肝心のファイルが外れたのか分からなくなる。
>
> 属性は Slack や zip で受け取った場合のほか、**Sourcetree が clone したファイル、および pull して
> 更新されたファイルにも付く**（コマンドラインの `git clone` / `git pull` では付かない）。
>
> 発火時に `LOG_WINDOW` と `SELF` を `xattr -p com.apple.quarantine` で確かめ、付いていれば
> ログ窓は `open` せず、外し方だけを表示する使い捨ての `.command`（`QUARANTINE_NOTICE`、
> `~/Library/Logs/app-respawn-quarantine.command`）をその場で書いて開く（#2）。`.command` 側は
> Gatekeeper に止められて1行も動かないので、説明は ruby 側で出すしかない。launchd 配下の ruby が
> 書いたファイルには隔離属性が付かないので、この窓は止められない。同じ内容を常駐ログにも出す。
> 説明の窓はその回では閉じず、Terminal も終わらせない（マーカーを置かない）。属性を外した後の
> 通常の回で、ログ窓が閉じるときに**タイトル（`QUARANTINE_TITLE` = "app-respawn 隔離属性"）で見つけて**一緒に閉じる。
>
> **窓を tty で見分けてはいけない。** シェルが終わった窓は、その後に別の窓へ使い回された tty 名を
> 返し続ける。実測で、案内の窓・ログ窓・無関係の窓がすべて `/dev/ttys007` を返した。
> そのためログ窓も自分のタイトル（"app-respawn 実行ログ"）と tty の両方で自分を特定している。
> また `contents of tab` は AppleScript 組み込みの `contents of`（参照の中身）と衝突して
> `-1700` になり、閉じるスクリプト全体が失敗する。タブの文字を読みたいときは `history` を使う。
>
> **この回はアプリの終了処理を行わない。** `open` は Terminal の起動を待たずに戻るので、続けると
> 説明の窓が立ち上がる裏で Mission Control が開閉し、ログも見られない中途半端な回になる。
> 属性を外して抜き差しし直せば動くよう、`last_run` は更新しない（cooldown にも数えない）。
>
> なお `File.executable?(LOG_WINDOW)` のガードがあるので、ファイル自体が無い場合は
> **黙ってスキップ**される。ログにも何も出ないので、開かない時はまずファイルの有無を見る。

ウィンドウを閉じた後、**Terminal.app 本体も終了させる**。ただし元から Terminal を使っていた場合に
巻き込まないよう、`pgrep -x Terminal` で**未起動だった回だけ**マーカーを置き、その回に限って quit する。
さらに quit 直前に「他に可視ウィンドウが残っていない」ことも確認する（二重の歯止め）。

| 状況 | ウィンドウ | Terminal.app |
|---|---|---|
| Terminal 未起動から開いた | 閉じる | **終了する** |
| 既に Terminal を使っていた | 自分の窓だけ閉じる | 残す |
| プリセットに Terminal が入っている | 閉じる | **他の窓があっても終了する**（マーカーの中身が `preset`） |

> [!CAUTION]
> **プリセットに Terminal があっても、子プロセスに Terminal を quit させてはいけない。** ログ窓の bash が
> 動いているので「このウインドウで実行中のプロセスを終了しますか?」で止まり、終了待ちのまま進まなくなる
> （issue #1）。自ターミナルの除外は親プロセスを遡る方式なので、launchd 起動ではログ窓の Terminal を検出できない。
> そこで `--log-window` の回は子へ `--keep com.apple.Terminal` を渡して外し、ログ窓が閉じたあとに
> `app-respawn-log.command` 側で quit する。なお判定に使うプリセットは**常駐の起動時に読んだもの**なので、
> プリセットへ Terminal を足したら `kickstart -k` すること（しないと Terminal は残ったままになる）。

**共有ログを `tail -n 0` で追ってはいけない。** Terminal のコールドスタートは実測で約8秒かかり、
その間に本体が走り終わると、貼り付いた時には何も流れてこない。
その回専用ファイルを毎回作り直し、`tail -n +1` で**先頭から**読めば起動の遅れに影響されない。
本体の出力も `Open3.capture2e`（完了後にまとめて）ではなく `popen2e` で**逐次**流している。

> [!IMPORTANT]
> ウィンドウを閉じる `osascript` は、**自分のシェルが生きているうちに投げても効かない**。
> Terminal が「このウィンドウで実行中のプロセスを終了しますか?」を出して閉じずに止まる
> （エラーも返さないので気付きにくい）。`nohup bash -c "sleep 1; osascript ..." &` で
> バックグラウンドへ逃がし、先に `exit` してシェルを終わらせてから閉じさせること。

> [!NOTE]
> tail はプロセス置換 `< <(tail ...)` にすると pid が取れず、ウィンドウを閉じても残り続けて
> 実行のたびに1個ずつ溜まる。FIFO 経由にして pid を握り `trap ... EXIT HUP INT TERM` で始末する。
> `/bin/bash` は 3.2 なので `coproc` は使えない。
>
> 検証時の注意: Terminal の `count windows` は**閉じた後も 1 を返す**ことがある（幽霊オブジェクト）。
> 実際の有無は `count of (every window whose visible is true)` か System Events 側で見る。
