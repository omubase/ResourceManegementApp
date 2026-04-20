-- Required extensions (must run before citext columns)
CREATE EXTENSION IF NOT EXISTS citext;

-- CreateEnum
CREATE TYPE "TenantRole" AS ENUM ('owner', 'admin', 'member', 'guest');

-- CreateEnum
CREATE TYPE "MemberStatus" AS ENUM ('active', 'invited', 'suspended', 'removed');

-- CreateEnum
CREATE TYPE "DurationType" AS ENUM ('timed', 'half_day', 'all_day');

-- CreateEnum
CREATE TYPE "HalfDaySlot" AS ENUM ('am', 'pm');

-- CreateEnum
CREATE TYPE "ScheduleSource" AS ENUM ('personal', 'task');

-- CreateEnum
CREATE TYPE "ScheduleVisibility" AS ENUM ('tenant', 'group', 'private');

-- CreateEnum
CREATE TYPE "TaskVisibilityType" AS ENUM ('tenant', 'restricted');

-- CreateEnum
CREATE TYPE "VisibilitySubjectType" AS ENUM ('group', 'job_title', 'user');

-- CreateEnum
CREATE TYPE "VisibilityPermission" AS ENUM ('view', 'edit');

-- CreateEnum
CREATE TYPE "ShareScope" AS ENUM ('tenant_only', 'public');

-- CreateEnum
CREATE TYPE "CrossTenantPolicy" AS ENUM ('approval', 'free');

-- CreateEnum
CREATE TYPE "ReservationStatus" AS ENUM ('pending', 'confirmed', 'rejected', 'cancelled');

-- CreateTable
CREATE TABLE "tenants" (
    "id" UUID NOT NULL,
    "name" TEXT NOT NULL,
    "plan" TEXT NOT NULL DEFAULT 'free',
    "default_timezone" TEXT NOT NULL DEFAULT 'Asia/Tokyo',
    "settings" JSONB NOT NULL DEFAULT '{}',
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL,

    CONSTRAINT "tenants_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "users" (
    "id" UUID NOT NULL,
    "email" CITEXT NOT NULL,
    "name" TEXT NOT NULL,
    "timezone" TEXT,
    "auth_provider" TEXT NOT NULL DEFAULT 'email',
    "password_hash" TEXT,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL,

    CONSTRAINT "users_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "tenant_members" (
    "id" UUID NOT NULL,
    "tenant_id" UUID NOT NULL,
    "user_id" UUID NOT NULL,
    "group_id" UUID,
    "tenant_role" "TenantRole" NOT NULL,
    "status" "MemberStatus" NOT NULL DEFAULT 'active',
    "removed_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL,

    CONSTRAINT "tenant_members_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "groups" (
    "id" UUID NOT NULL,
    "tenant_id" UUID NOT NULL,
    "name" TEXT NOT NULL,
    "sort_order" INTEGER NOT NULL DEFAULT 0,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL,

    CONSTRAINT "groups_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "job_titles" (
    "id" UUID NOT NULL,
    "tenant_id" UUID NOT NULL,
    "name" TEXT NOT NULL,
    "color" TEXT,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL,

    CONSTRAINT "job_titles_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "user_job_titles" (
    "tenant_member_id" UUID NOT NULL,
    "job_title_id" UUID NOT NULL,

    CONSTRAINT "user_job_titles_pkey" PRIMARY KEY ("tenant_member_id","job_title_id")
);

