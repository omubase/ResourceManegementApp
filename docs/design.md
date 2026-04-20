# 詳細設計 — 組織・業務・予定・備品 管理アプリ

要件整理: `/root/.claude/plans/1-8-10-30-cheerful-taco.md`

本書では ER図 / 画面一覧・画面遷移 / API スケッチ の3つをまとめる。
技術スタックは未確定だが、PostgreSQL＋ORM前提で命名は snake_case テーブル / camelCase フィールドで記述する。

## 変更履歴

- **r2**: 設計レビュー反映
  - 繰り返し予定（RRULE）対応
  - `schedules` に `duration_type` を導入、`half_day_slot` と整理
  - Task と Assignment の相互FK を nullable 化（循環回避）
  - メンバー離脱時の `status=removed` を追加
  - 論理削除（`deleted_at`）と監査列（`created_by/updated_by`）を主要テーブルに追加
  - 予約承認の競合処理を明記
  - 他テナント公開備品の情報開示範囲を明記
  - タイムゾーン方針を確定（保存UTC / 表示ユーザーTZ）
  - 認証方式を MVP は httpOnly session cookie に決定
- **r1**: 初版

---

## 1. ER 図

```mermaid
erDiagram
    TENANT ||--o{ GROUP : has
    TENANT ||--o{ JOB_TITLE : has
    TENANT ||--o{ EQUIPMENT : owns
    TENANT ||--o{ TASK : owns
    TENANT ||--o{ SCHEDULE : contains
    TENANT ||--o{ TENANT_MEMBER : has

    USER ||--o{ TENANT_MEMBER : joins
    TENANT_MEMBER }o--|| GROUP : belongs_to
    TENANT_MEMBER ||--o{ USER_JOB_TITLE : tagged_with
    JOB_TITLE  ||--o{ USER_JOB_TITLE : applied_to

    TENANT_MEMBER ||--o{ SCHEDULE : owns

    TASK ||--o{ TASK_ASSIGNMENT_MEMBER : assigns
    TASK ||--o{ TASK_ASSIGNMENT_EQUIPMENT : assigns
    TASK ||--o{ TASK_VISIBILITY : restricted_by

    TASK_ASSIGNMENT_MEMBER }o--|| TENANT_MEMBER : for
    TASK_ASSIGNMENT_MEMBER ||--o| SCHEDULE : generates

    TASK_ASSIGNMENT_EQUIPMENT }o--|| EQUIPMENT : for
    TASK_ASSIGNMENT_EQUIPMENT ||--o| RESERVATION : generates

    EQUIPMENT ||--o{ RESERVATION : has
    USER      ||--o{ RESERVATION : reserves
```

### 1.1 テーブル定義

#### `tenants`
| column | type | note |
|---|---|---|
| id | uuid PK | |
| name | text | |
| plan | text | free/pro 等（将来） |
| default_timezone | text | IANA TZ 名（例: `Asia/Tokyo`）。UIの既定表示TZ |
| settings | jsonb | |
| created_at / updated_at | timestamptz | |

#### `users`（グローバル。複数テナントに所属しうる）
| column | type | note |
|---|---|---|
| id | uuid PK | |
| email | citext UNIQUE | |
| name | text | |
| timezone | text | ユーザー個別TZ。未設定時はテナント既定 |
| auth_provider | text | email/google/ms… |
| password_hash | text NULL | email 認証時 |
| created_at / updated_at | timestamptz | |

#### `tenant_members`（User × Tenant。1人=1グループ）
| column | type | note |
|---|---|---|
| id | uuid PK | |
| tenant_id | uuid FK→tenants | |
| user_id | uuid FK→users | |
| group_id | uuid FK→groups NULL | Owner/Admin等は未所属可 |
| tenant_role | enum(`owner`,`admin`,`member`,`guest`) | 権限区分 |
| status | enum(`active`,`invited`,`suspended`,`removed`) | |
| removed_at | timestamptz NULL | 除名日時（監査用） |
| UNIQUE (tenant_id, user_id) |

