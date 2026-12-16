# Versão de testes: perfis de acesso
Endereço: `/teste/` (o app oficial em `/` não é alterado). Usa dados locais separados (`appPaiT.*`), mas o mesmo banco Supabase.
- Gestor: tudo. Instalador: só Processos e Caminhões (atualizar etapas, entrada/saída, observações).
- Regras reais no banco: `supabase/perfis.sql` e depois `supabase/perfis-grupos.sql` (grupos externos com etapas liberadas, editáveis no app em Configurações).
Para levar à produção: aprovar, copiar `teste/index.html` por cima de `index.html` (trocando `appPaiT.` por `appPai.`, `../logo.png` por `logo.png`, `../icon` por `icon`).

## QR Code dos caminhões
Link do QR = `<endereço do app>?f=<frota>` (sem dados do caminhão). Sem login abre a tela de entrada e, depois de entrar, abre o caminhão. Leitor pela câmera: botão 📷 no topo. Bibliotecas em `qr/` (qrcode-generator e jsQR, ambas MIT).
