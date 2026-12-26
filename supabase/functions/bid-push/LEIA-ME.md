# Push no celular (BID)
1. Rode `supabase/notificacoes.sql` no SQL Editor.
2. Edge Functions > Deploy new function, nome `bid-push`, cole o `index.ts` desta pasta. Desligue "Verify JWT".
3. Edge Functions > Secrets: `VAPID_PUBLIC` (a chave pública que já está no index.html), `VAPID_PRIVATE` (a chave privada, só aqui), `VAPID_SUBJECT` = `mailto:SEU-EMAIL`.
4. Database > Webhooks > Create: tabela `notificacoes`, evento Insert, tipo Supabase Edge Functions, função `bid-push`.
5. Em cada celular: abrir o app (iPhone: instalar na Tela de Início antes) > 🔔 > "Ligar avisos no celular".