※ メンバー離脱時は物理削除せず `status=removed` とし、
紐づく schedules/tasks/reservations のデータを保持する（監査目的）。

#### `groups`
| column | type | note |
|---|---|---|
| id | uuid PK | |
| tenant_id | uuid FK | |
| name | text | |
| sort_order | int | |

#### `job_titles`（職制＝タグ）
| column | type | note |
|---|---|---|
| id | uuid PK | |
| tenant_id | uuid FK | |
| name | text | 例: 部長/PM/新人 |
| color | text | UI用 |

#### `user_job_titles`（User × JobTitle、多対多）
| column | type | note |
|---|---|---|
| tenant_member_id | uuid FK | |
| job_title_id | uuid FK | |
| PRIMARY KEY (tenant_member_id, job_title_id) |

#### `schedules`（個人予定）
| column | type | note |
|---|---|---|
| id | uuid PK | |
| tenant_id | uuid FK | |
| owner_member_id | uuid FK→tenant_members | 離脱後も参照可（status=removed） |
| title | text | |
| description | text | |
| duration_type | enum(`timed`,`half_day`,`all_day`) | 時間指定 / 半日 / 終日 |
| start_at | timestamptz | UTC。half_day/all_day は日の0:00に正規化 |
| end_at | timestamptz | UTC |
| half_day_slot | enum(`am`,`pm`) NULL | `duration_type=half_day` の時のみ必須 |
| source_type | enum(`personal`,`task`) | |
| source_task_id | uuid FK→tasks NULL | Task連動時 |
| source_assignment_id | uuid FK→task_assignment_members NULL | 1対1 |
| visibility | enum(`tenant`,`group`,`private`) | |
| recurrence_rule | text NULL | iCal RRULE 文字列 |
| recurrence_parent_id | uuid FK→schedules NULL | 例外インスタンス（親の特定回を上書き） |
| original_start_at | timestamptz NULL | 例外インスタンスの元の開始時刻 |
| created_by | uuid FK→users | 監査 |
| updated_by | uuid FK→users | 監査 |
| deleted_at | timestamptz NULL | 論理削除 |
| created_at / updated_at | timestamptz | |
| INDEX (tenant_id, owner_member_id, start_at) WHERE deleted_at IS NULL |
| CHECK (duration_type='half_day') = (half_day_slot IS NOT NULL) |

#### `tasks`（業務）
| column | type | note |
|---|---|---|
| id | uuid PK | |
| tenant_id | uuid FK | |
| title | text | |
| description | text | |
| start_at | timestamptz | UTC |
| end_at | timestamptz | UTC |
| all_day | bool | |
| visibility_type | enum(`tenant`,`restricted`) | |
| created_by | uuid FK→users | 作成者（常に edit 可） |
| updated_by | uuid FK→users | |
| deleted_at | timestamptz NULL | 論理削除 |
| created_at / updated_at | timestamptz | |

#### `task_visibilities`（visibility_type='restricted' の時のみ使用）
| column | type | note |
|---|---|---|
| id | uuid PK | |
| task_id | uuid FK | |
| subject_type | enum(`group`,`job_title`,`user`) | |
| subject_id | uuid | |
| permission | enum(`view`,`edit`) | |

#### `task_assignment_members`
| column | type | note |
|---|---|---|
| id | uuid PK | |
| task_id | uuid FK | |
| member_id | uuid FK→tenant_members | |
| start_at / end_at | timestamptz NULL | NULL の場合は task の期間を継承 |
| duration_type / half_day_slot | — | schedule と同じ |
| schedule_id | uuid FK→schedules NULL | 作成トランザクション内で埋める |
| UNIQUE (task_id, member_id) |

#### `task_assignment_equipments`
| column | type | note |
|---|---|---|
| id | uuid PK | |
| task_id | uuid FK | |
| equipment_id | uuid FK | |
| start_at / end_at | timestamptz NULL | NULL の場合は task 期間継承 |
| reservation_id | uuid FK→reservations NULL | 作成トランザクション内で埋める |
| UNIQUE (task_id, equipment_id) |

