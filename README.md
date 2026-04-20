# Resource Management App

組織の業務・メンバー予定・備品を一元管理するためのアプリ（Phase 1 開発中）。

詳細設計: [`docs/design.md`](./docs/design.md)

## 技術スタック

- Next.js 15 (App Router)
- TypeScript
- PostgreSQL + Prisma
- Tailwind CSS

## セットアップ

```bash
pnpm install

# PostgreSQL を起動し、.env.example を参考に .env.local を用意
cp .env.example .env.local

# スキーマ適用 + 初期データ投入
pnpm db:migrate
pnpm db:seed

# 開発サーバー
pnpm dev
```

ブラウザで http://localhost:3000 を開くと、テナント/ユーザー/業務/備品の件数と簡易カレンダーが確認できます。

## スクリプト

| コマンド | 用途 |
|---|---|
| `pnpm dev` | 開発サーバー (Turbopack) |
| `pnpm build` | プロダクションビルド |
| `pnpm typecheck` | 型チェック |
| `pnpm lint` | ESLint |
| `pnpm db:migrate` | マイグレーション（dev） |
| `pnpm db:deploy` | マイグレーション（prod） |
| `pnpm db:seed` | 初期データ投入 |
| `pnpm db:studio` | Prisma Studio |

## ディレクトリ構成

```
src/
  app/          # Next.js App Router
  lib/          # 共通ユーティリティ（Prisma client 等）
prisma/
  schema.prisma # DB スキーマ
  seed.ts       # 初期データ
docs/
  design.md     # 詳細設計書
```
