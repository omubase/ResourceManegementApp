import Link from "next/link";
import { prisma } from "@/lib/prisma";

export default async function CalendarPage() {
  const now = new Date();
  const from = new Date(now.getFullYear(), now.getMonth(), 1);
  const to = new Date(now.getFullYear(), now.getMonth() + 1, 1);

  const schedules = await prisma.schedule.findMany({
    where: {
      deletedAt: null,
      startAt: { gte: from, lt: to },
    },
    include: {
      ownerMember: { include: { user: true, group: true } },
    },
    orderBy: { startAt: "asc" },
    take: 100,
  });

  return (
    <main className="mx-auto max-w-5xl p-8">
      <div className="flex items-center gap-4">
        <Link href="/" className="text-blue-600 underline">
          ← Home
        </Link>
        <h1 className="text-2xl font-bold">カレンダー (簡易)</h1>
      </div>
      <p className="mt-2 text-sm text-slate-600">
        {from.toLocaleDateString("ja-JP")} 〜 {to.toLocaleDateString("ja-JP")} の予定（最大100件）
      </p>

      <table className="mt-6 w-full border-collapse text-sm">
        <thead className="bg-slate-100 text-left">
          <tr>
            <th className="border p-2">日時</th>
            <th className="border p-2">タイトル</th>
            <th className="border p-2">担当</th>
            <th className="border p-2">グループ</th>
            <th className="border p-2">種別</th>
          </tr>
        </thead>
        <tbody>
          {schedules.length === 0 && (
            <tr>
              <td className="border p-4 text-center text-slate-500" colSpan={5}>
                予定がありません。seed を実行してください: <code>pnpm db:seed</code>
              </td>
            </tr>
          )}
          {schedules.map((s) => (
            <tr key={s.id}>
              <td className="border p-2">
                {s.startAt.toLocaleString("ja-JP", { timeZone: "Asia/Tokyo" })}
              </td>
              <td className="border p-2">{s.title}</td>
              <td className="border p-2">{s.ownerMember.user.name}</td>
              <td className="border p-2">{s.ownerMember.group?.name ?? "—"}</td>
              <td className="border p-2">{s.sourceType}</td>
            </tr>
          ))}
        </tbody>
      </table>

      <p className="mt-6 text-xs text-slate-500">
        ※ Phase 1 では月ビュー・フィルタ付き正式カレンダーに置き換え予定
      </p>
    </main>
  );
}