※ `schedule_id` / `reservation_id` を NULL 許容にしたのは、Schedule と
Assignment の相互参照による循環を避けるため。作成は同一トランザクション
内で `INSERT assignment (..., schedule_id=NULL) → INSERT schedule → UPDATE
assignment.schedule_id` の順で行う。

#### `equipments`
| column | type | note |
|---|---|---|
| id | uuid PK | |
| tenant_id | uuid FK | 所有テナント |
| name / category / location | text | |
| share_scope | enum(`tenant_only`,`public`) | |
| cross_tenant_policy | enum(`approval`,`free`) | 備品ごとに設定 |
| deleted_at | timestamptz NULL | 論理削除（既存予約は保持） |
| created_at / updated_at | timestamptz | |

#### `reservations`
| column | type | note |
|---|---|---|
| id | uuid PK | |
| equipment_id | uuid FK | |
| reserver_user_id | uuid FK→users | |
| reserver_tenant_id | uuid FK→tenants | 他テナント予約時は所有と異なる |
| task_id | uuid FK→tasks NULL | Task由来の場合 |
| source_assignment_id | uuid FK→task_assignment_equipments NULL | 1対1 |
| start_at / end_at | timestamptz | UTC |
| status | enum(`pending`,`confirmed`,`rejected`,`cancelled`) | 承認制/自由/自テナントで遷移が変わる |
| note | text | |
| created_at / updated_at | timestamptz | |
| EXCLUDE (equipment_id WITH =, tstzrange(start_at,end_at) WITH &&) WHERE status='confirmed' | 重複予約を防止 |

### 1.2 データ整合ルール（アプリ層）

#### Task と Schedule / Reservation の同期

- **Task の assignments が追加/削除** → schedule / reservation を作成/削除
- **Task の期間を変更**:
  - assignment 側の `start_at/end_at` が NULL（Task期間を継承）の場合 → 紐づく schedule/reservation も追随
  - assignment 側に個別の期間が設定されている場合 → **保持**（個別調整は尊重される）
- **Task 由来の Schedule の編集ルール**:
  - `title` / `description` は Task 側からのみ編集可（Task を正とする）
  - 個別の開始時刻調整はAssignment側で行う（assignment を PATCH → schedule が再計算される）
  - ユーザーが自分の schedule 画面で直接編集はできない

#### 予約承認の競合処理

- `EXCLUDE` 制約は `status='confirmed'` のみ対象 → 同時間帯に `pending` が複数存在しうる
- Admin が `approve` するときは **トランザクション内で再度重複チェック**を行い、
  既に他の予約が confirmed なら 409 Conflict を返す
- その際、却下しきれなかった同時間帯の他 pending 予約は **UI に「他の承認により要再検討」フラグ**を表示

#### 自テナント / 他テナント 予約の遷移

| 起点 | 初期 status |
|---|---|
| 自テナント内予約 | `confirmed` |
| 他テナント予約 `cross_tenant_policy=free` | `confirmed` |
| 他テナント予約 `cross_tenant_policy=approval` | `pending` → 所有テナント Admin が `confirmed` or `rejected` |

#### 可視性フィルタ

- 予定取得時の可視性制御は、Postgres の VIEW または アプリ層のクエリビルダで統一
- **他テナントからの公開備品閲覧時**:
  - 予約スロットの「空き / 使用中」のみ開示
  - 予約者名・note・紐づく Task 情報は**開示しない**
  - 自分自身の他テナント予約は表示（参照元テナント情報を含む）

#### タイムゾーン方針

- **保存**: すべて UTC (`timestamptz`)
- **表示**:
  - 自テナント内: ユーザーの `users.timezone` > `tenants.default_timezone`
  - 他テナント備品の予約画面: 所有テナントの `default_timezone` と自分の TZ を併記
- **入力**: クライアント側で現在のTZをUTCに変換して送信

#### 論理削除 / 監査

