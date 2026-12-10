-- BID: gerenciar grupos externos (renomear / excluir) e liberar as 17 etapas.
-- Rode UMA vez no SQL Editor do Supabase (pode repetir sem problema). Rode DEPOIS do perfis.sql e do perfis-grupos.sql.

-- 1) IMPORTANTE: o instalador agora pode atualizar qualquer etapa liberada no grupo dele, de 0 a 16
--    (antes a função só olhava as 12 primeiras posições e cortaria as etapas novas).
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
    -- etapas: lista de 17; só troca as posições liberadas
    ne := case when jsonb_typeof(new.dados->'etapas') = 'array' then new.dados->'etapas' else '[]'::jsonb end;
    oe := case when jsonb_typeof(old.dados->'etapas') = 'array' then old.dados->'etapas' else '[]'::jsonb end;
    r := r || jsonb_build_object('etapas', coalesce((
      select jsonb_agg(case when gs.n = any(perm) and gs.n < jsonb_array_length(ne) then ne->gs.n else coalesce(oe->gs.n, 'false'::jsonb) end order by gs.n)
      from generate_series(0, greatest(jsonb_array_length(ne), jsonb_array_length(oe)) - 1) as gs(n)), '[]'::jsonb));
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

-- 2) Usuários de um grupo (só o gestor consegue ver)
create or replace function public.bid_grupo_usuarios(p_nome text) returns table(email text)
language plpgsql security definer set search_path = public, auth as $$
begin
  if public.bid_perfil() is distinct from 'gestor' then raise exception 'So o gestor pode ver isso.'; end if;
  return query select u.email::text from public.perfis p join auth.users u on u.id = p.user_id
    where p.grupo = p_nome order by u.email;
end $$;
revoke all on function public.bid_grupo_usuarios(text) from public, anon;
grant execute on function public.bid_grupo_usuarios(text) to authenticated;

-- 3) Renomear grupo (os usuários vão junto para o nome novo)
create or replace function public.bid_renomear_grupo(p_antigo text, p_novo text) returns text
language plpgsql security definer set search_path = public as $$
declare n text := btrim(p_novo);
begin
  if public.bid_perfil() is distinct from 'gestor' then raise exception 'So o gestor pode renomear grupos.'; end if;
  if n is null or n = '' then raise exception 'Escreva o nome novo do grupo.'; end if;
  if not exists (select 1 from public.grupos where nome = p_antigo) then raise exception 'Grupo % nao existe.', p_antigo; end if;
  if lower(n) <> lower(p_antigo) and exists (select 1 from public.grupos where lower(nome) = lower(n)) then
    raise exception 'Ja existe um grupo chamado %.', n; end if;
  update public.grupos set nome = n where nome = p_antigo;
  update public.perfis set grupo = n where grupo = p_antigo;
  return n;
end $$;
revoke all on function public.bid_renomear_grupo(text, text) from public, anon;
grant execute on function public.bid_renomear_grupo(text, text) to authenticated;

-- 4) Excluir grupo: os usuários dele vão para outro grupo (p_destino) ou ficam sem grupo
--    (continuam entrando e vendo as telas, mas não alteram nenhuma etapa até você escolher um grupo).
create or replace function public.bid_excluir_grupo(p_nome text, p_destino text default null) returns text
language plpgsql security definer set search_path = public as $$
declare qtd int;
begin
  if public.bid_perfil() is distinct from 'gestor' then raise exception 'So o gestor pode excluir grupos.'; end if;
  if not exists (select 1 from public.grupos where nome = p_nome) then raise exception 'Grupo % nao existe.', p_nome; end if;
  if p_destino is not null and p_destino = p_nome then raise exception 'O destino nao pode ser o proprio grupo.'; end if;
  if p_destino is not null and not exists (select 1 from public.grupos where nome = p_destino) then
    raise exception 'Grupo de destino % nao existe.', p_destino; end if;
  update public.perfis set grupo = p_destino where grupo = p_nome;
  get diagnostics qtd = row_count;
  delete from public.grupos where nome = p_nome;
  return qtd || ' usuario(s) movido(s)';
end $$;
revoke all on function public.bid_excluir_grupo(text, text) from public, anon;
grant execute on function public.bid_excluir_grupo(text, text) to authenticated;