-- CreateTable
CREATE TABLE "schedules" (
    "id" UUID NOT NULL,
    "tenant_id" UUID NOT NULL,
    "owner_member_id" UUID NOT NULL,
    "title" TEXT NOT NULL,
    "description" TEXT,
    "duration_type" "DurationType" NOT NULL,
    "start_at" TIMESTAMPTZ(6) NOT NULL,
    "end_at" TIMESTAMPTZ(6) NOT NULL,
    "half_day_slot" "HalfDaySlot",
    "source_type" "ScheduleSource" NOT NULL DEFAULT 'personal',
    "source_task_id" UUID,
    "source_assignment_id" UUID,
    "visibility" "ScheduleVisibility" NOT NULL DEFAULT 'tenant',
    "recurrence_rule" TEXT,
    "recurrence_parent_id" UUID,
    "original_start_at" TIMESTAMPTZ(6),
    "created_by" UUID NOT NULL,
    "updated_by" UUID NOT NULL,
    "deleted_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL,

    CONSTRAINT "schedules_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "tasks" (
    "id" UUID NOT NULL,
    "tenant_id" UUID NOT NULL,
    "title" TEXT NOT NULL,
    "description" TEXT,
    "start_at" TIMESTAMPTZ(6) NOT NULL,
    "end_at" TIMESTAMPTZ(6) NOT NULL,
    "all_day" BOOLEAN NOT NULL DEFAULT false,
    "visibility_type" "TaskVisibilityType" NOT NULL DEFAULT 'tenant',
    "created_by" UUID NOT NULL,
    "updated_by" UUID NOT NULL,
    "deleted_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL,

    CONSTRAINT "tasks_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "task_visibilities" (
    "id" UUID NOT NULL,
    "task_id" UUID NOT NULL,
    "subject_type" "VisibilitySubjectType" NOT NULL,
    "subject_id" UUID NOT NULL,
    "permission" "VisibilityPermission" NOT NULL,

    CONSTRAINT "task_visibilities_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "task_assignment_members" (
    "id" UUID NOT NULL,
    "task_id" UUID NOT NULL,
    "member_id" UUID NOT NULL,
    "start_at" TIMESTAMPTZ(6),
    "end_at" TIMESTAMPTZ(6),
    "duration_type" "DurationType",
    "half_day_slot" "HalfDaySlot",
    "schedule_id" UUID,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL,

    CONSTRAINT "task_assignment_members_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "task_assignment_equipments" (
    "id" UUID NOT NULL,
    "task_id" UUID NOT NULL,
    "equipment_id" UUID NOT NULL,
    "start_at" TIMESTAMPTZ(6),
    "end_at" TIMESTAMPTZ(6),
    "reservation_id" UUID,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL,

    CONSTRAINT "task_assignment_equipments_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "equipments" (
    "id" UUID NOT NULL,
    "tenant_id" UUID NOT NULL,
    "name" TEXT NOT NULL,
    "category" TEXT,
    "location" TEXT,
    "share_scope" "ShareScope" NOT NULL DEFAULT 'tenant_only',
    "cross_tenant_policy" "CrossTenantPolicy" NOT NULL DEFAULT 'approval',
    "deleted_at" TIMESTAMPTZ(6),
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL,

    CONSTRAINT "equipments_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "reservations" (
    "id" UUID NOT NULL,
    "equipment_id" UUID NOT NULL,
    "reserver_user_id" UUID NOT NULL,
    "reserver_tenant_id" UUID NOT NULL,
    "task_id" UUID,
    "source_assignment_id" UUID,
    "start_at" TIMESTAMPTZ(6) NOT NULL,
    "end_at" TIMESTAMPTZ(6) NOT NULL,
    "status" "ReservationStatus" NOT NULL DEFAULT 'pending',
    "note" TEXT,
    "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(6) NOT NULL,

    CONSTRAINT "reservations_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX "users_email_key" ON "users"("email");

-- CreateIndex
CREATE INDEX "tenant_members_tenant_id_status_idx" ON "tenant_members"("tenant_id", "status");

-- CreateIndex
CREATE UNIQUE INDEX "tenant_members_tenant_id_user_id_key" ON "tenant_members"("tenant_id", "user_id");

-- CreateIndex
CREATE INDEX "groups_tenant_id_idx" ON "groups"("tenant_id");

-- CreateIndex
CREATE INDEX "job_titles_tenant_id_idx" ON "job_titles"("tenant_id");

-- CreateIndex
CREATE UNIQUE INDEX "schedules_source_assignment_id_key" ON "schedules"("source_assignment_id");

-- CreateIndex
CREATE INDEX "schedules_tenant_id_owner_member_id_start_at_idx" ON "schedules"("tenant_id", "owner_member_id", "start_at");

-- CreateIndex
CREATE INDEX "schedules_tenant_id_start_at_end_at_idx" ON "schedules"("tenant_id", "start_at", "end_at");

-- CreateIndex
CREATE INDEX "tasks_tenant_id_start_at_idx" ON "tasks"("tenant_id", "start_at");

-- CreateIndex
CREATE INDEX "task_visibilities_subject_type_subject_id_idx" ON "task_visibilities"("subject_type", "subject_id");

-- CreateIndex
CREATE UNIQUE INDEX "task_visibilities_task_id_subject_type_subject_id_permissio_key" ON "task_visibilities"("task_id", "subject_type", "subject_id", "permission");

-- CreateIndex
CREATE UNIQUE INDEX "task_assignment_members_schedule_id_key" ON "task_assignment_members"("schedule_id");

-- CreateIndex
CREATE UNIQUE INDEX "task_assignment_members_task_id_member_id_key" ON "task_assignment_members"("task_id", "member_id");

-- CreateIndex
CREATE UNIQUE INDEX "task_assignment_equipments_reservation_id_key" ON "task_assignment_equipments"("reservation_id");

-- CreateIndex
CREATE UNIQUE INDEX "task_assignment_equipments_task_id_equipment_id_key" ON "task_assignment_equipments"("task_id", "equipment_id");

-- CreateIndex
CREATE INDEX "equipments_tenant_id_share_scope_idx" ON "equipments"("tenant_id", "share_scope");

-- CreateIndex
CREATE UNIQUE INDEX "reservations_source_assignment_id_key" ON "reservations"("source_assignment_id");

-- CreateIndex
CREATE INDEX "reservations_equipment_id_start_at_end_at_idx" ON "reservations"("equipment_id", "start_at", "end_at");

-- CreateIndex
CREATE INDEX "reservations_reserver_tenant_id_status_idx" ON "reservations"("reserver_tenant_id", "status");

-- AddForeignKey
ALTER TABLE "tenant_members" ADD CONSTRAINT "tenant_members_tenant_id_fkey" FOREIGN KEY ("tenant_id") REFERENCES "tenants"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "tenant_members" ADD CONSTRAINT "tenant_members_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "users"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "tenant_members" ADD CONSTRAINT "tenant_members_group_id_fkey" FOREIGN KEY ("group_id") REFERENCES "groups"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "groups" ADD CONSTRAINT "groups_tenant_id_fkey" FOREIGN KEY ("tenant_id") REFERENCES "tenants"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "job_titles" ADD CONSTRAINT "job_titles_tenant_id_fkey" FOREIGN KEY ("tenant_id") REFERENCES "tenants"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "user_job_titles" ADD CONSTRAINT "user_job_titles_tenant_member_id_fkey" FOREIGN KEY ("tenant_member_id") REFERENCES "tenant_members"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "user_job_titles" ADD CONSTRAINT "user_job_titles_job_title_id_fkey" FOREIGN KEY ("job_title_id") REFERENCES "job_titles"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "schedules" ADD CONSTRAINT "schedules_tenant_id_fkey" FOREIGN KEY ("tenant_id") REFERENCES "tenants"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "schedules" ADD CONSTRAINT "schedules_owner_member_id_fkey" FOREIGN KEY ("owner_member_id") REFERENCES "tenant_members"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "schedules" ADD CONSTRAINT "schedules_source_task_id_fkey" FOREIGN KEY ("source_task_id") REFERENCES "tasks"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "schedules" ADD CONSTRAINT "schedules_source_assignment_id_fkey" FOREIGN KEY ("source_assignment_id") REFERENCES "task_assignment_members"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "schedules" ADD CONSTRAINT "schedules_recurrence_parent_id_fkey" FOREIGN KEY ("recurrence_parent_id") REFERENCES "schedules"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "schedules" ADD CONSTRAINT "schedules_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "schedules" ADD CONSTRAINT "schedules_updated_by_fkey" FOREIGN KEY ("updated_by") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "tasks" ADD CONSTRAINT "tasks_tenant_id_fkey" FOREIGN KEY ("tenant_id") REFERENCES "tenants"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "tasks" ADD CONSTRAINT "tasks_created_by_fkey" FOREIGN KEY ("created_by") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "tasks" ADD CONSTRAINT "tasks_updated_by_fkey" FOREIGN KEY ("updated_by") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "task_visibilities" ADD CONSTRAINT "task_visibilities_task_id_fkey" FOREIGN KEY ("task_id") REFERENCES "tasks"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "task_assignment_members" ADD CONSTRAINT "task_assignment_members_task_id_fkey" FOREIGN KEY ("task_id") REFERENCES "tasks"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "task_assignment_members" ADD CONSTRAINT "task_assignment_members_member_id_fkey" FOREIGN KEY ("member_id") REFERENCES "tenant_members"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "task_assignment_equipments" ADD CONSTRAINT "task_assignment_equipments_task_id_fkey" FOREIGN KEY ("task_id") REFERENCES "tasks"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "task_assignment_equipments" ADD CONSTRAINT "task_assignment_equipments_equipment_id_fkey" FOREIGN KEY ("equipment_id") REFERENCES "equipments"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "equipments" ADD CONSTRAINT "equipments_tenant_id_fkey" FOREIGN KEY ("tenant_id") REFERENCES "tenants"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "reservations" ADD CONSTRAINT "reservations_equipment_id_fkey" FOREIGN KEY ("equipment_id") REFERENCES "equipments"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "reservations" ADD CONSTRAINT "reservations_reserver_user_id_fkey" FOREIGN KEY ("reserver_user_id") REFERENCES "users"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "reservations" ADD CONSTRAINT "reservations_reserver_tenant_id_fkey" FOREIGN KEY ("reserver_tenant_id") REFERENCES "tenants"("id") ON DELETE RESTRICT ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "reservations" ADD CONSTRAINT "reservations_task_id_fkey" FOREIGN KEY ("task_id") REFERENCES "tasks"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "reservations" ADD CONSTRAINT "reservations_source_assignment_id_fkey" FOREIGN KEY ("source_assignment_id") REFERENCES "task_assignment_equipments"("id") ON DELETE SET NULL ON UPDATE CASCADE;
