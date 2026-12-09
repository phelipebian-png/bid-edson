# Versão de testes: perfis de acesso
Endereço: `/teste/` (o app oficial em `/` não é alterado). Usa dados locais separados (`appPaiT.*`), mas o mesmo banco Supabase.
- Gestor: tudo. Instalador: só Processos e Caminhões (atualizar etapas, entrada/saída, observações).
- Regras reais no banco: `supabase/perfis.sql` e depois `supabase/perfis-grupos.sql` (grupos externos com etapas liberadas, editáveis no app em Configurações).
Para levar à produção: aprovar, copiar `teste/index.html` por cima de `index.html` (trocando `appPaiT.` por `appPai.`, `../logo.png` por `logo.png`, `../icon` por `icon`).