- `tasks`, `schedules`, `equipments` は `deleted_at` による論理削除
- `reservations` は削除せず `status=cancelled`
- `tenant_members` は除名時 `status=removed, removed_at=now()`
- 主要テーブルは `created_by`, `updated_by` を保持

#### 認可サマリ（タスクの edit 権限）

以下のいずれかに該当すれば edit 可：
1. `tenant_members.tenant_role` が `owner` または `admin`
2. `tasks.created_by` と一致（＝作成者）
3. `task_visibilities` に `permission='edit'` のエントリが該当（user / group / job_title のいずれか）

---

## 2. 画面一覧・画面遷移

### 2.1 画面カテゴリ

| # | 画面 | 主な用途 | 主利用者 |
|---|---|---|---|
| 1 | Login / Signup | 認証 | 全員 |
| 2 | Tenant Switcher | 複数テナント所属時の切替 | 全員 |
| 3 | Dashboard | 今日の自分の予定・未承認備品予約など | 全員 |
| 4 | **Calendar** | 月/2週/週ビュー、グループ・職制フィルタ | 全員（中心画面） |
| 5 | Schedule Modal | 予定の作成/編集/削除 | 全員 |
| 6 | Task List | 業務一覧・絞込・検索 | 全員 |
| 7 | Task Detail / Edit | 業務編集・メンバー/備品アサイン・公開範囲 | 作成者/Admin |
| 8 | Equipment List | 備品一覧・在庫状況 | 全員 |
| 9 | Equipment Detail | 備品の予約カレンダー・予約作成 | 全員 |
| 10 | Cross-Tenant Equipment Browser | 他テナント公開備品の検索・予約 | 全員 |
| 11 | Reservation Approvals | 承認待ち予約の承認/却下 | 所有テナントAdmin |
| 12 | Member Management | メンバー招待・グループ・職制タグ付与 | Admin |
| 13 | Group Management | グループCRUD | Admin |
| 14 | Job Title Management | 職制CRUD | Admin |
| 15 | Tenant Settings | テナント情報・プラン | Owner/Admin |

### 2.2 画面遷移（主要フロー）

```mermaid
flowchart TD
    Login --> TenantSwitcher
    TenantSwitcher --> Dashboard
    Dashboard --> Calendar
    Dashboard --> TaskList
    Dashboard --> EquipmentList
    Dashboard --> ReservationApprovals

    Calendar -->|予定クリック| ScheduleModal
    Calendar -->|業務クリック| TaskDetail
    Calendar -->|新規予定| ScheduleModal
    Calendar -->|新規業務| TaskDetail

    TaskList --> TaskDetail
    TaskDetail -->|アサイン編集| TaskDetail
    TaskDetail -.自動連動.-> Calendar
    TaskDetail -.自動連動.-> EquipmentDetail

    EquipmentList --> EquipmentDetail
    EquipmentList --> CrossTenantBrowser
    CrossTenantBrowser --> EquipmentDetail
    EquipmentDetail --> ReservationApprovals

    Dashboard --> MemberMgmt
    MemberMgmt --> GroupMgmt
    MemberMgmt --> JobTitleMgmt
    Dashboard --> TenantSettings
```

### 2.3 Calendar 画面の仕様（最重要）

- **期間切替**: 月 / 2週 / 週 / カスタム範囲（既定=月）
- **フィルタ**（複数同時）:
  - スコープ: 自分 / 特定Group / 複数Group / 組織全体
  - 職制タグ: 複数選択（OR）
  - 種別: 個人予定 / 業務由来 / 備品予約
- **表示モード**: 人別レーン（Y=メンバー, X=日時） / グループサマリ / カレンダー形式
- **クリック**:
  - 空白 → 予定作成モーダル
  - 既存予定 → 予定 or Task 詳細
- **規模想定**: 月80人×30件=2,400件/テナント/月。仮想スクロール + サーバー側日時範囲絞込で対応。

---

## 3. API スケッチ

