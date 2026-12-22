-- Журнал действий и откат. Выполните один раз: Supabase -> SQL Editor -> New query -> Run.
create table if not exists audit_log (
  id bigint generated always as identity primary key,
  tbl text not null,
  action text not null,
  row_id uuid not null,
  old_data jsonb,
  new_data jsonb,
  who text not null default '',
  created_at timestamptz not null default now(),
  undone boolean not null default false
);
alter table audit_log enable row level security;
grant select on audit_log to authenticated;
drop policy if exists "auth read log" on audit_log;
create policy "auth read log" on audit_log for select to authenticated using (true);

create or replace function write_log() returns trigger
language plpgsql security definer set search_path = public as $$
declare o jsonb; n jsonb;
begin
  if current_setting('app.rollback', true) = '1' then return null; end if;
  if tg_op <> 'INSERT' then o := to_jsonb(old); end if;
  if tg_op <> 'DELETE' then n := to_jsonb(new); end if;
  -- изменение только остатка пишется как операция, второй раз не нужно
  if tg_op = 'UPDATE' and (o - 'stock') = (n - 'stock') then return null; end if;
  insert into audit_log (tbl, action, row_id, old_data, new_data, who)
  values (tg_table_name, tg_op, (coalesce(n, o)->>'id')::uuid, o, n, coalesce(auth.jwt()->>'email', ''));
  return null;
end; $$;

drop trigger if exists log_products on products;
create trigger log_products after insert or update on products for each row execute function write_log();
drop trigger if exists log_moves on moves;
create trigger log_moves after insert or delete on moves for each row execute function write_log();
drop trigger if exists log_cash on cash;
create trigger log_cash after insert or delete on cash for each row execute function write_log();

create or replace function rollback_log(log_id bigint) returns void
language plpgsql security definer set search_path = public as $$
declare l audit_log; cur jsonb; k text; p products;
begin
  select * into l from audit_log where id = log_id for update;
  if l.id is null or l.undone then raise exception 'Уже отменено'; end if;
  perform set_config('app.rollback', '1', true);

  if l.tbl = 'moves' and l.action = 'INSERT' then
    delete from moves where id = l.row_id;
    if not found then raise exception 'Операция уже отменена'; end if;
    if exists (select 1 from products where id = (l.new_data->>'product_id')::uuid and stock < 0) then
      raise exception 'Нельзя: остаток станет меньше нуля';
    end if;
  elsif l.tbl = 'moves' then
    insert into moves select * from jsonb_populate_record(null::moves, l.old_data);
  elsif l.tbl = 'cash' and l.action = 'INSERT' then
    delete from cash where id = l.row_id;
  elsif l.tbl = 'cash' then
    insert into cash select * from jsonb_populate_record(null::cash, l.old_data);
  elsif l.action = 'INSERT' then
    update products set archived = true where id = l.row_id;
  else
    -- возвращаем только те поля, что менялись в этом действии (остаток не трогаем)
    select to_jsonb(x) into cur from products x where x.id = l.row_id;
    for k in select jsonb_object_keys(l.old_data) loop
      if k <> 'stock' and l.old_data->k is distinct from l.new_data->k then
        cur := jsonb_set(cur, array[k], l.old_data->k);
      end if;
    end loop;
    p := jsonb_populate_record(null::products, cur);
    update products set name = p.name, category = p.category, sku = p.sku, unit = p.unit, price = p.price,
      cost = p.cost, min_stock = p.min_stock, note = p.note, barcodes = p.barcodes, archived = p.archived
      where id = l.row_id;
  end if;

  update audit_log set undone = true where id = log_id;
end; $$;
revoke execute on function rollback_log(bigint) from public, anon;
grant execute on function rollback_log(bigint) to authenticated;
