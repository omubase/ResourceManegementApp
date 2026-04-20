import { PrismaClient } from "@prisma/client";
import bcrypt from "bcryptjs";

const prisma = new PrismaClient();

async function main() {
  const passwordHash = await bcrypt.hash("password", 10);

  const tenant = await prisma.tenant.upsert({
    where: { id: "00000000-0000-0000-0000-000000000001" },
    update: {},
    create: {
      id: "00000000-0000-0000-0000-000000000001",
      name: "デモ組織",
      defaultTimezone: "Asia/Tokyo",
    },
  });

  const group1 = await prisma.group.upsert({
    where: { id: "00000000-0000-0000-0000-000000000101" },
    update: {},
    create: {
      id: "00000000-0000-0000-0000-000000000101",
      tenantId: tenant.id,
      name: "開発グループ",
      sortOrder: 1,
    },
  });

  const pmTitle = await prisma.jobTitle.upsert({
    where: { id: "00000000-0000-0000-0000-000000000201" },
    update: {},
    create: {
      id: "00000000-0000-0000-0000-000000000201",
      tenantId: tenant.id,
      name: "PM",
      color: "#3b82f6",
    },
  });

  const owner = await prisma.user.upsert({
    where: { email: "owner@example.com" },
    update: {},
    create: {
      email: "owner@example.com",
      name: "オーナー太郎",
      passwordHash,
    },
  });

  const member = await prisma.user.upsert({
    where: { email: "member@example.com" },
    update: {},
    create: {
      email: "member@example.com",
      name: "メンバー花子",
      passwordHash,
    },
  });

  const ownerMembership = await prisma.tenantMember.upsert({
    where: { tenantId_userId: { tenantId: tenant.id, userId: owner.id } },
    update: {},
    create: {
      tenantId: tenant.id,
      userId: owner.id,
      tenantRole: "owner",
      status: "active",
    },
  });

  const memberMembership = await prisma.tenantMember.upsert({
    where: { tenantId_userId: { tenantId: tenant.id, userId: member.id } },
    update: {},
    create: {
      tenantId: tenant.id,
      userId: member.id,
      groupId: group1.id,
      tenantRole: "member",
      status: "active",
    },
  });

  await prisma.userJobTitle.upsert({
    where: {
      tenantMemberId_jobTitleId: {
        tenantMemberId: memberMembership.id,
        jobTitleId: pmTitle.id,
      },
    },
    update: {},
    create: {
      tenantMemberId: memberMembership.id,
      jobTitleId: pmTitle.id,
    },
  });

  // サンプル予定
  await prisma.schedule.create({
    data: {
      tenantId: tenant.id,
      ownerMemberId: memberMembership.id,
      title: "キックオフMTG",
      durationType: "timed",
      startAt: new Date("2026-04-21T01:00:00Z"), // JST 10:00
      endAt: new Date("2026-04-21T02:00:00Z"),
      createdBy: owner.id,
      updatedBy: owner.id,
    },
  });

  // サンプル備品
  await prisma.equipment.create({
    data: {
      tenantId: tenant.id,
      name: "会議室A",
      category: "会議室",
      location: "3F",
      shareScope: "tenant_only",
      crossTenantPolicy: "approval",
    },
  });

  console.log("Seeded:", {
    tenant: tenant.id,
    owner: owner.email,
    member: member.email,
    ownerMembershipId: ownerMembership.id,
  });
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(async () => {
    await prisma.$disconnect();
  });
