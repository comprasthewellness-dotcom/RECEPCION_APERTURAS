-- Alta de las sedes Llano Grande y CC El Bosque (correr una sola vez en Supabase -> SQL Editor)
insert into public.rx_sedes(code, nombre) values
  ('LLA', 'Llano Grande'),
  ('BOS', 'CC El Bosque')
on conflict (code) do update set nombre = excluded.nombre;
select code, nombre from public.rx_sedes order by code;