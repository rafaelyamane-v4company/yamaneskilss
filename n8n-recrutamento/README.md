# Recrutamento V4 Fontanella & Co: n8n + UAZAPI

Três workflows para importar no n8n (Workflows → Import from File).

| Arquivo | O que faz |
|---|---|
| `01-disparo-prospeccao.json` | Seg-sex, a cada 10 min (9h às 17h50), envia **1** mensagem: follow-up vencido (2 e 5 dias) ou novo contato. Limite diário configurável (padrão 12). |
| `02-recebimento-e-qualificacao.json` | Recebe as respostas pelo webhook da UAZAPI, a IA conduz a pré-qualificação, atualiza a planilha e avisa o Rafael (5554999251775) quando houver candidato qualificado. Trata o pedido de saída ("SAIR"). |
| `03-resumo-diario.json` | Seg-sex às 12h envia o resumo ao Rafael por WhatsApp. |

## 1. Planilha (Google Sheets)
Crie uma planilha com uma aba chamada **Contatos** e cole o cabeçalho de `modelo-planilha-contatos.csv`.
Você só preenche `nome`, `telefone`, `vaga` (BDR ou Gestor de Projetos) e `nivel`. As demais colunas são controladas pelos workflows.
Copie o **ID da planilha** (trecho da URL entre `/d/` e `/edit`).

## 2. Credenciais no n8n
- **Google Sheets OAuth2**: associar aos nós "Ler contatos", "Registrar envio...", "Atualizar planilha", "Marcar não contatar".
- **Header Auth "UAZAPI token"**: nome do header `token`, valor = token da instância. Associar a todos os nós "Enviar..." / "Confirmar..." / "Avisar...".
- **Header Auth "Anthropic API"**: nome do header `x-api-key`, valor = chave da Anthropic. Associar ao nó "Chamar IA (Anthropic)" (workflow 02).

Nunca grave tokens nos arquivos nem no chat.

## 3. Config (primeiro nó de cada workflow)
- `sheet_id`: ID da planilha.
- Workflow 01: `ativo` (**false** por padrão: nada é enviado), `vaga_ativa` ("BDR" ou "Gestor de Projetos"), `nivel_ativo` (opcional), `limite_diario` (12).
- Workflow 03: `vaga_ativa` e `nivel_ativo` só aparecem no cabeçalho do resumo.
- Workflow 02: `modelo_ia` (padrão `claude-sonnet-5-5`) e `notificar_numero`.

Antes de ligar o disparo, combine com o Rafael qual vaga, nível e base ativar.

## 4. Webhook da UAZAPI
Ative o workflow 02, copie a **Production URL** do nó "Webhook UAZAPI" e configure:

```bash
curl -X POST "https://v4fonta26uazapicom.uazapi.com/webhook" \
  -H "Content-Type: application/json" -H "token: $UAZAPI_TOKEN" \
  -d '{"enabled":true,"url":"URL_DE_PRODUCAO_DO_N8N","events":["messages"],"excludeMessages":["wasSentByApi","fromMeYes","isGroupYes"]}'
```

## 5. Teste antes de ligar
1. Planilha com 2 ou 3 contatos de teste (seus números), `ativo = true` só no workflow 01.
2. Execute o workflow 01 manualmente e confira a mensagem recebida.
3. Responda e veja a IA conduzir a conversa, a planilha atualizar e o aviso chegar ao Rafael.
4. Teste "SAIR".
5. Só então carregue a base real.

## Regras embutidas
- Disparos novos: seg-sex, 9h às 17h50 (horário de Brasília), 1 a cada 10 min + espera aleatória de até 90 s.
- Até 2 follow-ups (2 e 5 dias após o primeiro contato) para quem não respondeu.
- Respostas a candidatos entre 7h e 22h; fora disso aguardam até as 7h.
- "SAIR" (ou equivalente) encerra os contatos, confirma e marca "não contatar".
- Candidato `qualificado`, `não qualificado`, `sem interesse`, `não contatar` ou `revisão manual` não recebe mais respostas automáticas (o Rafael assume).
- A IA só marca "qualificado" com todos os critérios confirmados. Se houver inconsistência ou 14 respostas sem decisão, vai para "revisão manual" e o Rafael é avisado.
- Mensagens fora do padrão (áudio, imagem) pedem que o candidato escreva em texto.

## Limitações
- Os workflows não foram executados em um n8n real: valide o mapeamento dos nós do Google Sheets na importação (se aparecer alerta de colunas, selecione a aba "Contatos" de novo).
- Se o candidato mandar várias mensagens seguidas, cada uma gera uma resposta. Se isso incomodar, adicionar uma espera de agrupamento.
- Se o Rafael responder manualmente pelo celular, a automação continua respondendo até o status mudar. Marque o status da linha como `revisão manual`.
- O resumo das 12h só funciona com o workflow ativo (guarda a hora do último relatório internamente).
