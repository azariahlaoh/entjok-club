-- The Entjok Club waitlist: tables + functions. Tables have RLS on and no policies,
-- so the browser can only go through the functions below.
create extension if not exists pgcrypto with schema extensions;

create table if not exists public.entjok_queue (
  id bigint generated always as identity primary key,
  nama text not null check (char_length(btrim(nama)) between 1 and 60),
  cool text not null default '' check (char_length(cool) <= 60),
  status text not null default 'waiting'
    check (status in ('waiting','called','seated','noshow','removed')),
  created_at timestamptz not null default now(),
  called_at timestamptz,
  done_at timestamptz
);
create index if not exists entjok_queue_status_idx on public.entjok_queue (status, created_at);

create table if not exists public.entjok_settings (
  id int primary key default 1 check (id = 1),
  rooms int not null default 1 check (rooms between 1 and 20),
  staff_pin_hash text not null,
  updated_at timestamptz not null default now()
);

alter table public.entjok_queue enable row level security;
alter table public.entjok_settings enable row level security;
revoke all on public.entjok_queue, public.entjok_settings from anon, authenticated;

create or replace function public.entjok_short(n text) returns text
language sql immutable set search_path = '' as $$
  select case
    when array_length(regexp_split_to_array(btrim(n), '\s+'), 1) > 1
      then split_part(btrim(n), ' ', 1) || ' ' ||
           upper(left((regexp_split_to_array(btrim(n), '\s+'))[2], 1)) || '.'
    else btrim(n) end
$$;

create or replace function public.entjok_check_pin(p_pin text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.entjok_settings
                 where staff_pin_hash = extensions.crypt(coalesce(p_pin,''), staff_pin_hash)) then
    perform pg_sleep(1);
    raise exception 'PIN salah' using errcode = '28000';
  end if;
end $$;

-- Public: queue board (short names only, no Cool field)
create or replace function public.entjok_board() returns json
language sql stable security definer set search_path = '' as $$
  select json_build_object(
    'rooms', (select rooms from public.entjok_settings where id = 1),
    'updatedAt', now(),
    'queue', coalesce((
      select json_agg(json_build_object('id', id, 'name', public.entjok_short(nama),
                                        'status', status) order by created_at, id)
      from public.entjok_queue where status in ('waiting','called')), '[]'::json)
  )
$$;

-- Public: guest joins the list
create or replace function public.entjok_join(p_nama text, p_cool text) returns json
language plpgsql security definer set search_path = '' as $$
declare v_id bigint; v_pos int;
begin
  if char_length(btrim(coalesce(p_nama,''))) = 0 then raise exception 'Nama wajib diisi'; end if;
  if (select count(*) from public.entjok_queue where status in ('waiting','called')) >= 150 then
    raise exception 'Antrian penuh, tanya di front desk ya';
  end if;
  insert into public.entjok_queue (nama, cool)
  values (left(btrim(p_nama), 60), left(btrim(coalesce(p_cool,'')), 60))
  returning id into v_id;
  select count(*) into v_pos from public.entjok_queue where status = 'waiting' and id <= v_id;
  return json_build_object('id', v_id, 'position', v_pos, 'name', public.entjok_short(p_nama));
end $$;

-- Staff: full data
create or replace function public.entjok_staff(p_pin text) returns json
language plpgsql security definer set search_path = '' as $$
begin
  perform public.entjok_check_pin(p_pin);
  return json_build_object(
    'rooms', (select rooms from public.entjok_settings where id = 1),
    'updatedAt', now(),
    'queue', coalesce((select json_agg(q order by q.created_at, q.id) from (
        select id, nama, cool, status, created_at, called_at from public.entjok_queue
        where status in ('waiting','called')) q), '[]'::json),
    'finished', coalesce((select json_agg(f order by f.done_at desc) from (
        select id, nama, cool, status, created_at, done_at from public.entjok_queue
        where status in ('seated','noshow','removed')) f), '[]'::json)
  );
end $$;

-- Staff: change a guest's status (also used for undo)
create or replace function public.entjok_set_status(p_pin text, p_id bigint, p_status text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.entjok_check_pin(p_pin);
  if p_status not in ('waiting','called','seated','noshow','removed') then
    raise exception 'Status tidak dikenal';
  end if;
  update public.entjok_queue set
    status = p_status,
    called_at = case when p_status = 'called' then now()
                     when p_status = 'waiting' then null else called_at end,
    done_at = case when p_status in ('seated','noshow','removed') then now() else null end
  where id = p_id;
end $$;

-- Staff: staff adds a walk-in
create or replace function public.entjok_staff_add(p_pin text, p_nama text, p_cool text) returns json
language plpgsql security definer set search_path = '' as $$
begin
  perform public.entjok_check_pin(p_pin);
  return public.entjok_join(p_nama, p_cool);
end $$;

create or replace function public.entjok_set_rooms(p_pin text, p_rooms int) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.entjok_check_pin(p_pin);
  update public.entjok_settings set rooms = greatest(1, least(20, p_rooms)), updated_at = now() where id = 1;
end $$;

create or replace function public.entjok_clear_finished(p_pin text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.entjok_check_pin(p_pin);
  delete from public.entjok_queue where status in ('seated','noshow','removed');
end $$;

revoke execute on function public.entjok_check_pin(text) from public, anon, authenticated;
grant execute on function public.entjok_board(), public.entjok_join(text,text),
  public.entjok_staff(text), public.entjok_set_status(text,bigint,text),
  public.entjok_staff_add(text,text,text), public.entjok_set_rooms(text,int),
  public.entjok_clear_finished(text) to anon, authenticated;

-- 2026-12-18: English error messages; position counts called guests too (see migration entjok_english_messages)
-- 2026-12-18: guest cancel (migration entjok_guest_cancel): token column, status 'cancelled', entjok_cancel(id, token)