REST / tRPC いずれでも実装可能。以下は REST 形式で表現。
テナント境界は URL に含め、認可ミドルウェアで `tenant_members` を検証。

### 3.1 認証・テナント

| Method | Path | 用途 |
|---|---|---|
| POST | `/api/auth/signup` | サインアップ |
| POST | `/api/auth/login` | ログイン |
| POST | `/api/auth/logout` | ログアウト |
| GET  | `/api/me` | ログインユーザー情報 |
| GET  | `/api/me/tenants` | 自分が所属するテナント一覧 |
| POST | `/api/tenants` | テナント作成 |
| GET  | `/api/tenants/:tenantId` | テナント情報 |
| PATCH| `/api/tenants/:tenantId` | テナント設定更新（Owner/Admin） |

### 3.2 メンバー / グループ / 職制

| Method | Path | 備考 |
|---|---|---|
| GET   | `/api/tenants/:tenantId/members` | 一覧（Group/JobTitleで絞込） |
| POST  | `/api/tenants/:tenantId/members/invite` | 招待 |
| PATCH | `/api/tenants/:tenantId/members/:memberId` | グループ変更、職制タグ付与 |
| DELETE| `/api/tenants/:tenantId/members/:memberId` | 除名 |
| GET/POST/PATCH/DELETE | `/api/tenants/:tenantId/groups[...]` | グループCRUD |
| GET/POST/PATCH/DELETE | `/api/tenants/:tenantId/job-titles[...]` | 職制CRUD |

### 3.3 予定 (Schedules)

| Method | Path | 備考 |
|---|---|---|
| GET   | `/api/tenants/:tenantId/schedules` | `?from=&to=&groupIds=&jobTitleIds=&memberIds=&kind=` 範囲クエリ、pagination無し |
| POST  | `/api/tenants/:tenantId/schedules` | 個人予定作成（source_type=personal）。`recurrence_rule` 対応 |
| PATCH | `/api/tenants/:tenantId/schedules/:id` | 編集（source_type=task は拒否 → 409、Task/Assignment側で操作） |
| DELETE| `/api/tenants/:tenantId/schedules/:id` | 論理削除（deleted_at） |
| POST  | `/api/tenants/:tenantId/schedules/:id/exceptions` | 繰り返し予定の特定回を上書き（recurrence_parent_id） |

### 3.4 業務 (Tasks)

| Method | Path | 備考 |
|---|---|---|
| GET   | `/api/tenants/:tenantId/tasks` | 可視性で絞られた一覧 |
| POST  | `/api/tenants/:tenantId/tasks` | 作成（body に assignments, visibilities 同梱可） |
| GET   | `/api/tenants/:tenantId/tasks/:id` | 詳細 |
| PATCH | `/api/tenants/:tenantId/tasks/:id` | 更新（時間変更で関連schedule/reservationも同期） |
| DELETE| `/api/tenants/:tenantId/tasks/:id` | 削除（関連自動削除） |
| POST  | `/api/tenants/:tenantId/tasks/:id/assignments/members` | メンバー追加 |
| DELETE| `/api/tenants/:tenantId/tasks/:id/assignments/members/:assignmentId` | メンバー解除 |
| POST  | `/api/tenants/:tenantId/tasks/:id/assignments/equipments` | 備品アサイン（予約作成） |
| DELETE| `/api/tenants/:tenantId/tasks/:id/assignments/equipments/:assignmentId` | 解除 |
| PUT   | `/api/tenants/:tenantId/tasks/:id/visibilities` | 公開範囲一括更新 |

### 3.5 備品 (Equipment) / 予約 (Reservation)

