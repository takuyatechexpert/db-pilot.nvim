# nvim-claude-query 仕様書

## 概要

lazygit インスパイアの Full-screen TUI SQL クエリツール for Neovim。
PostgreSQL をメインターゲットとし、Claude Code による AI クエリアシスタント機能を統合する。

---

## レイアウト

```
┌──────────────────────────────────────────────────────────────────┐
│ nvim-claude-query  [DB: mydb@localhost]           [?]Help [q]Quit │
├──────────────────┬───────────────────────────────────────────────┤
│ Schema Browser   │ Query Editor                     [r]Run [c]AI │
│ [Tab: switch]    │                                               │
│                  │  SELECT u.id, u.name, o.total                 │
│ ▶ public         │  FROM users u                                 │
│   ▼ users        │  JOIN orders o ON u.id = o.user_id            │
│     id: int4     │  WHERE u.created_at > '2024-01-01'            │
│     name: varchar│  LIMIT 10;                                    │
│     email: text  │                                               │
│     created_at:ts│                                               │
│   ▶ orders       ├───────────────────────────────────────────────┤
│   ▶ products     │ Results                   [42ms] [10/1000rows] │
│                  │                                               │
│ [Connections]    │  id │ name  │ total                           │
│  mydb (active)   │   1 │ Alice │  5000                           │
│  staging         │   2 │ Bob   │  3200                           │
│                  │   3 │ Carol │  7800                           │
└──────────────────┴───────────────────────────────────────────────┘
```

Claude Code パネル（`<leader>ac` でトグル、右側スプリット）:

```
┌──────────────────────────────────────────────────────────────────┐
│ Query Editor                    │ Claude Code                    │
│                                 │                                │
│  SELECT ...                     │ > このクエリをN+1問題を避けた  │
│                                 │   形に最適化して               │
│                                 │                                │
│                                 │  Claude: JOINを使って...       │
├─────────────────────────────────┤                                │
│ Results                         │                                │
│  id │ name │ total              │                                │
└─────────────────────────────────┴────────────────────────────────┘
```

---

## パネル構成

| パネル | 説明 |
|---|---|
| Schema Browser | テーブル一覧・カラム定義・接続管理 |
| Query Editor | SQLを書くメインエディタ（Neovim バッファ） |
| Results | クエリ結果のテーブル表示 |
| Claude Code | claudecode.nvim 経由の AI アシスタント（右スプリット） |

---

## キーバインド

### グローバル（プラグイン外）

| キー | 動作 |
|---|---|
| `<leader>qs` | nvim-claude-query を開く |

### プラグイン内（共通）

| キー | 動作 |
|---|---|
| `<Tab>` | パネルフォーカスを順番に移動 |
| `?` | ヘルプ表示 |
| `q` | プラグインを閉じる（Schema Browser / Results） |
| `<C-q>` | プラグインを閉じる（Query Editor） |

### Schema Browser

| キー | 動作 |
|---|---|
| `j` / `k` | テーブル移動 |
| `<CR>` | テーブルを展開/折りたたみ |
| `<C-c>` | 接続切り替え |
| `yy` | テーブル名をヤンク |
| `<CR>` (カーソルがテーブル上) | `SELECT * FROM <table> LIMIT 100` をエディタに挿入して実行 |
| `p` | テーブルプレビュー（エディタを変更せず Results にサンプルデータ表示） |

### Query Editor

| キー | 動作 |
|---|---|
| `<Space><CR>` (normal mode) | クエリ実行 |
| `<leader>qr` | クエリ実行 |
| `<leader>qh` | クエリ履歴ピッカー |
| `<leader>qx` | 結果をエクスポート（CSV / JSON） |
| `<leader>qc` | Claude Code を開く（スキーマ・クエリを自動でコンテキスト追加） |
| `<leader>qd` | 差分実行（前回結果と比較して Results に表示） |
| `<C-x>` | 実行中クエリをキャンセル |
| `<C-s>` | クエリをファイルに保存 |

### Results

| キー | 動作 |
|---|---|
| `j` / `k` | 行移動 |
| `yy` | 行データをヤンク（CSV形式） |
| `<C-f>` / `<C-b>` | ページング |
| `<leader>qx` | 結果をエクスポート（CSV / JSON） |

---

## DB 接続設定

### 接続情報ファイル（単一管理）

