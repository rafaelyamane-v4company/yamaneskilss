# Recrutamento V4 Fontanella & Co: n8n + UAZAPI

Três workflows para importar no n8n (Workflows → Import from File).

| Arquivo | O que faz |
|---|---|
| `01-disparo-prospeccao.json` | Seg-sáb, a cada 10 min (9h às 17h50), envia **1** mensagem: follow-up vencido (2 e 5 dias) ou novo contato. Limite diário configurável (padrão 12). |
| `02-recebimento-e-qualificacao.json` | Recebe as respostas pelo webhook da UAZAPI (35 nós). Transcreve áudios, junta mensagens seguidas, respeita a pausa quando a equipe responde à mão, a IA conduz a pré-qualificação enviando em sequência com "digitando...", atualiza a planilha e avisa o Rafael (5554999251775) quando houver candidato qualificado. Trata o pedido de saída ("SAIR"). |
| `03-resumo-diario.json` | Seg-sex às 12h envia o resumo ao Rafael por WhatsApp. |

## 1. Planilha (Google Sheets)
Crie uma planilha com uma aba chamada **Contatos** e cole o cabeçalho de `modelo-planilha-contatos.csv`.
Você só preenche `nome`, `telefone`, `vaga` (BDR ou Gestor de Projetos) e `nivel`. As demais colunas são controladas pelos workflows.
Copie o **ID da planilha** (trecho da URL entre `/d/` e `/edit`).

## 2. Credenciais no n8n
- **Google Sheets OAuth2**: associar aos nós "Ler contatos", "Registrar envio...", "Atualizar planilha", "Marcar não contatar".
- **Header Auth "UAZAPI token"**: nome do header `token`, valor = token da instância. Associar a todos os nós "Enviar..." / "Confirmar..." / "Avisar...".
- **OpenAI API** (credencial nativa do n8n): associar aos nós "Chamar IA (OpenAI)" e "Transcreve (OpenAI)" (workflow 02).
- **Postgres**: associar aos nós "Grava..." e "Confere conversa" (workflow 02). Eles usam a tabela `recrutamento_mensagens` (colunas usadas nas consultas: `id`, `message_id`, `chave`, `telefone`, `nome`, `vaga`, `direcao`, `tipo`, `texto`, `decisao`, `enviada_em`). A criação da tabela não está neste repositório: crie antes de ativar o workflow 02.
- A baixa do áudio e os envios usam a mesma credencial Header Auth da UAZAPI.

Nunca grave tokens nos arquivos nem no chat.

## 3. Config (primeiro nó de cada workflow)
- `sheet_id`: ID da planilha.
- Workflow 01: `ativo` (**false** por padrão: nada é enviado), `vaga_ativa` ("BDR" ou "Gestor de Projetos"), `nivel_ativo` (opcional), `limite_diario` (12).
- Workflow 03: `vaga_ativa` e `nivel_ativo` só aparecem no cabeçalho do resumo.
- Workflow 01 e 02: `intervalo_mensagens_s` (padrão 10): tempo entre uma mensagem e outra na mesma conversa.
- Workflow 02: `modelo_ia` (padrão `gpt-4.1`) e `notificar_numero`.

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
- Disparos novos: seg-sáb, 9h às 17h50 (horário de Brasília), 1 a cada 10 min + espera aleatória de até 90 s.
- Número sem WhatsApp (erro "not on WhatsApp" da UAZAPI) no primeiro contato: a linha recebe o status "número sem WhatsApp" e a fila segue para o próximo contato. Outros erros de envio não gravam nada e o contato é tentado de novo no ciclo seguinte.
- Candidato qualificado: além do aviso ao Rafael, o fluxo grava (ou atualiza, sem duplicar pelo telefone) uma linha na aba **Aprovados** da mesma planilha: nome, telefone, vaga, nível, situação, resumo da IA e data/hora da qualificação (Brasília). As colunas "Pontos de atenção", "Call" e "Resultado" ficam para o Rafael preencher. Se a gravação falhar, o aviso ao Rafael não é afetado.
- Conversa parada: se o candidato está "em qualificação", o último item do histórico é da IA e passaram 24 h (constante `HORAS_PARADA` no nó "Escolher próximo envio"), sai **1** lembrete perguntando se ainda faz sentido seguir (inclui a opção SAIR). O status continua "em qualificação", conta no limite diário e fica registrado no histórico (`tipo: lembrete`). Segue a mesma janela do disparo. Se o candidato responder, a IA retoma a conversa.
- Até 2 follow-ups (2 e 5 dias após o primeiro contato) para quem não respondeu.
- Respostas a candidatos entre 7h e 22h; fora disso aguardam até as 7h.
- "SAIR" (ou equivalente) encerra os contatos, confirma e marca "não contatar".
- Candidato `qualificado`, `não qualificado`, `sem interesse`, `não contatar` ou `revisão manual` não recebe mais respostas automáticas (o Rafael assume).
- A IA só marca "qualificado" com todos os critérios confirmados. Se houver inconsistência, vai para "revisão manual" e o Rafael é avisado. Não há teto de mensagens: conversas em andamento seguem até a IA decidir (a única trava é o limite de 10 respostas da IA por hora por número).
- Cada resposta sai em 2 a 4 mensagens curtas, uma por vez: "digitando..." (2 a 6 s conforme o tamanho), envio e pausa para fechar cerca de 10 s entre mensagens. Na prática o intervalo fica em 10 a 15 s por causa da latência da UAZAPI.
- Áudios são baixados e transcritos (OpenAI); a IA responde ao texto transcrito. Se a transcrição falhar, ela pede que o candidato escreva. Imagens e outros formatos também pedem texto.
- Mensagens seguidas do candidato são juntadas: só a execução da última responde a tudo de uma vez.
- Se a equipe responder à mão pelo número, a IA fica calada naquela conversa por 24 h.
- Limite de 10 respostas da IA por hora por número. Se o banco falhar, o fluxo segue respondendo só à mensagem atual.
- Base de conhecimento da IA: horário de atuação, horário comercial das 8h às 18h, de segunda a sexta-feira.

## Limitações
- Ao importar, valide o mapeamento dos nós do Google Sheets (se aparecer alerta de colunas, selecione a aba "Contatos" de novo).
- Os arquivos refletem a versão ao vivo do n8n em 08/12/2026. Alterações feitas direto no n8n precisam ser exportadas de volta para cá. Não republique o workflow 02 a partir destes arquivos sem conferir se há mudanças novas no n8n.
- A janela de resposta (7h às 22h) é do fluxo; o horário de atuação 8h às 18h é só informação que a IA pode dar ao candidato.
- Ainda sem teste ao vivo com candidato real: aviso de qualificado e "SAIR".
- O resumo das 12h só funciona com o workflow ativo (guarda a hora do último relatório internamente).
