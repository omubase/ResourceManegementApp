# 詳細設計 — 組織・業務・予定・備品 管理アプリ

要件整理: `/root/.claude/plans/1-8-10-30-cheerful-taco.md`

本書では ER図 / 画面一覧・画面遷移 / API スケッチ の3つをまとめる。
技術スタックは未確定だが、PostgreSQL＋ORM前提で命名は snake_case テーブル / camelCase フィールドで記述する。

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

    USER ||--o{ SCHEDULE : owns

    TASK ||--o{ TASK_ASSIGNMENT_MEMBER : assigns
    TASK ||--o{ TASK_ASSIGNMENT_EQUIPMENT : assigns
    TASK ||--o{ TASK_VISIBILITY : restricted_by

    TASK_ASSIGNMENT_MEMBER }o--|| USER : for
    TASK_ASSIGNMENT_MEMBER ||--|| SCHEDULE : generates

    TASK_ASSIGNMENT_EQUIPMENT }o--|| EQUIPMENT : for
    TASK_ASSIGNMENT_EQUIPMENT ||--|| RESERVATION : generates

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
| settings | jsonb | |
| created_at | timestamptz | |

#### `users`（グローバル。複数テナントに所属しうる）
| column | type | note |
|---|---|---|
| id | uuid PK | |
| email | citext UNIQUE | |
| name | text | |
| auth_provider | text | email/google/ms… |
| created_at | timestamptz | |

#### `tenant_members`（User × Tenant。1人=1グループ）
| column | type | note |
|---|---|---|
| id | uuid PK | |
| tenant_id | uuid FK→tenants | |
| user_id | uuid FK→users | |
| group_id | uuid FK→groups NULL | Owner/Admin等は未所属可 |
| tenant_role | enum(`owner`,`admin`,`member`,`guest`) | 権限区分 |
| status | enum(`active`,`invited`,`suspended`) | |
| UNIQUE (tenant_id, user_id) |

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
| owner_user_id | uuid FK→users | |
| title | text | |
| description | text | |
| start_at | timestamptz | |
| end_at | timestamptz | |
| all_day | bool | |
| half_day | enum(`am`,`pm`) NULL | all_day=true の時のみ使用 |
| source_type | enum(`personal`,`task`) | |
| source_task_id | uuid FK→tasks NULL | Task連動時 |
| visibility | enum(`tenant`,`group`,`private`) | |
| created_at / updated_at | timestamptz | |
| INDEX (tenant_id, owner_user_id, start_at) |

#### `tasks`（業務）
| column | type | note |
|---|---|---|
| id | uuid PK | |
| tenant_id | uuid FK | |
| title | text | |
| description | text | |
| start_at | timestamptz | |
| end_at | timestamptz | |
| all_day | bool | |
| visibility_type | enum(`tenant`,`restricted`) | |
| created_by | uuid FK→users | |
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
| user_id | uuid FK | |
| start_at / end_at | timestamptz | task の一部期間割当を許容 |
| all_day / half_day | — | |
| schedule_id | uuid FK→schedules | 自動生成された予定ID |

#### `task_assignment_equipments`
| column | type | note |
|---|---|---|
| id | uuid PK | |
| task_id | uuid FK | |
| equipment_id | uuid FK | |
| start_at / end_at | timestamptz | |
| reservation_id | uuid FK→reservations | 自動生成された予約ID |

#### `equipments`
| column | type | note |
|---|---|---|
| id | uuid PK | |
| tenant_id | uuid FK | 所有テナント |
| name / category / location | text | |
| share_scope | enum(`tenant_only`,`public`) | |
| cross_tenant_policy | enum(`approval`,`free`) | 備品ごとに設定 |
| created_at | timestamptz | |

#### `reservations`
| column | type | note |
|---|---|---|
| id | uuid PK | |
| equipment_id | uuid FK | |
| reserver_user_id | uuid FK→users | |
| reserver_tenant_id | uuid FK→tenants | 他テナント予約時は所有と異なる |
| task_id | uuid FK→tasks NULL | Task由来の場合 |
| start_at / end_at | timestamptz | |
| status | enum(`pending`,`confirmed`,`rejected`,`cancelled`) | 承認制/自由/自テナントで遷移が変わる |
| note | text | |
| EXCLUDE (equipment_id WITH =, tstzrange(start_at,end_at) WITH &&) WHERE status='confirmed' | 重複予約を防止 |

### 1.2 データ整合ルール（アプリ層）

- **Task の時間変更 → 紐づく schedules / reservations を同期更新**（`task_assignment_members.schedule_id` 経由で1対1）
- **Task の assignments が追加/削除** → schedule / reservation も作成/削除
- **自テナント予約** は即 `confirmed`
- **他テナント予約**:
  - `cross_tenant_policy = free` → 即 `confirmed`
  - `cross_tenant_policy = approval` → `pending` → 所有テナントAdminが `confirmed|rejected`
- **予定取得時の可視性フィルタ** はアプリ層 or DB関数で統一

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
| GET   | `/api/tenants/:tenantId/schedules` | `?from=&to=&groupIds=&jobTitleIds=&userIds=&kind=` |
| POST  | `/api/tenants/:tenantId/schedules` | 個人予定作成（source_type=personal） |
| PATCH | `/api/tenants/:tenantId/schedules/:id` | 編集（source_type=task は不可、Task側で操作） |
| DELETE| `/api/tenants/:tenantId/schedules/:id` | 削除 |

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
| POST  | `/api/tenants/:tenantId/reservations/:id/approve` | 承認（Admin） |
| POST  | `/api/tenants/:tenantId/reservations/:id/reject`  | 却下（Admin） |
| GET   | `/api/public-equipments` | 他テナント公開備品の検索 |
| POST  | `/api/public-equipments/:id/reservations` | 他テナント備品の予約（policyに応じpending/confirmed） |

### 3.6 共通レスポンス形

```jsonc
// GET /api/tenants/:tid/schedules 例
{
  "items": [
    {
      "id": "uuid",
      "title": "要件定義MTG",
      "ownerUserId": "uuid",
      "startAt": "2026-04-20T09:00:00Z",
      "endAt": "2026-04-20T10:30:00Z",
      "allDay": false,
      "halfDay": null,
      "sourceType": "task",
      "sourceTaskId": "uuid",
      "visibility": "tenant"
    }
  ],
  "nextCursor": null
}
```

### 3.7 認可方針（全APIに適用）

- `tenantId` の所属検証（`tenant_members.status = active`）
- 操作ごとの要求ロール:
  - マスタ系（groups, job_titles, members, tenant settings）: `owner|admin`
  - schedules: 本人 or Admin（他人の予定は view のみ、visibility順守）
  - tasks: 作成者 or Admin、`task_visibilities` で view/edit を制御
  - reservations: 予約者本人 or Admin、他テナント予約の承認は所有テナントAdmin

---

## 4. 未確定事項（実装着手前に決めたい）

1. **技術スタック**（Next.js＋Postgres＋Prisma を仮推奨）
2. **リアルタイム性**（共同編集まで必要か、ポーリングで十分か）
3. **通知**（Phase 3 / メール or Webプッシュ）
4. **カレンダーUIライブラリ**（FullCalendar / 自作）
5. **タイムゾーン方針**（保存=UTC、表示=テナントタイムゾーン or ユーザー設定）

---

## 5. 次のステップ

- 本設計のレビュー → 修正反映
- 技術スタックを確定
- スキャフォールド作成（DBスキーマ、認証、最小カレンダー画面）