接続情報はすべて `~/.config/nvim-claude-query/connections.yml` で YAML 形式で管理する。
`plugins.lua` に接続情報を書く必要はない。

**ファイルのパーミッション:** `chmod 600 ~/.config/nvim-claude-query/connections.yml`

#### ローカル接続

```yaml
- name: local ddp
  type: direct
  host: 127.0.0.1
  port: 5432
  database: ddp
  user: myuser
  password: mypassword
```

#### SSH トンネル接続

```yaml
# ssh_host に接続し、remote_db_host:remote_db_port をローカルに転送する
- name: staging
  type: ssh
  ssh_host: bastion.staging.example.com
  ssh_user: ec2-user
  remote_db_host: localhost
  remote_db_port: 5432
  database: staging_db
  user: dbuser
  local_port: 15432
  password: mypassword
```

**接続の仕組み（SSH トンネル）:**

```
[Neovim]
  ↓ ssh -L 15432:localhost:5432 ec2-user@bastion.staging.example.com
[SSH Tunnel]
  ↓ localhost:15432 → bastion → DB:5432
[PostgreSQL on staging]
```

**SSH 認証:** `~/.ssh/config` の設定（IdentityFile 等）を自動参照する。

#### AWS SSM トンネル接続

```yaml
# AWS SSM Session Manager 経由（EC2踏み台 + RDS）
- name: staging
  type: ssm
  instance_id: i-0123456789abcdef0
  ssh_user: ec2-user
  ssh_key: ~/.ssh/staging_key
  aws_profile: staging
  remote_db_host: rds.internal
  remote_db_port: 5432
  database: staging_db
  user: dbuser
  local_port: 15432
  password: mypassword
```

**接続の仕組み（SSM トンネル）:**

```
[Neovim]
  ↓ ssh -i ~/.ssh/staging_key -L 15432:rds.internal:5432
    -o ProxyCommand="aws ssm start-session --profile staging --target %h ..."
    ec2-user@i-0123456789abcdef0
[AWS SSM Session Manager]
  ↓ EC2 インスタンス経由
[RDS PostgreSQL]
```

**前提条件:**
- `aws` CLI がインストール済み（`brew install awscli`）
- `~/.aws/credentials` に対象プロファイルの認証情報が設定済み
- EC2 インスタンスに SSM Agent がインストール済み
- IAM 権限: `ssm:StartSession` が付与済み

### `plugins.lua` の設定（最小限）

```lua
require("nvim-claude-query").setup({
  default_connection = "local ddp",   -- 起動時のデフォルト接続名
})
```

### SSH / SSM トンネル接続フロー

1. `connections.yml` から `ssh` / `ssm` タイプの接続を読み込む
2. トンネルを起動（SSH: `ssh -L`, SSM: `ssh -L` + ProxyCommand）
3. `localhost:<local_port>` に psql で接続
4. プラグイン終了時にトンネルプロセスを終了

---

## DB アダプター

### PostgreSQL（メイン）

- 実行: `psql` CLI via `vim.fn.jobstart()`
- 出力形式: `--csv` オプションで CSV パース
- スキーマ取得: `information_schema.columns` クエリ
- エラー: 標準エラー出力をキャプチャして Results パネルに表示

### MySQL / SQLite（サブ対応）

- 同様に CLI ツール（`mysql`, `sqlite3`）経由
- 将来的に `vim-dadbod` の接続設定との互換性も検討

---

## Claude Code 連携

### 連携方式

既存の `claudecode.nvim`（`coder/claudecode.nvim`）を活用し、以下の方法で連携する。

```
nvim-claude-query
    ↓ ClaudeCodeAdd / ClaudeCodeSend
claudecode.nvim
    ↓ LSP / IPC
claude CLI
```

### 連携フロー

#### 1. クエリ改善（`<leader>qi`）

1. 現在のクエリ（または選択範囲）をバッファに保存
2. `ClaudeCodeSend` でクエリをコンテキストとして送信
3. システムプロンプト付きで Claude に改善依頼:
   ```
   以下のSQLクエリを改善してください。
   DB: PostgreSQL
   テーブル情報: <schema情報>

   <クエリ>
   ```

#### 2. 自然言語からSQL生成（`<leader>qg`）

