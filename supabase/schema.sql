-- The $1 Experiment — Supabase database foundation
-- Apply this in the Supabase SQL Editor only after the project owner (a parent/guardian)
-- has created and reviewed the Supabase project.
-- No payment credentials belong in this file or in the public GitHub repository.

create schema if not exists private;

create sequence if not exists private.participant_number_seq
  start with 1
  increment by 1
  minvalue 1
  no cycle;

create table if not exists private.participants (
  id uuid primary key default gen_random_uuid(),
  participant_number bigint not null unique
    default nextval('private.participant_number_seq'),
  nickname text not null
    check (char_length(btrim(nickname)) between 1 and 32),
  public_profile_consent boolean not null default false,
  public_profile_consent_at timestamptz,
  public_amount_consent boolean not null default false,
  public_amount_consent_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (not public_profile_consent or public_profile_consent_at is not null),
  check (not public_amount_consent or public_amount_consent_at is not null)
);

create table if not exists private.verified_contributions (
  id uuid primary key default gen_random_uuid(),
  participant_id uuid not null references private.participants(id),
  provider text not null
    check (provider in ('paypal', 'stripe', 'manual_verified')),
  provider_payment_id text not null,
  amount_mxn_cents bigint not null check (amount_mxn_cents > 0),
  amount_usd_cents bigint not null check (amount_usd_cents > 0),
  verified_at timestamptz not null,
  created_at timestamptz not null default now(),
  unique (provider, provider_payment_id)
);

create index if not exists verified_contributions_participant_idx
  on private.verified_contributions (participant_id);

alter table private.participants enable row level security;
alter table private.verified_contributions enable row level security;

-- No browser role can read or write private participant/payment records directly.
revoke all on schema private from public, anon, authenticated;
revoke all on all tables in schema private from public, anon, authenticated;
revoke all on all sequences in schema private from public, anon, authenticated;

create or replace function public.get_public_leaderboard()
returns table (
  participant_number bigint,
  nickname text,
  rank bigint,
  total_amount_mxn_cents bigint,
  amounts_unlocked boolean
)
language sql
stable
security definer
set search_path = pg_catalog, private
as $$
  with totals as (
    select
      p.id,
      p.participant_number,
      p.nickname,
      p.public_profile_consent,
      p.public_amount_consent,
      coalesce(sum(c.amount_mxn_cents), 0)::bigint as total_mxn_cents
    from private.participants p
    left join private.verified_contributions c
      on c.participant_id = p.id
    group by
      p.id,
      p.participant_number,
      p.nickname,
      p.public_profile_consent,
      p.public_amount_consent
  ),
  ranked as (
    select
      t.*,
      row_number() over (
        order by t.total_mxn_cents desc, t.participant_number asc
      )::bigint as public_rank
    from totals t
    where exists (
      select 1
      from private.verified_contributions any_contribution
      where any_contribution.participant_id = t.id
    )
  ),
  unlock_state as (
    -- Unlock is based on the largest single verified contribution reaching US$100.
    select coalesce(max(amount_usd_cents) >= 10000, false) as unlocked
    from private.verified_contributions
  )
  select
    r.participant_number,
    r.nickname,
    r.public_rank,
    case
      when u.unlocked and r.public_amount_consent
        then r.total_mxn_cents
      else null
    end as total_amount_mxn_cents,
    u.unlocked
  from ranked r
  cross join unlock_state u
  where r.public_rank <= 100
    and r.public_profile_consent = true
  order by r.public_rank;
$$;

revoke all on function public.get_public_leaderboard() from public;
grant execute on function public.get_public_leaderboard() to anon, authenticated;

comment on schema private is
  'Private participant and verified contribution records. Never expose directly through the public API.';
comment on function public.get_public_leaderboard() is
  'Returns only opted-in public profiles in the top 100. Amounts remain null until the largest single verified contribution reaches US$100 and the participant separately consents.';

-- Important implementation notes:
-- 1. Only a trusted server-side webhook/admin process may insert verified_contributions.
-- 2. Verify payment-provider webhook signatures before recording a contribution.
-- 3. Store the USD equivalent at verification time; do not recalculate historical FX later.
-- 4. Keep payment secrets and the Supabase service-role key in server-side environment secrets.
-- 5. Never put the service-role key in index.html, browser JavaScript, or GitHub.
-- 6. A public profile is opt-in. Setting either consent field to false must hide that data immediately.
-- 7. Participant numbers are permanent and are not reused if a record is later hidden.
