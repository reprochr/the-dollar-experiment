-- The $1 Experiment — community features migration
-- Run once in Supabase SQL Editor after schema.sql has been applied.
-- Public users must never receive direct write access to private tables.
-- Registration and title moderation will be implemented through a protected Edge Function.

alter table private.participants
  add column if not exists invite_code text unique,
  add column if not exists referred_by_participant_id uuid
    references private.participants(id),
  add column if not exists custom_title text
    check (custom_title is null or char_length(btrim(custom_title)) between 1 and 28),
  add column if not exists custom_title_status text not null default 'none'
    check (custom_title_status in ('none', 'pending', 'approved', 'rejected'));

create index if not exists participants_referred_by_idx
  on private.participants (referred_by_participant_id);

create table if not exists private.community_goals (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(btrim(title)) between 1 and 80),
  description text not null default '',
  target_members bigint check (target_members is null or target_members > 0),
  target_amount_mxn_cents bigint
    check (target_amount_mxn_cents is null or target_amount_mxn_cents > 0),
  display_order integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  check (target_members is not null or target_amount_mxn_cents is not null)
);

alter table private.community_goals enable row level security;

revoke all on schema private from public, anon, authenticated;
revoke all on all tables in schema private from public, anon, authenticated;
revoke all on all sequences in schema private from public, anon, authenticated;

create or replace function public.get_public_community_stats()
returns table (
  member_count bigint,
  verified_total_mxn_cents bigint,
  goals jsonb
)
language sql
stable
security definer
set search_path = pg_catalog, private
as $$
  select
    (select count(*)::bigint from private.participants) as member_count,
    coalesce(
      (select sum(amount_mxn_cents)::bigint
       from private.verified_contributions),
      0
    ) as verified_total_mxn_cents,
    coalesce(
      (select jsonb_agg(
        jsonb_build_object(
          'title', g.title,
          'description', g.description,
          'target_members', g.target_members,
          'target_amount_mxn_cents', g.target_amount_mxn_cents,
          'display_order', g.display_order
        ) order by g.display_order, g.created_at
      )
      from private.community_goals g
      where g.is_active = true),
      '[]'::jsonb
    ) as goals;
$$;

revoke all on function public.get_public_community_stats() from public;
grant execute on function public.get_public_community_stats() to anon, authenticated;

comment on function public.get_public_community_stats() is
  'Returns aggregate community membership and verified fundraising totals plus active goal definitions. Does not expose member identities or individual contributions.';

-- Community goal examples are intentionally not inserted here.
-- The project owner should choose realistic goals before publishing them.
-- Invite codes are assigned by the trusted registration Edge Function.
-- Custom titles start as pending and must be moderated before public display.
-- Do not enable public INSERT/UPDATE policies on private tables.
 
-- Referral milestone: award a special title after five people join through a member's invite.
-- Count registered members, not link clicks. The registration Edge Function must set
-- referred_by_participant_id only after validating the invite code.
create or replace function private.get_referral_recognition(p_participant_id uuid)
returns table (
  invited_members bigint,
  recognition_title text
)
language sql
stable
security definer
set search_path = pg_catalog, private
as $$
  select
    count(*)::bigint as invited_members,
    case when count(*) >= 5 then 'Community Builder' else null end as recognition_title
  from private.participants
  where referred_by_participant_id = p_participant_id;
$$;

revoke all on function private.get_referral_recognition(uuid) from public, anon, authenticated;
