-- ============================================================================
-- Migration: fix "JSON object requested, multiple (or no) rows returned"
-- when opening a Process Mapping build screen.
--
-- Root cause: build_completions never had a real uniqueness constraint.
-- migration_target_build.sql's own comment already flagged this as a known
-- gap for the root-scope case ("this is enforced in application code
-- instead of the database ... since the app already checks for an existing
-- row before inserting"). That check-then-insert in finishLevel() isn't
-- atomic, so two rapid clicks (or two admins finishing the same layer at
-- once) could each pass the "no existing row" check before either insert
-- lands, producing two build_completions rows for the same scope. From
-- then on, fetchBuildCompletion()'s .maybeSingle() — which tolerates zero
-- rows but not more than one — throws exactly this error every time that
-- scope loads.
--
-- Fix, in two parts:
--   1) One-time cleanup: for every (session, level, scope) that has more
--      than one build_completions row, keep the earliest and delete the
--      rest.
--   2) Two partial unique indexes (nested scopes use parent_target_item_id;
--      root scopes use l1_process_a_id/b_id instead, coalesced to a
--      sentinel so two NULLs there are still treated as a match — plain
--      NULL columns are otherwise never considered equal for uniqueness
--      purposes) so a duplicate can never be inserted again. finishLevel()
--      already handles a unique-violation gracefully (falls back to
--      fetching the existing row instead of showing a raw DB error).
-- Run this once in the Supabase SQL editor (Project → SQL Editor → New query).
-- ============================================================================

-- 1) Cleanup: nested scopes (parent_target_item_id is not null)
delete from build_completions a
using build_completions b
where a.parent_target_item_id is not null
  and b.parent_target_item_id is not null
  and a.session_id = b.session_id
  and a.level = b.level
  and a.parent_target_item_id = b.parent_target_item_id
  and (a.completed_at > b.completed_at or (a.completed_at = b.completed_at and a.id > b.id));

-- 1) Cleanup: root scopes (parent_target_item_id is null)
delete from build_completions a
using build_completions b
where a.parent_target_item_id is null
  and b.parent_target_item_id is null
  and a.session_id = b.session_id
  and a.level = b.level
  and coalesce(a.l1_process_a_id, '00000000-0000-0000-0000-000000000000') = coalesce(b.l1_process_a_id, '00000000-0000-0000-0000-000000000000')
  and coalesce(a.l1_process_b_id, '00000000-0000-0000-0000-000000000000') = coalesce(b.l1_process_b_id, '00000000-0000-0000-0000-000000000000')
  and (a.completed_at > b.completed_at or (a.completed_at = b.completed_at and a.id > b.id));

-- 2) Prevent future duplicates
drop index if exists build_completions_nested_uniq;
create unique index build_completions_nested_uniq
  on build_completions(session_id, level, parent_target_item_id)
  where parent_target_item_id is not null;

drop index if exists build_completions_root_uniq;
create unique index build_completions_root_uniq
  on build_completions(
    session_id, level,
    coalesce(l1_process_a_id, '00000000-0000-0000-0000-000000000000'),
    coalesce(l1_process_b_id, '00000000-0000-0000-0000-000000000000')
  )
  where parent_target_item_id is null;
