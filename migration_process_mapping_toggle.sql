-- ============================================================================
-- Migration: a generic global app_settings table, seeded with a single
-- Phase-1 switch that gates access to Process Mapping for everyone — not
-- per-user or per-company. See index.html's Admin > "Process Mapping stage
-- access" tab for the UI, and openComparePicker()/fetchProcessMappingEnabled()
-- for where it's enforced client-side.
-- Run this once in the Supabase SQL editor (Project → SQL Editor → New query).
-- ============================================================================

create table if not exists app_settings (
  key text primary key,
  value boolean not null default false,
  updated_at timestamptz not null default now(),
  updated_by uuid references profiles(id)
);

insert into app_settings (key, value)
values ('process_mapping_enabled', false)
on conflict (key) do nothing;

alter table app_settings enable row level security;

-- Read for everyone (every user's client needs to know whether the stage is
-- open, same select-for-everyone/write-for-admin split used elsewhere, e.g.
-- migration_compare_view_access.sql).
drop policy if exists "app_settings_select_all" on app_settings;
create policy "app_settings_select_all"
  on app_settings for select to authenticated using (true);

drop policy if exists "app_settings_admin_write" on app_settings;
create policy "app_settings_admin_write"
  on app_settings for all to authenticated
  using ( exists (select 1 from profiles p where p.id = auth.uid() and p.role = 'admin') )
  with check ( exists (select 1 from profiles p where p.id = auth.uid() and p.role = 'admin') );