1. Neovim の `vim.ui.input()` でプロンプト入力を受け取る
2. 現在のスキーマ情報と合わせて Claude に送信:
   ```
   以下の要件のSQLを生成してください。
   DB: PostgreSQL
   スキーマ: <schema情報>

   要件: <ユーザー入力>
   ```
3. Claude の回答をクエリエディタに挿入

#### 3. エラー修正（`<leader>qf`）

1. 直前のエラーメッセージを自動キャプチャ
2. クエリとエラーを合わせて Claude に送信
3. 修正クエリを提案 → エディタに反映

---

## ディレクトリ構成

```
packages/neovim/nvim-claude-query/
├── SPEC.md                         ← 本仕様書
├── lua/
│   └── nvim-claude-query/
│       ├── init.lua                ← setup() エントリポイント
│       ├── connections.lua         ← 接続設定ローダー（connections.yml）
│       ├── highlight.lua           ← ハイライトグループ定義
│       ├── history.lua             ← クエリ履歴（NDJSON）
│       ├── export.lua              ← 結果エクスポート（CSV / JSON）
│       ├── ssh.lua                 ← SSH / SSM トンネル管理
│       ├── ui/
│       │   ├── layout.lua          ← パネルレイアウト管理・session ファイル管理
│       │   ├── schema_browser.lua  ← Schema Browser パネル
│       │   ├── query_editor.lua    ← Query Editor パネル（session_<pid>.sql に紐付け）
│       │   ├── results.lua         ← Results パネル
│       │   └── help.lua            ← キーバインドヘルプ（floating window）
│       ├── db/
│       │   ├── init.lua            ← DB 抽象レイヤー
│       │   └── postgres.lua        ← PostgreSQL アダプター
│       └── claude/
│           └── init.lua            ← claudecode.nvim 連携
└── plugin/
    └── nvim-claude-query.lua       ← 自動ロード
```

---

## 開発フェーズ

### Phase 1: 基本機能（MVP）✅

- [x] レイアウト構築（3パネル）
- [x] PostgreSQL 接続・クエリ実行
- [x] Results テーブル表示
- [x] Schema Browser（テーブル一覧）

### Phase 2: Claude 連携 ✅

- [x] claudecode.nvim との連携（パネルを開く）
- [x] クエリ改善（`<leader>qi`）
- [x] 自然言語→SQL生成（`<leader>qg`）
- [x] エラー自動修正（`<leader>qf`）

### Phase 3: 拡張 ✅（一部保留）

- [x] クエリ保存・履歴
- [x] パスワードの安全な管理（connections ファイル）
- [x] Claude 連携の親和性向上 → Phase 4 で実現
- [x] SSH トンネル接続対応（staging / prod 用）
- [x] AWS SSM Session Manager 経由のトンネル接続対応
- [x] 複数接続の切り替え UI（`<C-c>` で fzf-lua 表示）
- [x] **クエリ安全策: デフォルト LIMIT 設定**（優先度高）
- [x] **起動時接続選択フロー**（優先度高）
- [x] **接続環境ラベルとカラーバッジ**（優先度高）
- [x] **接続単位の readonly 制御**（優先度高）
- [ ] MySQL / SQLite 対応（保留）
- [x] 結果のエクスポート（CSV / JSON）
- [x] README 作成（connections.yml 記述例・setup オプション・キーバインド一覧）
- [ ] 別リポジトリへの分離

### Phase 5: UX 改善

- [ ] テーブルプレビュー（Schema Browser から `p` でサンプルデータ確認）
- [ ] 実行中クエリのキャンセル（`<C-x>` で実行中断）
- [ ] 差分実行（前回結果との比較表示）

### Phase 4: Claude 深度連携 ✅

**実装済み（Phase 4）:**
- [x] クエリエディタを実ファイル（`session_<pid>.sql`）に変更 → Claude Code がファイルとして認識・編集できる
- [x] `<leader>qc` でスキーマ + session.sql を自動 ClaudeCodeAdd して Claude Code を開く
- [x] Claude Code を開いた後、入力欄に自動フォーカス（そのまま自然言語で入力できる）
- [x] Claude が session.sql を編集したとき、クエリエディタに自動リロード（`autoread` + `checktime`）
- [x] セッション終了時に session ファイルを自動削除

**理想の動作（実現済み）:**

