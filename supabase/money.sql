create table if not exists cash (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('in', 'out', 'expense')),
  amount numeric not null,
  note text not null default '',
  created_by text not null default '',
  created_at timestamptz not null default now()
);
grant select, insert, update, delete on table cash to authenticated;
alter table cash enable row level security;
drop policy if exists "auth all cash" on cash;
create policy "auth all cash" on cash for all to authenticated using (true) with check (true);
