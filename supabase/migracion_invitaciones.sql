-- Pega esto completo en Supabase > SQL Editor > Run (una sola vez, sobre tu BDD actual)

-- 1) Invitaciones: el propietario genera un codigo de un solo uso (vence en 7 dias)
create table if not exists invitaciones (
  codigo text primary key,
  distribuidora_id uuid not null references distribuidoras on delete cascade,
  creado_por uuid references auth.users on delete set null,
  creado_at timestamptz not null default now(),
  expira_at timestamptz not null default now() + interval '7 days',
  usado_por uuid references auth.users on delete set null,
  usado_at timestamptz);
alter table invitaciones enable row level security;  -- sin politicas: solo se usa via funciones

-- 2) Quien hizo cada pedido
alter table pedidos add column if not exists usuario_id uuid references auth.users on delete set null;

-- 3) El equipo de la distribuidora puede verse entre si (reemplaza "ver mi perfil")
drop policy if exists "ver mi perfil" on perfiles;
drop policy if exists "ver equipo" on perfiles;
create policy "ver equipo" on perfiles for select to authenticated using (distribuidora_id = mi_distribuidora());

-- 4) Registro: con codigo valido se une a la distribuidora existente (rol ayudante); sin codigo crea la suya
create or replace function handle_new_user() returns trigger language plpgsql security definer set search_path = public as $$
declare
  d uuid;
  cod text := upper(trim(coalesce(new.raw_user_meta_data->>'codigo_invitacion', '')));
  nom text := nullif(trim(coalesce(new.raw_user_meta_data->>'nombre', '')), '');
begin
  if cod <> '' then
    select distribuidora_id into d from invitaciones
      where codigo = cod and usado_at is null and expira_at > now() for update;
    if d is null then raise exception 'Codigo de invitacion invalido o vencido'; end if;
    update invitaciones set usado_por = new.id, usado_at = now() where codigo = cod;
    insert into perfiles(user_id, distribuidora_id, nombre, rol) values (new.id, d, coalesce(nom, new.email), 'ayudante');
  else
    insert into distribuidoras(nombre) values (coalesce(new.raw_user_meta_data->>'distribuidora', 'Mi distribuidora')) returning id into d;
    insert into perfiles(user_id, distribuidora_id, nombre) values (new.id, d, coalesce(nom, new.email));
  end if;
  return new;
end $$;

-- 5) Generar codigo (solo propietario)
create or replace function crear_invitacion() returns text language plpgsql security definer set search_path = public, extensions as $$
declare
  d uuid; r text; c text; i int;
  alfabeto constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
begin
  select distribuidora_id, rol into d, r from perfiles where user_id = auth.uid();
  if d is null then raise exception 'Sin perfil'; end if;
  if r <> 'propietario' then raise exception 'Solo el propietario puede generar invitaciones'; end if;
  loop
    c := '';
    for i in 1..8 loop c := c || substr(alfabeto, 1 + (get_byte(gen_random_bytes(1), 0) % 31), 1); end loop;
    begin
      insert into invitaciones(codigo, distribuidora_id, creado_por) values (c, d, auth.uid());
      return c;
    exception when unique_violation then null;
    end;
  end loop;
end $$;
revoke all on function crear_invitacion() from public, anon;
grant execute on function crear_invitacion() to authenticated;

-- 6) Validar codigo antes de registrarse (devuelve el nombre de la distribuidora o null)
create or replace function validar_invitacion(p_codigo text) returns text language sql stable security definer set search_path = public as $$
  select d.nombre from invitaciones i join distribuidoras d on d.id = i.distribuidora_id
  where i.codigo = upper(trim(p_codigo)) and i.usado_at is null and i.expira_at > now()
$$;
grant execute on function validar_invitacion(text) to anon, authenticated;
