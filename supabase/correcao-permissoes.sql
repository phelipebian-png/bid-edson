-- Correção rápida: libera o acesso das contas logadas às tabelas do BID.
-- Rode no SQL Editor do Supabase se o app mostrar "Erro ao sincronizar" ou "permission denied".
grant usage on schema public to authenticated;
grant select, insert, update on public.veiculos to authenticated;
grant select, insert, update on public.config to authenticated;