```
<leader>qc を押す
    ↓
スキーマ情報 + session_<pid>.sql を Claude Code のコンテキストに自動追加
    ↓
Claude Code パネルが開き、入力欄にフォーカス
    ↓
ユーザーが自然言語でそのまま質問
  「usersとordersをJOINして月別売上を集計して」
    ↓
Claude が session.sql を直接編集
    ↓
クエリエディタに自動リロード（FocusGained / CursorHold で checktime）
    ↓
<Space><CR> でそのまま実行（実行は常にユーザーの手動操作）
```

**設計上の安全性:**
- Claude による編集は undo 可能
- クエリ実行は `<Space><CR>` による明示的な手動操作のみ（自動実行なし）
- readonly 接続への書き込みクエリは実行前にブロック

---

## 依存関係

| 依存 | 用途 |
|---|---|
| `coder/claudecode.nvim` | Claude Code 連携（必須） |
| `psql` CLI | PostgreSQL 実行（任意） |
| `mysql` CLI | MySQL 実行（任意） |
| `sqlite3` CLI | SQLite 実行（任意） |

---

## クエリ保存・履歴仕様（Phase 3 実装予定）

### 保存先
`~/.local/share/nvim/nvim-claude-query/history.ndjson`
1行1クエリの NDJSON 形式で追記保存。

### 保存タイミング
- クエリ実行成功時に自動保存
- 手動保存: `<C-s>`

### 保存データ
```json
{"id": "uuid", "query": "SELECT ...", "connection": "mydb", "executed_at": "2026-03-12T10:00:00", "rows": 10, "elapsed_ms": 42}
```

### 呼び出し方
- `<leader>qh`: 履歴一覧を fzf-lua で表示 → 選択でエディタに挿入

---

## 接続環境ラベルとカラーバッジ仕様（Phase 3 優先度高）

### 概要

接続ごとに環境ラベルを設定し、Schema Browser の接続名行をラベルに対応した色で表示する。
作業中の環境を視覚的に即座に把握できるようにする。

### ラベル種別とカラー

| ラベル | 意味 | 表示色 |
|---|---|---|
| `local` | ローカル開発環境 | 緑 `#b8bb26` |
| `dev` | 開発環境 | 青緑 `#83a598` |
| `stg` | ステージング環境 | オレンジ `#fe8019` |
| `prd` | 本番環境 | 赤 `#fb4934` |

> ラベル未設定の場合はデフォルト色（ピンク）

### connections.yml 設定例

```yaml
- name: local ddp
  label: local
  type: direct
  host: 127.0.0.1
  ...

- name: staging
  label: stg
  readonly: true
  type: ssm
  ...

- name: production
  label: prd
  readonly: true
  type: ssm
  ...
```

### 表示イメージ

**Schema Browser（stg 接続中）:**
```
 Schema Browser
 ──────────────────────────
 [STG] staging [RO]       ← オレンジ色で表示

 Tables
  ▶ users
```

**接続切り替えピッカー:**
```
● staging   [STG] [SSM] [RO]  127.0.0.1:staging_db
  local ddp  [LOCAL] [direct]  127.0.0.1:dev_db
  production [PRD] [SSM] [RO]  127.0.0.1:prod_db
```

---

## 接続単位の readonly 制御仕様（Phase 3 優先度高）

### 概要

本番・ステージング環境への誤った書き込みを防ぐため、接続ごとに `readonly: true` を設定できる。
readonly 接続では SELECT / SHOW / EXPLAIN / DESCRIBE のみ実行を許可し、それ以外はブロックする。

### connections.yml 設定例

```yaml
- name: production
  readonly: true   # この接続では SELECT 系のみ許可
  type: direct
  host: prod-db.internal
  ...

- name: local ddp
  # readonly 未指定 = false（デフォルト）
  type: direct
  host: 127.0.0.1
  ...
```

### 許可・禁止クエリ一覧

| 種別 | 例 | readonly: true での動作 |
|---|---|---|
| SELECT | `SELECT * FROM users` | ✅ 許可 |
| SHOW | `SHOW TABLES` | ✅ 許可 |
| EXPLAIN | `EXPLAIN SELECT ...` | ✅ 許可 |
| DESCRIBE | `DESCRIBE users` | ✅ 許可 |
| INSERT | `INSERT INTO ...` | ❌ ブロック |
| UPDATE | `UPDATE users SET ...` | ❌ ブロック |
| DELETE | `DELETE FROM ...` | ❌ ブロック |
| TRUNCATE | `TRUNCATE TABLE ...` | ❌ ブロック |
| DROP | `DROP TABLE ...` | ❌ ブロック |
| CREATE | `CREATE TABLE ...` | ❌ ブロック |
| ALTER | `ALTER TABLE ...` | ❌ ブロック |

