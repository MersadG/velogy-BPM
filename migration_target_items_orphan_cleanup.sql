-- ============================================================================
-- Migration: keep target_items in sync with Process Collection — when a
-- sub-process/step/task/work_instruction is deleted there, remove it from
-- any Process Mapping it was pulled into as well.
--
-- target_items.source_item_a_id/source_item_b_id are plain uuids, not real
-- foreign keys (which table they point into depends on `level`) — see
-- migration_target_build.sql's own note on this. That means Postgres never
-- cascades a delete of a subprocess/step/task/work_instruction into any
-- target_items row that references it: the mapping just keeps showing a
-- stale "Merged"/"Adopted from X" badge and the old cached name forever,
-- even after the source item is long gone from Process Collection.
--
-- Fix, in two parts:
--   1) A trigger on each of the four source tables that, on delete, clears
--      the matching source_item_a_id/b_id on any target_items row that
--      referenced it, then removes any of those SAME rows that are left
--      with no measure on either side — a target_item that came from
--      Collection but no longer maps to anything real there shouldn't
--      keep existing. This fires regardless of whether the row was deleted
--      directly (removeSubprocess() etc. in index.html) or cascaded from
--      deleting a whole process/company, so no client-side code changes.
--   2) A one-time cleanup pass for target_items that are ALREADY orphaned
--      from deletions that happened before this migration ran.
--
-- A target_item that still has a measure on the OTHER side is NOT removed —
-- it demotes from "Merged" to "Adopted from [the side that's still real]"
-- (deriveTargetItemStatus() in index.html already derives that purely from
-- which source ids are present), since that side's measure genuinely still
-- exists in Collection. A manually-added "New" item (never had a source on
-- either side to begin with) is never touched by this — it wasn't pulled
-- from Collection, so there's nothing there for it to go out of sync with.
-- Removing a target_item cascades (via its own real FKs) to anything built
-- under it at deeper levels and to any build_completions scoped to it.
-- Run this once in the Supabase SQL editor (Project → SQL Editor → New query).
-- ============================================================================

create or replace function cleanup_target_item_links()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  affected_ids uuid[];
begin
  with updated_a as (
    update target_items set source_item_a_id = null
    where source_item_a_id = old.id
    returning id
  ), updated_b as (
    update target_items set source_item_b_id = null
    where source_item_b_id = old.id
    returning id
  )
  select array_agg(id) into affected_ids
  from (select id from updated_a union select id from updated_b) x;

  if affected_ids is not null then
    delete from target_items
    where id = any(affected_ids)
      and source_item_a_id is null
      and source_item_b_id is null;
  end if;

  return old;
end;
$$;

drop trigger if exists trg_cleanup_target_items_subprocesses on subprocesses;
create trigger trg_cleanup_target_items_subprocesses
  after delete on subprocesses
  for each row execute function cleanup_target_item_links();

drop trigger if exists trg_cleanup_target_items_steps on steps;
create trigger trg_cleanup_target_items_steps
  after delete on steps
  for each row execute function cleanup_target_item_links();

drop trigger if exists trg_cleanup_target_items_tasks on tasks;
create trigger trg_cleanup_target_items_tasks
  after delete on tasks
  for each row execute function cleanup_target_item_links();

drop trigger if exists trg_cleanup_target_items_work_instructions on work_instructions;
create trigger trg_cleanup_target_items_work_instructions
  after delete on work_instructions
  for each row execute function cleanup_target_item_links();

-- One-time retroactive cleanup: unlink any target_items row whose
-- source_item_a_id/b_id no longer resolves to a real row (matched against
-- the table for that row's own level), then remove any of those SAME rows
-- left with no measure on either side. Tracked per-statement in `touched`
-- so this only ever removes rows this pass actually unlinked — never a
-- pre-existing, legitimately sourceless "New" item.
do $$
declare
  touched uuid[] := '{}';
  found uuid[];
begin
  select array_agg(id) into found from target_items t
    where t.source_item_a_id is not null and t.level = 'l2'
      and not exists (select 1 from subprocesses s where s.id = t.source_item_a_id);
  touched := touched || coalesce(found, '{}');
  update target_items t set source_item_a_id = null
    where t.source_item_a_id is not null and t.level = 'l2'
      and not exists (select 1 from subprocesses s where s.id = t.source_item_a_id);

  select array_agg(id) into found from target_items t
    where t.source_item_b_id is not null and t.level = 'l2'
      and not exists (select 1 from subprocesses s where s.id = t.source_item_b_id);
  touched := touched || coalesce(found, '{}');
  update target_items t set source_item_b_id = null
    where t.source_item_b_id is not null and t.level = 'l2'
      and not exists (select 1 from subprocesses s where s.id = t.source_item_b_id);

  select array_agg(id) into found from target_items t
    where t.source_item_a_id is not null and t.level = 'l3'
      and not exists (select 1 from steps s where s.id = t.source_item_a_id);
  touched := touched || coalesce(found, '{}');
  update target_items t set source_item_a_id = null
    where t.source_item_a_id is not null and t.level = 'l3'
      and not exists (select 1 from steps s where s.id = t.source_item_a_id);

  select array_agg(id) into found from target_items t
    where t.source_item_b_id is not null and t.level = 'l3'
      and not exists (select 1 from steps s where s.id = t.source_item_b_id);
  touched := touched || coalesce(found, '{}');
  update target_items t set source_item_b_id = null
    where t.source_item_b_id is not null and t.level = 'l3'
      and not exists (select 1 from steps s where s.id = t.source_item_b_id);

  select array_agg(id) into found from target_items t
    where t.source_item_a_id is not null and t.level = 'l4'
      and not exists (select 1 from tasks s where s.id = t.source_item_a_id);
  touched := touched || coalesce(found, '{}');
  update target_items t set source_item_a_id = null
    where t.source_item_a_id is not null and t.level = 'l4'
      and not exists (select 1 from tasks s where s.id = t.source_item_a_id);

  select array_agg(id) into found from target_items t
    where t.source_item_b_id is not null and t.level = 'l4'
      and not exists (select 1 from tasks s where s.id = t.source_item_b_id);
  touched := touched || coalesce(found, '{}');
  update target_items t set source_item_b_id = null
    where t.source_item_b_id is not null and t.level = 'l4'
      and not exists (select 1 from tasks s where s.id = t.source_item_b_id);

  select array_agg(id) into found from target_items t
    where t.source_item_a_id is not null and t.level = 'l5'
      and not exists (select 1 from work_instructions s where s.id = t.source_item_a_id);
  touched := touched || coalesce(found, '{}');
  update target_items t set source_item_a_id = null
    where t.source_item_a_id is not null and t.level = 'l5'
      and not exists (select 1 from work_instructions s where s.id = t.source_item_a_id);

  select array_agg(id) into found from target_items t
    where t.source_item_b_id is not null and t.level = 'l5'
      and not exists (select 1 from work_instructions s where s.id = t.source_item_b_id);
  touched := touched || coalesce(found, '{}');
  update target_items t set source_item_b_id = null
    where t.source_item_b_id is not null and t.level = 'l5'
      and not exists (select 1 from work_instructions s where s.id = t.source_item_b_id);

  delete from target_items
  where id = any(touched)
    and source_item_a_id is null
    and source_item_b_id is null;
end $$;
