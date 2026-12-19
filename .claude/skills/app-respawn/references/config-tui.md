# 対話設定 `--config`

対話設定の画面(`--config`)を触るときに読む。

## 対話設定 `--config`

インストール済みアプリを絞り込みながら選ぶ fzf 風 TUI。bundle id を手で調べなくて済む。
保存すると `presets[--preset で指定した名前]` と `force_quit` を書き換える。
**他のプリセット・設定にあるがインストールされていない bundle id は保持する**
（未検出のものは一覧の先頭に `(アプリ未検出)` として出し、黙って消さない）。

**アプリの列挙**: `APP_DIRS`（`/Applications`・`/System/Applications`・
`/System/Library/CoreServices`・`~/Applications`）を **maxdepth 3 相当**で走査し、
各 `Contents/Info.plist` を `plutil -convert json` で読む。実測 250件前後で約1.3秒。

- **CoreServices を入れるのは Finder がそこにいるため**。`/Applications` だけ見ると
  プリセットの主要アプリを列挙できない
- 深く辿らないのは Xcode.app のように**内部に大量の .app を抱える**アプリがあるため。
  加えて親ディレクトリに `.app/` を含むパスも弾く
- `LSUIElement` / `LSBackgroundOnly` が立つものは除外（250件 → 112件）。
  メニューバー常駐やデーモンは quit しても意味がない
- `System Events` を使わないのが要点。**設定を編集するだけで自動化の許可ダイアログを
  出したくない**ため。起動中マーク（`●`）も Apple Event ではなく
  `ps -axo comm=` が返すパス（`.../Foo.app/Contents/MacOS/Foo`）から判定している

> [!NOTE]
> `plutil -extract` を**キーごとに呼ばない**こと。アプリ数 × キー数だけプロセスが増え、
> 体感できるほど遅くなる。1アプリ1回の `-convert json` で全部読んで Ruby 側で拾う。
> `system_profiler SPApplicationsDataType` は1回で済むが桁違いに遅いので論外。

> [!CAUTION]
> **`mdls` に複数ファイルを渡す一括取得を使ってはいけない。** 存在しないパスが混ざると
> その分の出力ブロックが丸ごと欠落し、stderr へ `<直前のパス>: could not find <パス>` という
> 紛らわしい形で出る。結果と入力の対応が**ずれたまま気付けない**。実測で確認済み。

**キー割り当て**: 印字文字は全て検索クエリに吸われるので、トグルを文字キーに割り当てられない。
`f` を `force_quit` に使うと **"Finder" が検索できなくなる**。そのため選択は `space`、
`force_quit` は `Ctrl-F`。`space` を使う都合上、**検索クエリに空白は入れられない**。
判定はソースに制御文字を直接書かずに済むよう、文字列ではなく序数（`ch.ord`）で行う。

`Ctrl-F` で `force_quit` を付けると**プリセットにも同時に追加**する。`force_quit` は
プリセットに対する修飾で、単独では効かないため（上の NOTE と同じ理由）。

> [!IMPORTANT]
> **`IO.console` は nil を返すことがある。** 制御端末を掴めない状況（擬似端末経由での起動など）で
> 起きる。`IO.console.winsize` を直接呼ぶと `NoMethodError` で落ちるので、`term_rows` で
> `$stdout.winsize` へフォールバックさせている。通常のターミナルでは再現せず、
> PTY を使った自動テストで再現する。

> [!NOTE]
> 矢印キー（`\e[A`）と Esc 単独（取消）は先頭が同じなので、「続きが即座に来ているか」で見分ける
> （`ESC_SEQ_WAIT` = 0.1秒）。短くしすぎると低速な接続で矢印を取消と誤認し、長くすると
> Esc の反応が鈍く感じる。
>
> テストで PTY を使う場合、**エスケープシーケンスは1バイトずつ書いてはいけない**。
> 実端末は一括で送るので、分割して送ると必ず Esc 単独と誤判定される。