### ブロック時の動作

- クエリを実行せず、Results パネルにエラーを表示
- エラーメッセージ例:
  ```
  [readonly] この接続は読み取り専用です。
  INSERT / UPDATE / DELETE 等の書き込みクエリは実行できません。
  接続を変更するには <C-c> を使用してください。
  ```

### Schema Browser 表示

readonly 接続は接続名の横に `[RO]` を表示:
```
  ▶ users         [RO] production
```

---

## クエリ安全策: デフォルト LIMIT 仕様（Phase 3 優先度高）

### 概要

意図しない全件取得を防ぐため、クエリに `LIMIT` が含まれていない場合にデフォルト値を自動付与する。

### デフォルト値

```lua
default_limit = 100  -- setup() で上書き可能
```

### 動作ルール

- `SELECT` 文で `LIMIT` / `FETCH FIRST` / `TOP` が含まれていない場合のみ `LIMIT <default_limit>` を末尾に付与
- `INSERT` / `UPDATE` / `DELETE` / `CREATE` 等は対象外
- ユーザーが `LIMIT` を明示した場合はそのまま実行

### 設定例

```lua
require("nvim-claude-query").setup({
  default_connection = "local ddp",
  default_limit = 100,  -- 0 で無効化
})
```

### UI 表示

Results パネルのヘッダーに付与状態を表示:
```
Results   [42ms] [10/100rows] [LIMIT 100 auto]
```

---

## 起動時接続選択フロー仕様（Phase 3 優先度高）

### 概要

`default_connection` を設定していても、コンテナ未起動などで接続できない場合にエラーが毎回発生する問題を解消する。
プラグイン起動時に接続先を選択するフローを挟み、接続失敗時も安全にフォールバックする。

### フロー

```
<leader>qs でプラグイン起動
    ↓
connections.yml が空 → 空の Schema Browser を表示（エラーなし）
connections.yml に1件以上 → fzf-lua / vim.ui.select で接続先を選択（毎回）
    ↓ キャンセル時
    → Schema Browser は "(接続なし)" 状態で起動（エラーなし）
    → <C-c> でいつでも接続切り替え可能
    ↓ 接続選択後、接続に失敗（タイムアウト・コンテナ未起動等）
    → エラー通知を表示し、Schema Browser は "(接続なし)" 状態で起動
    → <C-c> でいつでも再接続可能
```

> `auto_connect = true` を設定した場合のみ、`default_connection` に自動接続する（従来挙動）。

### setup() オプション追加

```lua
require("nvim-claude-query").setup({
  default_connection = "local ddp",  -- 選択フローのデフォルトハイライト用（自動接続はしない）
  auto_connect = false,              -- デフォルト false = 起動時に毎回接続選択フローを表示
                                     -- true にすると default_connection に自動接続
})
```

### タイムアウト設定

```lua
connect_timeout = 5000,  -- ms（デフォルト 5 秒）
```

---

## 結果エクスポート仕様（Phase 3）

### 概要

Results パネルに表示されているクエリ結果をファイルに書き出す機能。
CSV（RFC 4180 準拠）と JSON の2形式をサポートする。

### 操作フロー

```
<leader>qx
    ↓
形式選択ピッカー: CSV / JSON
    ↓
保存先ファイルパス入力（デフォルト: ~/Downloads/query_result.{csv|json}）
    ↓
ファイル書き出し → 完了通知
```

### キーバインド

| キー | パネル | 動作 |
|---|---|---|
| `<leader>qx` | Results / Query Editor | エクスポートピッカーを表示 |

### 出力形式

#### CSV

- RFC 4180 準拠（カンマ区切り、`"` エスケープ、ヘッダー行あり）
- 改行・カンマ・ダブルクォートを含む値は自動でクォート

```csv
id,name,total
1,Alice,5000
2,"Bob, Jr.",3200
```

#### JSON

- 各行をオブジェクトとした配列形式
- PostgreSQL の boolean（`t`/`f`）を `true`/`false` に変換
- NULL は `null` に変換

```json
[
{
  "id": 1,
  "name": "Alice",
  "total": 5000
}
]
```

