import Link from "next/link";
import { prisma } from "@/lib/prisma";

export default async function Home() {
  const [tenantCount, userCount, taskCount, equipmentCount] = await Promise.all([
    prisma.tenant.count(),
    prisma.user.count(),
    prisma.task.count({ where: { deletedAt: null } }),
    prisma.equipment.count({ where: { deletedAt: null } }),
  ]);

  return (
    <main className="mx-auto max-w-5xl p-8">
      <h1 className="text-3xl font-bold">Resource Management App</h1>
      <p className="mt-2 text-slate-600">
        組織の業務・メンバー予定・備品を一元管理するためのアプリ。
      </p>

      <section className="mt-8 grid grid-cols-2 gap-4 sm:grid-cols-4">
        <Stat label="テナント" value={tenantCount} />
        <Stat label="ユーザー" value={userCount} />
        <Stat label="業務" value={taskCount} />
        <Stat label="備品" value={equipmentCount} />
      </section>

      <section className="mt-10">
        <h2 className="text-xl font-semibold">次のステップ</h2>
        <ul className="mt-3 list-disc pl-6 text-slate-700">
          <li>
            <Link className="text-blue-600 underline" href="/calendar">
              カレンダー
            </Link>{" "}
            — Phase 1 で実装予定
          </li>
          <li>設計: <code>docs/design.md</code></li>
        </ul>
      </section>
    </main>
  );
}

function Stat({ label, value }: { label: string; value: number }) {
  return (
    <div className="rounded-lg border border-slate-200 bg-white p-4 shadow-sm">
      <div className="text-sm text-slate-500">{label}</div>
      <div className="mt-1 text-2xl font-bold">{value}</div>
    </div>
  );
}
