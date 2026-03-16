# db-pilot

lazygit インスパイアの Full-screen TUI SQL クエリツール for Neovim。
PostgreSQL をメインターゲットとし、[claudecode.nvim](https://github.com/coder/claudecode.nvim) による AI クエリアシスタント機能を統合します。

## スクリーンショット

```
┌──────────────────────────────────────────────────────────────────┐
│ db-pilot  [DB: mydb@localhost]           [?]Help [q]Quit │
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

## 特徴

- **3 パネル TUI** — Schema Browser / Query Editor / Results を 1 画面に統合
- **Claude Code 深度連携** — `<leader>qc` でスキーマ + セッションファイルを自動コンテキスト追加、Claude が直接 SQL を編集
- **SSH / AWS SSM トンネル** — ステージング・本番環境へのセキュアな接続をビルトインサポート
- **readonly 制御** — 接続ごとに書き込みクエリをブロック（本番環境の誤操作防止）
- **自動 LIMIT** — `LIMIT` 未指定の SELECT に自動付与（全件取得を防止）
- **クエリ履歴** — 実行成功したクエリを NDJSON で自動保存、fzf-lua で呼び出し
- **結果エクスポート** — CSV / JSON 形式でファイル書き出し

## 依存関係

| 依存 | 用途 | 必須 |
|---|---|---|
| [coder/claudecode.nvim](https://github.com/coder/claudecode.nvim) | Claude Code 連携 | 必須 |
| `psql` CLI | PostgreSQL 実行 | PostgreSQL 使用時 |
| `fzf-lua` | 接続選択・履歴ピッカー | 推奨 |
| `aws` CLI | AWS SSM トンネル | SSM 使用時 |

## インストール

### lazy.nvim

```lua
{
  "your-github-user/db-pilot.nvim",
  dependencies = { "coder/claudecode.nvim" },
  cmd = { "DbPilot" },
  config = function()
    require("db-pilot").setup({
      default_connection = "local myapp",
    })
  end,
  keys = {
    { "<leader>qs", "<cmd>DbPilot<CR>", desc = "Open db-pilot" },
  },
}
```

### CLI から直接起動（オプション）

プラグインのインストール先ディレクトリ内の `bin/db-pilot` を PATH に追加すると、ターミナルから一発で起動できます。

```bash
# .zshrc に追加（パスはインストール先に合わせてください）
export PATH="$PATH:$HOME/.local/share/nvim/lazy/db-pilot.nvim/bin"
```

```bash
# ターミナルから直接起動
db-pilot
```

> **Note:** lazy.nvim の設定に `cmd = { "DbPilot" }` が必要です（上記のインストール例を参照）。

### lazy.nvim（cmd 付き）

```lua
{
  "your-github-user/db-pilot.nvim",
  dependencies = { "coder/claudecode.nvim" },
  cmd = { "DbPilot" },
  config = function()
    require("db-pilot").setup({
      default_connection = "local myapp",
    })
  end,
  keys = {
    { "<leader>qs", "<cmd>DbPilot<CR>", desc = "Open db-pilot" },
  },
}
```

## setup() オプション

```lua
require("db-pilot").setup({
  -- 起動時のデフォルトハイライト用（auto_connect = false 時は自動接続しない）
  default_connection = "local myapp",

  -- false（デフォルト）: 起動時に毎回接続選択フローを表示
  -- true: default_connection に自動接続
  auto_connect = false,

  -- SELECT 文に LIMIT がない場合に自動付与（0 で無効化）
  default_limit = 100,

  -- 接続タイムアウト（ms）
  connect_timeout = 5000,

  -- Claude Code パネルの設定
  claude = {
    enabled = true,
    split_side = "right",
    split_width_percentage = 0.40,
  },
})
```

## 接続設定

接続情報はすべて `~/.config/db-pilot/connections.yml` で管理します。
`plugins.lua` に接続情報を書く必要はありません。

**ファイルのパーミッション（推奨）:**
```bash
chmod 600 ~/.config/db-pilot/connections.yml
```

### ローカル接続

```yaml
- name: local myapp
  label: local        # local / dev / stg / prd
  type: direct
  host: 127.0.0.1
  port: 5432
  database: myapp_dev
  user: myuser
  password: mypassword
```

### SSH トンネル接続

```yaml
- name: staging
  label: stg
  readonly: true      # SELECT 系のみ許可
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

`~/.ssh/config` の設定（IdentityFile 等）を自動参照します。

### AWS SSM トンネル接続

```yaml
- name: production
  label: prd
  readonly: true
  type: ssm
  instance_id: i-0123456789abcdef0
  ssh_user: ec2-user
  ssh_key: ~/.ssh/prod_key
  aws_profile: production
  remote_db_host: rds.internal
  remote_db_port: 5432
  database: prod_db
  user: dbuser
  local_port: 15432
  password: mypassword
```

**前提条件:**
- `aws` CLI インストール済み（`brew install awscli`）
- `~/.aws/credentials` に対象プロファイルの認証情報が設定済み
- EC2 インスタンスに SSM Agent がインストール済み
- IAM 権限: `ssm:StartSession` が付与済み

### 環境ラベルとカラー

| ラベル | 意味 | 表示色 |
|---|---|---|
| `local` | ローカル開発環境 | 緑 |
| `dev` | 開発環境 | 青緑 |
| `stg` | ステージング環境 | オレンジ |
| `prd` | 本番環境 | 赤 |

readonly 接続は接続名の横に `[RO]` を表示します。

## キーバインド

### グローバル

| キー | 動作 |
|---|---|
| `<leader>qs` | db-pilot を開く |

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
| `<CR>` | テーブルを展開 / 折りたたみ |
| `<C-c>` | 接続切り替え（fzf-lua） |
| `yy` | テーブル名をヤンク |
| `<CR>`（テーブル上） | `SELECT * FROM <table> LIMIT 100` をエディタに挿入して実行 |

### Query Editor

| キー | 動作 |
|---|---|
| `<Space><CR>`（normal） | クエリ実行 |
| `<leader>qr` | クエリ実行 |
| `<leader>qc` | Claude Code を開く（スキーマ・クエリを自動コンテキスト追加） |
| `<leader>qi` | 現在のクエリを Claude に改善依頼 |
| `<leader>qg` | 自然言語から SQL 生成 |
| `<leader>qf` | 直前のエラーを Claude に修正依頼 |
| `<leader>qh` | クエリ履歴ピッカー（fzf-lua） |
| `<leader>qx` | 結果をエクスポート（CSV / JSON） |
| `<C-s>` | クエリをファイルに保存 |

### Results

| キー | 動作 |
|---|---|
| `j` / `k` | 行移動 |
| `yy` | 行データをヤンク（CSV 形式） |
| `<C-f>` / `<C-b>` | ページング |
| `<leader>qx` | 結果をエクスポート（CSV / JSON） |

## Claude Code 連携

`<leader>qc` を押すと以下のフローが実行されます：

```
<leader>qc を押す
    ↓
スキーマ情報 + session_<pid>.sql を Claude Code のコンテキストに自動追加
    ↓
Claude Code パネルが開き、入力欄にフォーカス
    ↓
ユーザーが自然言語でそのまま質問
  「users と orders を JOIN して月別売上を集計して」
    ↓
Claude が session.sql を直接編集
    ↓
クエリエディタに自動リロード
    ↓
<Space><CR> でそのまま実行（実行は常にユーザーの手動操作）
```

**安全性:**
- Claude による編集は undo 可能
- クエリ実行は `<Space><CR>` による明示的な手動操作のみ（自動実行なし）
- readonly 接続への書き込みクエリは実行前にブロック

## クエリ履歴

実行成功したクエリを自動保存します。

- **保存先:** `~/.local/share/nvim/db-pilot/history.ndjson`
- **呼び出し:** `<leader>qh` で fzf-lua ピッカーを表示 → 選択でエディタに挿入

## 結果エクスポート

`<leader>qx` でエクスポート形式を選択できます。

| 形式 | 内容 |
|---|---|
| CSV | RFC 4180 準拠、ヘッダー行あり |
| JSON | 各行をオブジェクトとした配列形式 |

デフォルト保存先: `~/Downloads/query_result.{csv|json}`

## ディレクトリ構成

```
db-pilot.nvim/
├── bin/
│   └── db-pilot              ← CLI ラッパー（nvim . -c "DbPilot"）
├── lua/
│   └── db-pilot/
│       ├── init.lua            ← setup() エントリポイント
│       ├── connections.lua     ← connections.yml ローダー
│       ├── highlight.lua       ← ハイライトグループ定義
│       ├── history.lua         ← クエリ履歴（NDJSON）
│       ├── export.lua          ← CSV / JSON エクスポート
│       ├── ssh.lua             ← SSH / SSM トンネル管理
│       ├── ui/
│       │   ├── layout.lua      ← パネルレイアウト管理
│       │   ├── schema_browser.lua
│       │   ├── query_editor.lua
│       │   ├── results.lua
│       │   └── help.lua
│       ├── db/
│       │   ├── init.lua        ← DB 抽象レイヤー
│       │   └── postgres.lua    ← PostgreSQL アダプター
│       └── claude/
│           └── init.lua        ← claudecode.nvim 連携
└── plugin/
    └── db-pilot.lua   ← 自動ロード
```