---

## テーブルプレビュー仕様（Phase 5）

### 概要

Schema Browser でテーブルを選択したまま `p` を押すと、クエリエディタを変更せずにサンプルデータを Results パネルに表示する。
現在の `<CR>` がエディタにクエリを挿入+実行するのに対し、プレビューは**エディタを汚さない**のが違い。

### キーバインド

| キー | パネル | 動作 |
|---|---|---|
| `p` | Schema Browser | カーソル下のテーブルのサンプルデータを表示（`SELECT * FROM <table> LIMIT 5`） |

### 動作フロー

```
Schema Browser でテーブルにカーソルを合わせ p を押す
    ↓
SELECT * FROM <table> LIMIT 5 を内部実行（エディタには挿入しない）
    ↓
Results パネルにサンプルデータを表示
    ↓ フッターに "[preview]" バッジを表示
Results  [12ms] [5 rows] [preview: users]
```

### 注意事項

- プレビュー実行は履歴に保存しない
- readonly 接続でも実行可（SELECT のため）
- カラム定義が未ロードのテーブルでも動作する（スキーマロードは不要）

---

## 実行中クエリのキャンセル仕様（Phase 5）

### 概要

`vim.fn.jobstart()` で非同期実行中のクエリを途中で中断する。
長時間かかるクエリを誤って実行したときのエスケープハッチ。

### キーバインド

| キー | パネル | 動作 |
|---|---|---|
| `<C-x>` | Query Editor / Results | 実行中のクエリを中断 |

### 動作フロー

```
クエリ実行中（Results: "Running query..." 表示）
    ↓
<C-x> を押す
    ↓
vim.fn.jobstop(job_id) でプロセスを終了
    ↓
Results パネルに "クエリをキャンセルしました" を表示
```

### 実装方針

- `layout_state.running_job_id` に実行中のジョブIDを保持
- ジョブ完了時（成功/エラー問わず）に `nil` にリセット
- キャンセル時は履歴に保存しない
- 実行中でない場合は `<C-x>` を無視（通知なし）

---

## 差分実行仕様（Phase 5）

### 概要

同じクエリを再実行したとき、前回の結果との差分を Results パネルに表示する。
データの変化（追加・削除・更新）を素早く視覚的に把握できる。

### キーバインド

| キー | パネル | 動作 |
|---|---|---|
| `<leader>qd` | Query Editor | 差分モードで実行（前回結果と比較） |

### 表示形式

行単位での差分を以下の記号とカラーで表示する：

| 記号 | 意味 | 色 |
|---|---|---|
| ` ` （スペース） | 変化なし | デフォルト |
| `+` | 追加された行 | 緑 |
| `-` | 削除された行 | 赤 |

```
Results  [diff mode]  +2 / -1 / =8

  id │ name  │ total
─────┼───────┼──────
+ 4  │ Dave  │  9100   ← 新規追加
- 2  │ Bob   │  3200   ← 削除
  1  │ Alice │  5000
  3  │ Carol │  7800
```

### 動作フロー

```
<leader>qd を押す
    ↓
クエリを実行（通常の run_query と同様）
    ↓
layout_state.last_result が存在する場合:
  → 主キー（1列目）をキーに前回結果と比較
  → 追加・削除・変化なし に分類
前回結果がない場合:
  → 通常表示（差分なしとして表示）
    ↓
Results パネルにフッター: "[diff mode] +{n} / -{n} / ={n}"
```

### 比較ロジック

- 前回の結果の1列目（主キー）をキーとして差分を算出
- 同じキーが存在しない行 → 削除（`-`）
- 今回のみ存在する行 → 追加（`+`）
- 同じキーで値が変わった行 → 削除+追加として表示（変更扱い）
- 前回結果は `layout_state.last_result` を再利用（追加のストレージ不要）

### 注意事項

- 差分モードは Results パネルのフッターに `[diff mode]` バッジを表示
- 通常実行（`<Space><CR>`）で差分モードは解除される
- 差分実行も履歴に保存する（通常実行と同様）

---

## 将来の検討事項

- `vim-dadbod` との統合（接続設定の共有）
- `telescope.nvim` との連携（クエリ履歴検索）
- セッション保存（クエリ・接続状態の復元）
- 別 GitHub リポジトリへの分離と lazy.nvim 対応
