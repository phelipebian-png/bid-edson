-- BID: grupos externos editáveis. Rode DEPOIS do perfis.sql, uma vez (pode repetir sem problema).
-- Cada instalador pertence a um GRUPO (ex.: "Instalador padrão", "Sensor", "Pintura").
-- O gestor define, dentro do app (Configurações > Grupos externos), quais etapas cada grupo
-- pode atualizar. O banco só aceita mudança nas etapas do grupo da pessoa.

create table if not exists public.grupos (
  nome text primary key,
  etapas int[] not null default '{}'   -- números das etapas liberadas (0 a 11)
);
alter table public.grupos enable row level security;
revoke all on public.grupos from anon, authenticated;
grant select, insert, update on public.grupos to authenticated;
drop policy if exists "gestor le grupos" on public.grupos;
drop policy if exists "gestor insere grupos" on public.grupos;
drop policy if exists "gestor atualiza grupos" on public.grupos;
create policy "gestor le grupos" on public.grupos for select to authenticated using (public.bid_perfil() = 'gestor');
create policy "gestor insere grupos" on public.grupos for insert to authenticated with check (public.bid_perfil() = 'gestor');
create policy "gestor atualiza grupos" on public.grupos for update to authenticated
  using (public.bid_perfil() = 'gestor') with check (public.bid_perfil() = 'gestor');

alter table public.perfis add column if not exists grupo text;

-- Grupo inicial: libera as 12 etapas. Você tira o que não for externo, depois, no app.
insert into public.grupos(nome, etapas) values ('Instalador padrão', array[0,1,2,3,4,5,6,7,8,9,10,11])
  on conflict (nome) do nothing;
update public.perfis set grupo = 'Instalador padrão' where perfil = 'instalador' and grupo is null;

-- Perfil + grupo + etapas de quem está logado (o app usa ao entrar)
create or replace function public.bid_meu_perfil() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('perfil', p.perfil, 'grupo', p.grupo,
    'etapas', coalesce((select to_jsonb(g.etapas) from public.grupos g where g.nome = p.grupo), '[]'::jsonb))
  from public.perfis p where p.user_id = auth.uid()
$$;
revoke all on function public.bid_meu_perfil() from public;
grant execute on function public.bid_meu_perfil() to authenticated;

-- Atalho:  select public.bid_definir_perfil('fulano@x.com','instalador','Pintura');
-- (grupo é opcional; instalador sem grupo cai em "Instalador padrão")
drop function if exists public.bid_definir_perfil(text, text);
create or replace function public.bid_definir_perfil(p_email text, p_perfil text, p_grupo text default null) returns text
language plpgsql security definer set search_path = public, auth as $$
declare uid uuid; g text;
begin
  select id into uid from auth.users where lower(email) = lower(p_email);
  if uid is null then raise exception 'Nao achei usuario com o e-mail %', p_email; end if;
  g := case when p_perfil = 'instalador' then coalesce(p_grupo, 'Instalador padrão') else null end;
  if g is not null and not exists (select 1 from public.grupos where nome = g) then
    raise exception 'Grupo % nao existe. Crie no app (Configuracoes > Grupos externos).', g; end if;
  insert into public.perfis(user_id, perfil, grupo) values (uid, p_perfil, g)
    on conflict (user_id) do update set perfil = excluded.perfil, grupo = excluded.grupo;
  return p_email || ' agora e ' || p_perfil || coalesce(' (' || g || ')', '');
end $$;
revoke all on function public.bid_definir_perfil(text, text, text) from public, anon, authenticated;

-- Instalador: só muda as etapas do seu grupo (etapas[i], es[i], aprox[i]) e as observações.
create or replace function public.bid_limita_instalador() returns trigger
language plpgsql security definer set search_path = public as $$
declare perm int[]; ne jsonb; oe jsonb; r jsonb; a text;
begin
  if public.bid_perfil() = 'instalador' then
    select g.etapas into perm from public.perfis p join public.grupos g on g.nome = p.grupo where p.user_id = auth.uid();
    perm := coalesce(perm, '{}');
    -- campos livres para o instalador: notas e _u; o resto volta ao anterior
    r := (old.dados - array['etapas','es','aprox','notas','_u']) ||
      coalesce((select jsonb_object_agg(key, value) from jsonb_each(new.dados) where key = any(array['notas','_u'])), '{}'::jsonb);
    -- etapas: lista de 12; só troca as posições liberadas
    ne := case when jsonb_typeof(new.dados->'etapas') = 'array' then new.dados->'etapas' else '[]'::jsonb end;
    oe := case when jsonb_typeof(old.dados->'etapas') = 'array' then old.dados->'etapas' else '[]'::jsonb end;
    r := r || jsonb_build_object('etapas', coalesce((
      select jsonb_agg(case when gs.n = any(perm) and gs.n < jsonb_array_length(ne) then ne->gs.n else coalesce(oe->gs.n, 'false'::jsonb) end order by gs.n)
      from generate_series(0, 11) as gs(n)), '[]'::jsonb));
    -- es e aprox: objetos com chave "0".."11"; só troca as chaves liberadas
    foreach a in array array['es','aprox'] loop
      declare o jsonb := case when jsonb_typeof(old.dados->a) = 'object' then old.dados->a else '{}'::jsonb end;
              n jsonb := case when jsonb_typeof(new.dados->a) = 'object' then new.dados->a else '{}'::jsonb end;
              res jsonb;
      begin
        res := (select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) from jsonb_each(o) where not (key ~ '^[0-9]+$' and key::int = any(perm)))
            || (select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) from jsonb_each(n) where key ~ '^[0-9]+$' and key::int = any(perm));
        if res <> '{}'::jsonb or old.dados ? a then r := r || jsonb_build_object(a, res); end if;
      end;
    end loop;
    new.dados := r;
    new.excluido := old.excluido;
    new.id := old.id;
  end if;
  return new;
end $$;
