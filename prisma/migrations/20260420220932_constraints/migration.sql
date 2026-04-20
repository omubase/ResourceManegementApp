-- Required extensions
CREATE EXTENSION IF NOT EXISTS citext;
CREATE EXTENSION IF NOT EXISTS btree_gist;

-- Prevent overlapping confirmed reservations per equipment
ALTER TABLE "reservations"
  ADD CONSTRAINT "reservations_no_overlap_confirmed"
  EXCLUDE USING gist (
    "equipment_id" WITH =,
    tstzrange("start_at", "end_at", '[)') WITH &&
  )
  WHERE ("status" = 'confirmed');

-- Schedules: half_day_slot must be set iff duration_type = 'half_day'
ALTER TABLE "schedules"
  ADD CONSTRAINT "schedules_half_day_slot_consistency"
  CHECK (
    ("duration_type" = 'half_day' AND "half_day_slot" IS NOT NULL)
    OR
    ("duration_type" <> 'half_day' AND "half_day_slot" IS NULL)
  );

-- Schedules: end_at must be after start_at
ALTER TABLE "schedules"
  ADD CONSTRAINT "schedules_time_order" CHECK ("end_at" > "start_at");

ALTER TABLE "tasks"
  ADD CONSTRAINT "tasks_time_order" CHECK ("end_at" > "start_at");

ALTER TABLE "reservations"
  ADD CONSTRAINT "reservations_time_order" CHECK ("end_at" > "start_at");
