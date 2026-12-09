-- ATENÇÃO: se o perfis.sql já foi rodado, NÃO rode este arquivo de novo (ele recria regras abertas a qualquer logado).
-- BID: banco compartilhado (Supabase). Rode uma vez no SQL Editor.
create table if not exists public.veiculos (
  id text primary key,
  dados jsonb not null,
  excluido boolean not null default false,
  atualizado_em timestamptz not null default now(),
  atualizado_por uuid default auth.uid()
);
create table if not exists public.config (
  chave text primary key,
  valor jsonb not null,
  atualizado_em timestamptz not null default now(),
  atualizado_por uuid default auth.uid()
);

create or replace function public.bid_touch() returns trigger language plpgsql as $$
begin new.atualizado_em := now(); new.atualizado_por := auth.uid(); return new; end $$;
drop trigger if exists veiculos_touch on public.veiculos;
create trigger veiculos_touch before insert or update on public.veiculos for each row execute function public.bid_touch();
drop trigger if exists config_touch on public.config;
create trigger config_touch before insert or update on public.config for each row execute function public.bid_touch();

alter table public.veiculos enable row level security;
alter table public.config enable row level security;

-- Só quem está logado lê e grava. Ninguém apaga linhas (a exclusão é só uma marca).
drop policy if exists "logados leem veiculos" on public.veiculos;
drop policy if exists "logados inserem veiculos" on public.veiculos;
drop policy if exists "logados atualizam veiculos" on public.veiculos;
create policy "logados leem veiculos" on public.veiculos for select to authenticated using (true);
create policy "logados inserem veiculos" on public.veiculos for insert to authenticated with check (true);
create policy "logados atualizam veiculos" on public.veiculos for update to authenticated using (true) with check (true);
drop policy if exists "logados leem config" on public.config;
drop policy if exists "logados inserem config" on public.config;
drop policy if exists "logados atualizam config" on public.config;
create policy "logados leem config" on public.config for select to authenticated using (true);
create policy "logados inserem config" on public.config for insert to authenticated with check (true);
create policy "logados atualizam config" on public.config for update to authenticated using (true) with check (true);

-- Permissões de acesso pela API (necessárias quando "Grant API access" não foi marcado)
grant usage on schema public to authenticated;
grant select, insert, update on public.veiculos to authenticated;
grant select, insert, update on public.config to authenticated;

-- Atualização em tempo real entre aparelhos (ignora se já estiver ativa)
do $$ begin alter publication supabase_realtime add table public.veiculos; exception when others then null; end $$;
do $$ begin alter publication supabase_realtime add table public.config; exception when others then null; end $$;