| Method | Path | 備考 |
|---|---|---|
| GET/POST/PATCH/DELETE | `/api/tenants/:tenantId/equipments[...]` | 備品CRUD（share_scope, cross_tenant_policy含む） |
| GET   | `/api/tenants/:tenantId/equipments/:id/reservations` | `?from=&to=` |
| POST  | `/api/tenants/:tenantId/equipments/:id/reservations` | 単独予約（Task外） |
| PATCH | `/api/tenants/:tenantId/reservations/:id` | 編集（重複チェック） |
| DELETE| `/api/tenants/:tenantId/reservations/:id` | 取消 |
| POST  | `/api/tenants/:tenantId/reservations/:id/approve` | 承認（Admin）。**トランザクション内で重複再チェック、衝突時409** |
| POST  | `/api/tenants/:tenantId/reservations/:id/reject`  | 却下（Admin） |
| GET   | `/api/public-equipments` | 他テナント公開備品の検索 |
| GET   | `/api/public-equipments/:id/availability` | 時間帯の空き状況のみ（予約者情報は含まない） |
| POST  | `/api/public-equipments/:id/reservations` | 他テナント備品の予約（policyに応じpending/confirmed） |
| GET   | `/api/me/outgoing-reservations` | 自分が他テナント備品に出した予約一覧（status含む） |

### 3.6 共通レスポンス形

```jsonc
// GET /api/tenants/:tid/schedules 例
{
  "items": [
    {
      "id": "uuid",
      "title": "要件定義MTG",
      "ownerMemberId": "uuid",
      "startAt": "2026-04-20T09:00:00Z",   // UTC
      "endAt":   "2026-04-20T10:30:00Z",
      "durationType": "timed",              // timed | half_day | all_day
      "halfDaySlot": null,
      "sourceType": "task",
      "sourceTaskId": "uuid",
      "visibility": "tenant",
      "recurrenceRule": null,
      "editable": false                     // task由来は読み取り専用
    }
  ]
  // from/to 範囲クエリのためページネーションなし
}
```

### 3.7 認可方針（全APIに適用）

- **認証方式（MVP）**: httpOnly cookie によるセッション認証。将来 OAuth/SSO を追加可能な `auth_provider` カラムを用意済み
- **テナント検証**: `tenantId` に対して `tenant_members.status = 'active'` のレコードが必須
- 操作ごとの要求ロール:
  - マスタ系（groups, job_titles, members, tenant settings）: `owner|admin`
  - schedules: 本人 or Admin（他人の予定は view のみ、visibility順守）
  - tasks: §1.2「認可サマリ」参照（owner/admin/作成者/`task_visibilities`）
  - reservations: 予約者本人 or Admin、他テナント予約の承認は所有テナントAdmin

---

## 4. 決定事項 / 保留事項

### 4.1 本設計で決定した方針

- タイムゾーン: 保存=UTC、表示=ユーザーTZ（未設定時はテナント既定TZ）
- 論理削除: tasks/schedules/equipments は `deleted_at`、reservations は `status=cancelled`
- メンバー離脱: `tenant_members.status=removed`（物理削除しない）
- 繰り返し予定: iCal RRULE 文字列 + 例外インスタンス（`recurrence_parent_id`）
- Task 由来 Schedule の編集: Task/Assignment 側からのみ編集可
- 予約承認の競合: approve トランザクション内で再チェック、409 で返す
- 他テナント公開備品の閲覧: 空き状況のみ、予約者詳細は秘匿
- 認証: MVP では httpOnly cookie のセッション方式

### 4.2 保留（MVP では仮決定、Phase 2 以降で見直し）

1. **技術スタック**（Next.js＋Postgres＋Prisma を仮推奨）
2. **リアルタイム同期**（MVP はポーリング or SWR、共同編集は Phase 3）
3. **通知**（Phase 3 / メール → Web Push → 他）
4. **カレンダーUIライブラリ**（FullCalendar を仮推奨、自作の自由度と比較要）
5. **添付ファイル・コメント**（Phase 2 以降）
6. **監査ログテーブル**（MVP は created_by/updated_by のみ、専用テーブルは Phase 3）

---

## 5. 次のステップ

- 技術スタックの確定（Next.js＋Postgres＋Prisma で良いか）
- スキャフォールド作成（DBスキーマ、認証、最小カレンダー画面）
- Phase 1 のタスク分解と見積もり
