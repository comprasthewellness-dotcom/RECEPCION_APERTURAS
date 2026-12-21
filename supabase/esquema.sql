-- Recepción de insumos de apertura · esquema para Supabase
-- Pegar completo en Supabase → SQL Editor → Run. Se puede volver a correr sin perder datos.
--
-- Acceso: SIN PIN. Cualquiera con el link de la sede puede marcar y firmar; cada persona escribe su nombre.
-- Las tablas no se pueden leer ni escribir directamente con la clave pública (RLS sin políticas):
-- todo pasa por las funciones rx_*, que solo permiten las acciones de la página.
-- Anular un acta: Supabase → Table Editor → rx_actas → poner anulada = true (y el motivo en anulada_motivo).

create table if not exists public.rx_sedes (
  code text primary key,
  nombre text not null
);
-- Si este esquema ya se había corrido en su versión con PIN, se quitan esas columnas.
alter table public.rx_sedes drop column if exists pin_hash;
alter table public.rx_sedes drop column if exists admin_hash;
drop table if exists public.rx_intentos;
drop function if exists public._rx_pin(text, text, boolean);
drop function if exists public.rx_estado(text, text);
drop function if exists public.rx_acta(text, text, text);
drop function if exists public.rx_linea(text, text, text, jsonb, text);
drop function if exists public.rx_firmar(text, text, jsonb, text);
drop function if exists public.rx_anular(text, text, text, text, text);

create table if not exists public.rx_borrador (
  sede text not null references public.rx_sedes(code),
  item_id text not null,
  data jsonb not null,
  por text,
  updated_at timestamptz not null default now(),
  primary key (sede, item_id)
);

create table if not exists public.rx_actas (
  id text primary key,
  sede text not null references public.rx_sedes(code),
  data jsonb not null,
  created_at timestamptz not null default now(),
  anulada boolean not null default false,
  anulada_por text,
  anulada_motivo text,
  anulada_at timestamptz
);

create table if not exists public.rx_log (id bigserial primary key, sede text, por text, accion text, at timestamptz not null default now());

alter table public.rx_sedes enable row level security;
alter table public.rx_borrador enable row level security;
alter table public.rx_actas enable row level security;
alter table public.rx_log enable row level security;
revoke all on public.rx_sedes, public.rx_borrador, public.rx_actas, public.rx_log from anon, authenticated;

-- Sedes (agregar una línea por cada sede nueva)
insert into public.rx_sedes(code, nombre) values ('YAN', 'Plaza Yanuncay'), ('LLA', 'Llano Grande'), ('BOS', 'CC El Bosque') on conflict (code) do update set nombre = excluded.nombre;

-- ---------- estado de la sede: borrador compartido + actas (sin firma ni fotos, para que sea liviano) ----------
create or replace function public.rx_estado(p_sede text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from rx_sedes where code = p_sede) then return jsonb_build_object('ok', false, 'err', 'sede'); end if;
  return jsonb_build_object(
    'ok', true,
    'borrador', coalesce((select jsonb_agg(jsonb_build_object('id', item_id, 'data', data, 'por', por,
                  'at', (extract(epoch from updated_at) * 1000)::bigint)) from rx_borrador where sede = p_sede), '[]'::jsonb),
    'actas', coalesce((select jsonb_agg(x.j order by x.at) from (
                  select a.created_at as at,
                         (a.data - 'firma' - 'fotos') || jsonb_build_object(
                           'lines', coalesce((select jsonb_agg(l - 'f') from jsonb_array_elements(a.data -> 'lines') l), '[]'::jsonb),
                           'nfotos', jsonb_array_length(coalesce(a.data -> 'fotos', '[]'::jsonb)),
                           'anulada', a.anulada, 'anulada_motivo', a.anulada_motivo, 'anulada_por', a.anulada_por) as j
                  from rx_actas a where a.sede = p_sede) x), '[]'::jsonb)
  );
end $$;

-- ---------- acta completa (con firma y fotos) ----------
create or replace function public.rx_acta(p_sede text, p_id text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  return jsonb_build_object('ok', true, 'acta', (select data || jsonb_build_object('anulada', anulada, 'anulada_motivo', anulada_motivo, 'anulada_por', anulada_por)
                                                 from rx_actas where sede = p_sede and id = p_id));
end $$;

-- ---------- marcar / cambiar / quitar un ítem del borrador compartido ----------
create or replace function public.rx_linea(p_sede text, p_item text, p_data jsonb, p_por text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from rx_sedes where code = p_sede) then return jsonb_build_object('ok', false, 'err', 'sede'); end if;
  if p_item is null or length(p_item) > 40 then return jsonb_build_object('ok', false, 'err', 'datos'); end if;
  if p_data is null or p_data = 'null'::jsonb then
    delete from rx_borrador where sede = p_sede and item_id = p_item;
  else
    if length(p_data::text) > 3000000 then return jsonb_build_object('ok', false, 'err', 'grande'); end if;
    insert into rx_borrador(sede, item_id, data, por) values (p_sede, p_item, p_data, left(p_por, 80))
    on conflict (sede, item_id) do update set data = excluded.data, por = excluded.por, updated_at = now();
  end if;
  return jsonb_build_object('ok', true);
end $$;

-- ---------- firmar: guarda el acta y saca sus ítems del borrador (una firma a la vez por sede) ----------
create or replace function public.rx_firmar(p_sede text, p_acta jsonb, p_por text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare faltan int;
begin
  if not exists (select 1 from rx_sedes where code = p_sede) then return jsonb_build_object('ok', false, 'err', 'sede'); end if;
  perform pg_advisory_xact_lock(hashtext('rx-' || p_sede));
  if p_acta ->> 'id' is null or jsonb_typeof(p_acta -> 'lines') <> 'array' or jsonb_array_length(p_acta -> 'lines') = 0 then
    return jsonb_build_object('ok', false, 'err', 'datos');
  end if;
  if length(p_acta::text) > 15000000 then return jsonb_build_object('ok', false, 'err', 'grande'); end if;
  if exists (select 1 from rx_actas where id = p_acta ->> 'id') then return jsonb_build_object('ok', true, 'ya', true); end if;
  select count(*) into faltan from jsonb_array_elements(p_acta -> 'lines') l
   where not exists (select 1 from rx_borrador b where b.sede = p_sede and b.item_id = l ->> 'id');
  if faltan > 0 then return jsonb_build_object('ok', false, 'err', 'cambio'); end if;
  insert into rx_actas(id, sede, data) values (p_acta ->> 'id', p_sede, p_acta);
  delete from rx_borrador b using jsonb_array_elements(p_acta -> 'lines') l where b.sede = p_sede and b.item_id = l ->> 'id';
  insert into rx_log(sede, por, accion) values (p_sede, left(p_por, 80), 'firmar ' || (p_acta ->> 'id'));
  return jsonb_build_object('ok', true);
end $$;

grant execute on function public.rx_estado(text) to anon, authenticated;
grant execute on function public.rx_acta(text, text) to anon, authenticated;
grant execute on function public.rx_linea(text, text, jsonb, text) to anon, authenticated;
grant execute on function public.rx_firmar(text, jsonb, text) to anon, authenticated;
