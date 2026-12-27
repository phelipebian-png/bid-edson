-- BID: notificações de movimentação de caminhões (sino no app + push no celular).
-- Rode uma vez no SQL Editor do Supabase. Pode rodar de novo sem problema.

create table if not exists public.notificacoes (
  id bigint generated always as identity primary key,
  criado_em timestamptz not null default now(),
  veiculo_id text not null,
  frota text,
  tipo text not null check (tipo in ('abriu','fechou','moveu')),
  etapa int,
  destino text,            -- só em 'moveu': 'p' (Pátio matriz) ou índice da etapa onde ficou aguardando
  autor_email text
);
create index if not exists notificacoes_criado on public.notificacoes (criado_em desc);

create table if not exists public.push_subs (
  endpoint text primary key,
  user_id uuid not null default auth.uid(),
  email text,
  sub jsonb not null,
  criado_em timestamptz not null default now()
);

alter table public.notificacoes enable row level security;
alter table public.push_subs enable row level security;

drop policy if exists "logados leem notificacoes" on public.notificacoes;
create policy "logados leem notificacoes" on public.notificacoes for select to authenticated using (true);
-- ninguém grava notificações pelo app: só o gatilho abaixo.

drop policy if exists "cada um gerencia seu push" on public.push_subs;
create policy "cada um gerencia seu push" on public.push_subs for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

grant usage on schema public to authenticated;
grant select on public.notificacoes to authenticated;
grant select, insert, update, delete on public.push_subs to authenticated;

-- Gatilho: compara o veículo antes/depois e registra o que mudou.
create or replace function public.bid_notifica() returns trigger
language plpgsql security definer set search_path = public, auth as $$
declare k text; o jsonb; n jsonb; mail text; fr text;
begin
  if new.excluido then return new; end if;
  select email into mail from auth.users where id = new.atualizado_por;
  fr := new.dados->>'frota';
  for k in select jsonb_object_keys(coalesce(new.dados->'es','{}'::jsonb)) loop
    n := new.dados->'es'->k;
    o := coalesce(old.dados->'es'->k,'{}'::jsonb);
    if n->>'e' is not null and o->>'e' is null then
      insert into notificacoes(veiculo_id,frota,tipo,etapa,autor_email) values (new.id,fr,'abriu',k::int,mail);
    end if;
    if n->>'s' is not null and o->>'s' is null then
      insert into notificacoes(veiculo_id,frota,tipo,etapa,autor_email) values (new.id,fr,'fechou',k::int,mail);
    end if;
  end loop;
  if new.dados->'local' is not null and (new.dados->'local')->>'t' is distinct from (old.dados->'local')->>'t' then
    insert into notificacoes(veiculo_id,frota,tipo,etapa,destino,autor_email)
    values (new.id,fr,'moveu',nullif(new.dados->'local'->>'de','')::int,new.dados->'local'->>'o',mail);
  end if;
  return new;
end $$;

drop trigger if exists veiculos_notifica on public.veiculos;
create trigger veiculos_notifica after update on public.veiculos
for each row when (old.dados is distinct from new.dados) execute function public.bid_notifica();

-- Limpeza: guarda só 60 dias.
-- (opcional) delete from public.notificacoes where criado_em < now() - interval '60 days';

-- DEPOIS de publicar a função bid-push (ver supabase/functions/bid-push/LEIA-ME.md):
-- Supabase > Database > Webhooks > Create: tabela notificacoes, evento Insert,
-- tipo "Supabase Edge Functions", função bid-push.

-- Chama a função bid-push a cada notificação nova (usa pg_net; os Webhooks do Supabase não são necessários).
create extension if not exists pg_net;
create or replace function public.bid_push_chama() returns trigger
language plpgsql security definer set search_path = public, net as $$
begin
  begin
    perform net.http_post(
      url := 'https://vxmedmrsbtxgkalgjpxj.supabase.co/functions/v1/bid-push',
      headers := '{"Content-Type":"application/json"}'::jsonb,
      body := jsonb_build_object('record', to_jsonb(new)));
  exception when others then null;
  end;
  return new;
end $$;
drop trigger if exists notificacoes_push on public.notificacoes;
create trigger notificacoes_push after insert on public.notificacoes
for each row execute function public.bid_push_chama();
