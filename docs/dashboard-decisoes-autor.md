# Dashboard — Decisões do autor (resolvidas)

Registro das decisões "Decisão pendente" da §17.4, resolvidas pelo autor. São
vinculantes para a implementação (§0.1, §21.2).

## Caso 3 — Pagamento a maior / crédito na fatura (§17.4)

**Decisão: A** — o excedente vira **crédito** que abate automaticamente a fatura seguinte.

- Não reabre períodos anteriores.
- Não gera "despesa negativa".
- Não altera a despesa econômica das compras já reconhecidas.
- O crédito é redutor do saldo devedor da fatura seguinte e persiste até ser consumido.

## Caso 7a — Exceção de competência em compras parceladas (§17.4)

**Decisão: B** — assinaturas/serviços continuados têm competência **distribuída pelos
vencimentos** das parcelas; bens/duráveis e compras pontuais seguem a regra geral
(despesa pelo total, sem juros, na data da compra).

- O critério "serviço continuado × bem" deve ser **explícito e determinístico**
  (não adivinhado por suposição).
- Se faltar campo/flag no schema para marcar o tipo, **propor antes de aplicar** (§0.3).

## Caso 9 — Despesa a pagar (fora do cartão) (§17.4)

**Decisão: B** — a despesa a pagar é reconhecida na competência na **data do vencimento**
(não na data do fato gerador); o caixa registra a saída na data do **pagamento efetivo**.

- Não há obrigação intermediária "a pagar" explícita (sem nova entidade de contas a pagar).
- O vencimento define a competência; o pagamento define o caixa.

## Caso 11 — Reavaliação de ativo e reserva de emergência (§17.4)

**Decisão: 11a = A, 11b = A**

- **Ativos líquidos elegíveis (11a = A):** contas `checking` + `cash` + investimentos
  de **liquidez imediata** (resgate D+0/D+1); exclui veículos, imóveis e
  investimentos de resgate longo.
- **Designação da reserva (11b = A):** flag explícita na conta
  (ex.: `is_emergency_reserve` boolean em `accounts`) — o recurso expressamente
  alocado à reserva de emergência.

## Status

Todas as decisões pendentes da §17.4 foram resolvidas pelo autor (casos 3, 7a, 9 e 11).
