-- Pega esto completo en Supabase > SQL Editor > Run
create extension if not exists pgcrypto;

create table distribuidoras (id uuid primary key default gen_random_uuid(), nombre text not null, created_at timestamptz default now());
create table perfiles (
  user_id uuid primary key references auth.users on delete cascade,
  distribuidora_id uuid not null references distribuidoras,
  nombre text, rol text default 'propietario');

create function mi_distribuidora() returns uuid language sql stable security definer set search_path = public
as $$ select distribuidora_id from perfiles where user_id = auth.uid() $$;

create function touch_updated_at() returns trigger language plpgsql as $$
begin new.updated_at = now(); return new; end $$;

-- Al registrarse un usuario se crea su distribuidora y su perfil
create function handle_new_user() returns trigger language plpgsql security definer set search_path = public as $$
declare d uuid;
begin
  insert into distribuidoras(nombre) values (coalesce(new.raw_user_meta_data->>'distribuidora','Mi distribuidora')) returning id into d;
  insert into perfiles(user_id, distribuidora_id, nombre) values (new.id, d, new.email);
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users for each row execute function handle_new_user();

create table tiendas (
  id uuid primary key, distribuidora_id uuid not null references distribuidoras,
  nombre text not null, contacto text, direccion text,
  orden_ruta int default 0, version int default 1, updated_at timestamptz default now());
create table productos (
  id uuid primary key, distribuidora_id uuid not null references distribuidoras,
  nombre text not null, unidad text, precio numeric(14,2) default 0, updated_at timestamptz default now());
create table pedidos (
  id uuid primary key, distribuidora_id uuid not null references distribuidoras,
  tienda_id uuid not null references tiendas, fecha timestamptz default now(),
  estado text default 'pendiente', version int default 1, updated_at timestamptz default now());
create table detalle_pedido (
  id uuid primary key, distribuidora_id uuid not null references distribuidoras,
  pedido_id uuid not null references pedidos on delete cascade, producto_id uuid not null references productos,
  cantidad numeric(12,2) not null, precio numeric(14,2) not null, updated_at timestamptz default now());
create table entregas (
  id uuid primary key, distribuidora_id uuid not null references distribuidoras,
  pedido_id uuid not null references pedidos, tienda_id uuid not null references tiendas,
  fecha timestamptz default now(), updated_at timestamptz default now());
create table detalle_entrega (
  id uuid primary key, distribuidora_id uuid not null references distribuidoras,
  entrega_id uuid not null references entregas, producto_id uuid not null references productos,
  cantidad_entregada numeric(12,2) not null, cantidad_pendiente numeric(12,2) not null, updated_at timestamptz default now());
create table movimientos_cartera (
  id uuid primary key, distribuidora_id uuid not null references distribuidoras,
  tienda_id uuid not null references tiendas,
  tipo text not null check (tipo in ('venta_credito','pago','ajuste')),
  valor numeric(14,2) not null, fecha timestamptz default now(), referencia text,
  updated_at timestamptz default now());

-- RLS: cada usuario solo ve y escribe lo de su distribuidora
alter table distribuidoras enable row level security;
alter table perfiles enable row level security;
create policy "ver mi distribuidora" on distribuidoras for select to authenticated using (id = mi_distribuidora());
create policy "ver mi perfil" on perfiles for select to authenticated using (user_id = auth.uid());

do $$ declare t text; begin
  foreach t in array array['tiendas','productos','pedidos','detalle_pedido'] loop
    execute format('alter table %I enable row level security', t);
    execute format('create policy "%1$s_all" on %1$I for all to authenticated using (distribuidora_id = mi_distribuidora()) with check (distribuidora_id = mi_distribuidora())', t);
  end loop;
  -- Movimientos: solo se agregan, nunca se editan ni se borran
  foreach t in array array['entregas','detalle_entrega','movimientos_cartera'] loop
    execute format('alter table %I enable row level security', t);
    execute format('create policy "%1$s_sel" on %1$I for select to authenticated using (distribuidora_id = mi_distribuidora())', t);
    execute format('create policy "%1$s_ins" on %1$I for insert to authenticated with check (distribuidora_id = mi_distribuidora())', t);
  end loop;
  foreach t in array array['tiendas','productos','pedidos','detalle_pedido','entregas','detalle_entrega','movimientos_cartera'] loop
    execute format('create trigger %1$s_touch before insert or update on %1$I for each row execute function touch_updated_at()', t);
    execute format('create index %1$s_sync_idx on %1$I (distribuidora_id, updated_at)', t);
  end loop;
end $$;
