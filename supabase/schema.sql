-- Выполните целиком в Supabase: SQL Editor -> New query -> Run.

create table if not exists products (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  category text not null default '',
  sku text not null default '',
  unit text not null default 'шт',
  price numeric,
  cost numeric,
  min_stock numeric not null default 0,
  note text not null default '',
  barcodes text[] not null default '{}',
  archived boolean not null default false,
  stock numeric not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists moves (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references products(id) on delete cascade,
  product_name text not null default '',
  kind text not null check (kind in ('in', 'out', 'adjust')),
  qty numeric not null,
  delta numeric not null,
  price numeric,
  note text not null default '',
  created_by text not null default '',
  created_at timestamptz not null default now()
);

create index if not exists moves_created_idx on moves (created_at desc);
create index if not exists moves_product_idx on moves (product_id);

-- Остаток товара пересчитывается сам при добавлении и отмене операции.
create or replace function apply_move() returns trigger
language plpgsql security definer as $$
begin
  if tg_op = 'INSERT' then
    update products set stock = stock + new.delta where id = new.product_id;
    return new;
  elsif tg_op = 'DELETE' then
    update products set stock = stock - old.delta where id = old.product_id;
    return old;
  end if;
  return null;
end;
$$;

drop trigger if exists moves_stock on moves;
create trigger moves_stock after insert or delete on moves
  for each row execute function apply_move();

-- Доступ только для вошедших пользователей.
alter table products enable row level security;
alter table moves enable row level security;

drop policy if exists "auth all products" on products;
create policy "auth all products" on products for all to authenticated using (true) with check (true);

drop policy if exists "auth all moves" on moves;
create policy "auth all moves" on moves for all to authenticated using (true) with check (true);

-- Живая синхронизация между устройствами.
alter table moves replica identity full;
alter table products replica identity full;
alter publication supabase_realtime add table products;
alter publication supabase_realtime add table moves;
