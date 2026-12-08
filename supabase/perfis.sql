-- BID: perfis de acesso (gestor e instalador). Rode UMA vez no SQL Editor do Supabase.
-- Pode rodar de novo sem problema (não duplica nada e não promove ninguém).
-- NÃO rode o schema.sql de novo depois deste: ele reabriria o acesso total.
--
-- gestor     = acesso total (como é hoje).
-- instalador = profissional de fora: só lê os veículos e atualiza o andamento
--              (etapas, entrada/saída, observações). Não cria, não exclui, não edita
--              dados do caminhão e não mexe em configurações. O bloqueio é feito AQUI no
--              banco, então vale mesmo que alguém tente burlar o aplicativo.

create table if not exists public.perfis (
  user_id uuid primary key references auth.users(id) on delete cascade,
  perfil text not null check (perfil in ('gestor','instalador')),
  criado_em timestamptz not null default now()
);
alter table public.perfis enable row level security;

-- Perfil de quem está logado (security definer para poder ler a tabela sem abrir ela para todos)
create or replace function public.bid_perfil() returns text
language sql stable security definer set search_path = public as $$
  select perfil from public.perfis where user_id = auth.uid()
$$;
revoke all on function public.bid_perfil() from public;
grant execute on function public.bid_perfil() to authenticated;

-- Cada pessoa só enxerga a própria linha. Ninguém logado altera perfis pela API
-- (só você, pelo SQL Editor / painel).
drop policy if exists "ve o proprio perfil" on public.perfis;
create policy "ve o proprio perfil" on public.perfis for select to authenticated using (user_id = auth.uid());
revoke all on public.perfis from anon, authenticated;
grant select on public.perfis to authenticated;

-- Atalho para definir o perfil pelo e-mail:  select public.bid_definir_perfil('fulano@x.com','instalador');
-- Só o dono do banco (SQL Editor) consegue usar; o app não consegue chamar.
create or replace function public.bid_definir_perfil(p_email text, p_perfil text) returns text
language plpgsql security definer set search_path = public, auth as $$
declare uid uuid;
begin
  select id into uid from auth.users where lower(email) = lower(p_email);
  if uid is null then raise exception 'Nao achei usuario com o e-mail %', p_email; end if;
  insert into public.perfis(user_id, perfil) values (uid, p_perfil)
    on conflict (user_id) do update set perfil = excluded.perfil;
  return p_email || ' agora e ' || p_perfil;
end $$;
revoke all on function public.bid_definir_perfil(text, text) from public, anon, authenticated;

-- IMPORTANTE: quem já tem conta hoje vira GESTOR, para nada mudar para a equipe atual.
-- (só na primeira execução: se já existir qualquer perfil, não faz nada, para não promover
-- ninguém sem querer. Confira antes a lista em Authentication > Users.)
insert into public.perfis(user_id, perfil)
  select id, 'gestor' from auth.users
  where not exists (select 1 from public.perfis)
  on conflict (user_id) do nothing;

-- ===== Regras novas nas tabelas do BID =====
-- Quem não tem perfil não acessa nada. Gestor faz tudo (como antes). Instalador só lê e atualiza.
drop policy if exists "logados leem veiculos" on public.veiculos;
drop policy if exists "logados inserem veiculos" on public.veiculos;
drop policy if exists "logados atualizam veiculos" on public.veiculos;
drop policy if exists "perfis leem veiculos" on public.veiculos;
create policy "perfis leem veiculos" on public.veiculos for select to authenticated
  using (public.bid_perfil() in ('gestor','instalador'));
drop policy if exists "gestor insere veiculos" on public.veiculos;
create policy "gestor insere veiculos" on public.veiculos for insert to authenticated
  with check (public.bid_perfil() = 'gestor');
drop policy if exists "perfis atualizam veiculos" on public.veiculos;
create policy "perfis atualizam veiculos" on public.veiculos for update to authenticated
  using (public.bid_perfil() in ('gestor','instalador'))
  with check (public.bid_perfil() in ('gestor','instalador'));

drop policy if exists "logados leem config" on public.config;
drop policy if exists "logados inserem config" on public.config;
drop policy if exists "logados atualizam config" on public.config;
drop policy if exists "gestor le config" on public.config;
create policy "gestor le config" on public.config for select to authenticated
  using (public.bid_perfil() = 'gestor');
-- o instalador só lê o que precisa para trabalhar (entrada/saída por etapa e prazos)
drop policy if exists "instalador le config basica" on public.config;
create policy "instalador le config basica" on public.config for select to authenticated
  using (public.bid_perfil() = 'instalador' and chave in ('escfg','prazos'));
drop policy if exists "gestor insere config" on public.config;
create policy "gestor insere config" on public.config for insert to authenticated
  with check (public.bid_perfil() = 'gestor');
drop policy if exists "gestor atualiza config" on public.config;
create policy "gestor atualiza config" on public.config for update to authenticated
  using (public.bid_perfil() = 'gestor') with check (public.bid_perfil() = 'gestor');

-- Instalador: mesmo que mande o registro inteiro, o banco só aceita a mudança dos campos de
-- andamento (etapas, es = entrada/saída, aprox, notas, _u). O resto volta ao valor anterior
-- e a marca de "excluído" não muda.
create or replace function public.bid_limita_instalador() returns trigger
language plpgsql security definer set search_path = public as $$
declare ok text[] := array['etapas','es','aprox','notas','_u'];
begin
  if public.bid_perfil() = 'instalador' then
    new.dados := (old.dados - ok) || coalesce(
      (select jsonb_object_agg(key, value) from jsonb_each(new.dados) where key = any(ok)),
      '{}'::jsonb);
    new.excluido := old.excluido;
    new.id := old.id;
  end if;
  return new;
end $$;
drop trigger if exists veiculos_limita_instalador on public.veiculos;
create trigger veiculos_limita_instalador before update on public.veiculos
  for each row execute function public.bid_limita_instalador();
