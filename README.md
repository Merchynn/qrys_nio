# Legacy Proposal Transformation — BigQuery

Consulta SQL utilizada para transformar e consolidar propostas de um motor de decisão em uma tabela analítica no BigQuery.

## Status

**Projeto legado e ambiente desativado.** A estrutura original foi substituída durante uma migração para uma arquitetura no BigQuery. O arquivo permanece como registro técnico das regras implementadas e do trabalho de migração.

## Arquivo

- `motor_b2e.sql`: cria uma tabela consolidada de propostas, combinando dados do motor, carteira comercial e classificação de mailing.

## Etapas principais

1. prepara dimensões de canais e gestão;
2. renomeia e tipa campos da origem;
3. padroniza documentos e datas;
4. combina informações comerciais e de classificação;
5. remove duplicidades mantendo a proposta mais recente;
6. traduz códigos operacionais em motivos legíveis;
7. consolida decisões como aprovado, negado, abandono ou pendência;
8. materializa uma tabela para consumo analítico.

## Técnicas SQL demonstradas

- BigQuery SQL;
- Common Table Expressions;
- `SAFE_CAST` e conversões tolerantes de data;
- padronização com `LPAD`;
- joins entre fatos e dimensões;
- deduplicação com `ROW_NUMBER` e `QUALIFY`;
- tradução de regras com `CASE`;
- materialização com `CREATE OR REPLACE TABLE`.

## Como estudar ou reutilizar

O SQL possui referências ao ambiente histórico. Para reutilização:

1. substitua projetos, datasets e tabelas;
2. mapeie os códigos de decisão do novo domínio;
3. valide a granularidade por proposta e data;
4. remova campos que não sejam necessários;
5. execute as CTEs separadamente antes da materialização final.

## Limitações

- referências de infraestrutura e regras pertencem ao ambiente legado;
- vários códigos de negócio estão incorporados diretamente em `CASE`;
- há comentários e trechos de validação mantidos no SQL;
- não existem testes automatizados ou dados sintéticos;
- a query não deve ser executada sem adaptação.

## Contexto de portfólio

Este repositório demonstra análise de regras legadas, padronização de dados e migração de uma operação para BigQuery. Ele não representa um produto ativo nem um ambiente atualmente disponível.