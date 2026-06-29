# GitLab on Docker (Windows)

Windows 上の Docker で GitLab を動作させる構成です。

---

## 1. 構成概要

- GitLab CE (`gitlab/gitlab-ce:17.5.1-ce.0`)
- 外部 PostgreSQL サーバに接続（`.env` で切り替え可能）
- データは Docker 名前付きボリュームで管理（Windows のパーミッション問題を回避）

---

## 2. ディレクトリ構成

```
D:\docker\gitlab\
├─ docker-compose.yml
├─ .env
├─ README.md
├─ script/
│   ├─ check-db.bat            # DB接続確認
│   ├─ migrate-db.bat          # マイグレーション実行
│   ├─ backup_script.bat       # フルバックアップ
│   └─ restore_full_backup.bat # フルリストア
├─ gitlab/
│   ├─ config/                 # 起動後に自動生成（初回のみ）
│   ├─ logs/                   # 起動後に自動生成（初回のみ）
│   └─ backups/                # バックアップファイルの一時置き場
└─ backup_output/
    └─ gitlab_full_backup_*.tar.gz  # フルバックアップ出力先
```

> データ本体は Docker 名前付きボリューム (`gitlab-config`, `gitlab-logs`, `gitlab-data`, `gitlab-backups`) に格納されます。`gitlab/` 以下のディレクトリはスクリプトからの `docker cp` 用です。

---

## 3. 環境変数 (`.env`)

| 変数 | 説明 | デフォルト |
|---|---|---|
| `GITLAB_IMAGE_TAG` | GitLab イメージバージョン | `17.5.1-ce.0` |
| `GITLAB_HOST` | アクセス先ホスト | `192.168.3.84` |
| `GITLAB_HTTP_PORT` | HTTP ポート | `8929` |
| `GITLAB_SSH_PORT` | SSH ポート | `2224` |
| `TZ` | タイムゾーン | `Asia/Tokyo` |
| `USE_EXTERNAL_DB` | 外部DB使用フラグ（`false` でビルトイン） | `false` |
| `POSTGRESQL_HOST` | 外部 PostgreSQL ホスト | |
| `POSTGRESQL_PORT` | 外部 PostgreSQL ポート | `5432` |
| `POSTGRESQL_USER` | 外部 PostgreSQL ユーザー | `gitlab` |
| `POSTGRESQL_PASSWORD` | 外部 PostgreSQL パスワード | |
| `POSTGRESQL_DB` | 外部 PostgreSQL データベース名 | `gitlabhq_production` |

---

## 4. 起動・停止

### 初回起動

```powershell
docker compose up -d
```

初回は DB マイグレーションが実行されるため、5〜10分程度かかります。

### 状態確認

```powershell
docker compose ps
```

### 起動完了の確認（health check）

```powershell
docker ps --filter "name=gitlab-ce" --format "{{.Names}} {{.Status}}"
```

`(healthy)` と表示されれば完了です。

### 停止

```powershell
docker compose down
```

### ログ監視

```powershell
docker logs -f gitlab-ce
```

### バージョン確認

```powershell
docker exec -i gitlab-ce gitlab-rake gitlab:env:info
docker inspect gitlab-ce --format="{{.Config.Image}}"
```

---

## 5. Web アクセス

ブラウザで以下の URL にアクセスしてください。

```
http://192.168.3.84:8929
```

> ホスト・ポートは `.env` の `GITLAB_HOST` / `GITLAB_HTTP_PORT` で変更できます。

---

## 6. 初期 root パスワード

初回起動後、以下のコマンドで初期パスワードを取得できます。

```powershell
docker exec -i gitlab-ce grep 'Password:' /etc/gitlab/initial_root_password
```

出力例：

```
Password: f+m3fEn+0ypJ54jUplqmTm80Kvgdgm0kL8o0HKY+TYs=
```

- ユーザー名: `root`
- このパスワードは 24 時間後に自動削除されるため、**必ず変更してください**。

---

## 7. root パスワード変更

```powershell
docker compose exec -i web gitlab-rails console
```

コンソール起動後、以下を1行ずつ実行：

```ruby
user = User.find_by_username('root')
user.password = 'NewPassword1234'
user.password_confirmation = 'NewPassword1234'
user.save!
exit
```

---

## 8. 日本語化

1. `root` でログイン
2. 画面左上のメニュー → **Admin（管理画面）**
3. 左サイドメニュー → **Settings（設定）** → **General（一般）**
4. **Localization（地域化）** セクションを展開
5. **Default language（デフォルト言語）** で **Japanese - 日本語** を選択
6. **Save changes** をクリック

---

## 9. スクリプト一覧

`script/` 配下のバッチファイルは GitLab ルートディレクトリから実行します。

```powershell
.\script\check-db.bat
```

| スクリプト | 用途 | 事前条件 |
|---|---|---|
| `script\check-db.bat` | DB 接続確認（`SELECT 1`） | GitLab 起動済み |
| `script\migrate-db.bat` | DB マイグレーション実行 | GitLab 起動済み |
| `script\backup_script.bat` | フルバックアップ作成 | GitLab 起動済み |
| `script\restore_full_backup.bat` | フルバックアップからリストア | GitLab 停止済み |

> 各スクリプトは自動で GitLab の health check 完了を待機します（最大300秒）。

---

## 10. バックアップ

### 個別バックアップ（GitLab データのみ）

```powershell
docker exec -t gitlab-ce gitlab-backup create
```

バックアップファイルは名前付きボリューム `gitlab-backups` 内に作成されます。
ホストから参照する場合：

```powershell
docker cp gitlab-ce:/gitlab/backups/ .\gitlab\backups\
```

### フルバックアップ（推奨）

```powershell
.\script\backup_script.bat
```

出力先：`backup_output\gitlab_full_backup_yyyymmdd_hhmmss.tar.gz`

バックアップに含まれるもの：

- `docker-compose.yml`
- `.env`
- 各スクリプト
- GitLab 設定ファイル（`/etc/gitlab`）
- GitLab バックアップ tar
- 世代管理（10日以上前のフルバックアップを自動削除）

---

## 11. リストア

```powershell
.\script\restore_full_backup.bat
```

手順：

1. `backup_output\` からリストアするアーカイブを選択
2. 確認プロンプトに `YES` と入力
3. 自動でコンテナ停止 → データ展開 → 起動 → 設定復元 → バックアップリストア → 再起動

> リストア中は `yes` の入力が求められます。プロンプトに従って `yes` と入力してください。

---

## 12. DB 接続確認

```powershell
.\script\check-db.bat
```

または直接：

```powershell
docker compose exec -T web gitlab-rails runner "ActiveRecord::Base.connection.execute('SELECT 1')"
```

### マイグレーション

```powershell
.\script\migrate-db.bat
```

---

## 13. よく使うコマンド

| 用途 | コマンド |
|---|---|
| GitLab 再起動 | `docker restart gitlab-ce` |
| コンテナ内シェル | `docker exec -it gitlab-ce bash` |
| Rails コンソール | `docker compose exec -i web gitlab-rails console` |
| 設定反映 | `docker exec -i gitlab-ce gitlab-ctl reconfigure` |
| パーミッション修復 | `docker exec gitlab-ce update-permissions` |
| コンテナログ | `docker logs -f gitlab-ce` |
| 名前付きボリューム一覧 | `docker volume ls \| findstr gitlab` |
| 名前付きボリュームの内容確認 | `docker run --rm -v gitlab-config:/vol alpine ls -la /vol` |
