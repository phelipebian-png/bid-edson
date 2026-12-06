# BID Edson

Projeto BID Edson. O app exibido ao usuário continua com o nome **BID Lwart** e o logo da Lwart.

Controle de Preparação de Veículos (Lwart Soluções Ambientais). App para celular Android, instalável (PWA), em português, que funciona sem internet. Os dados ficam salvos no próprio aparelho.

## Arquivos
- `index.html`: o app inteiro (cadastro, painel, relatório, backup).
- `manifest.webmanifest`, `sw.js`, `icon-*.png`, `logo.png`: instalação na tela inicial e uso offline.

## Como instalar no celular
1. Abra o endereço do app no Chrome do Android.
2. Menu (três pontos) > **Instalar app** (ou **Adicionar à tela inicial**).
3. Abra o BID Lwart pelo ícone.

## Dados e backup
Os veículos ficam no armazenamento do navegador do aparelho. Limpar os dados do navegador apaga tudo. Use **Backup > Salvar backup** de vez em quando e **Restaurar** para recuperar ou passar para outro aparelho.

## Atualizar o app
Edite `index.html`, faça commit na branch `main` e, se mudar os arquivos em cache, troque a versão em `sw.js` (`bid-edson-v1`). O app tenta a rede primeiro, então a versão nova aparece ao abrir com internet.

## Banco compartilhado (Supabase)
O app entra com e-mail e senha (usuários criados no painel do Supabase) e sincroniza os veículos com o banco do projeto `vxmedmrsbtxgkalgjpxj`. Sem internet, ele continua funcionando e envia o que ficou pendente quando a conexão volta. O esquema e as regras de acesso estão em `supabase/schema.sql`. A chave publicável que fica no `index.html` é pública por desenho; quem protege os dados são o login e as regras de acesso (RLS) do banco.

Regra de conflito: vale a última alteração de cada veículo. Se duas pessoas editarem o mesmo veículo ao mesmo tempo, a mais recente permanece.
