--teste --

CREATE OR REPLACE TABLE `lakehouse-sbox-credit.sbox_processos.TB_PROPOSTAS_B2e` AS

WITH 
 BASE_CANAIS AS (
  SELECT
     CD_SAP 
    ,NM_CANAL
    ,NM_GESTAO1
    ,NM_GESTAO2
    ,NM_GESTAO3
    ,rz_social,nm_pdv_rel
  FROM lakehouse-prd-refined.refined_dimensao_final.vw_dm_carteira -- TAHTO
  GROUP BY ALL
),
base_tratada_ AS (
    -- =================================================================================
    -- ETAPA 1: RENOMEAÇÃO, TIPAGEM E PREPARAÇÃO DE VARIÁVEIS
    -- =================================================================================
    SELECT 
        -- 1.1 Colunas Renomeadas (De -> Para Final)
        NR_PROPOSTA_CLIENTE                                 AS Codigo,--validado
        VL_SOLICITADO                                       AS ValorSolicitado,--validado
        LPAD(CAST(NR_DOCUMENTO AS STRING), 14, '0')         AS Documento,--corrigido e validado
        --SAFE.PARSE_DATE('%d%m%Y', CAST(DT_ADESAO AS STRING)) AS DataAdesao,--corrigido e validado
        SAFE_CAST(
        COALESCE(
            DT_SOLICITACAO, 
            DT_PROPOSTA_PARTICAO,
            SAFE_CAST(DT_ADESAO AS DATETIME)
            ) AS DATE
        ) AS DataAdesao ,--corrigido e validado
        DATE(SAFE_CAST(DT_SOLICITACAO AS TIMESTAMP))        AS DataEnvio,--corggidi e validado
        cast(cast(DS_PONTO_VENDA as int) as string )                                          AS PontoVenda,--validado
        case 
          when cast(TP_PESSOA as string) in  ('1','CPF','Fisica') then 'Pessoa Fisica'  else  'Pessoa Juridica'  end   AS TipoCliente, --corrigido/validado
        DS_STATUS_PROPOSTA                                  AS Status, -- validado
        DS_REGR_DEFIN_MENSAGEM                              AS RegraDecisora, -- validado
        DS_ORIGEM                                           AS Origem, --validado
        NR_MATRICULA_VENDEDOR                               AS MatriculaVendedor,--validado
        NM_CLIENTE                                          AS Cliente,--validado
        
        -- Renomeações Solicitadas Agora
       -- CD_CLASSIFICACAO_MOVEL                              AS CANAL_CONSOLIDADO,
        --CD_CLASSIFICACAO_FIBRA                            , -- AS CANAL_PCO,
        CD_CLASSIFICACAO_MOVEL                            ,  --AS CANAL,
        -- 1.2 Variáveis para Regras de Negócio (Nomes exatos da lógica)
        SAFE_CAST(DS_SCORE_CUSTOMIZADO AS INT64)            AS SCORE, --validado 
        B.CD_LETRA                                AS COD_MAILING, -- Placeholder: Não identificado na origem

        -- Lógica do EXTRA_TEXTO_01 (Baseado no CANAL_PCO/CD_CLASSIFICACAO_FIBRA)
        CASE 
            WHEN CD_CLASSIFICACAO_FIBRA IS NULL THEN 'OUTR' 
            ELSE CD_CLASSIFICACAO_FIBRA 
        END                                                 AS CD_CLASSIFICACAO_FIBRA, -- validado antigamente extra_texto_01

        -- 1.3 Colunas Nulas Solicitadas (Estrutura legada)
        CAST(NULL AS STRING)                                AS HoraEnvio,-- n tem e não precisa
        CAST(NULL AS STRING)                                AS RG,-- n tem e não precisa
        DT_NASCIMENTO                                 AS Nascimento_Fundacao,--validado

        -- 1.4 Demais Colunas (Originais, mantendo nomes do Lake)
        ID_PROPOSTA, 
        DT_SOLICITACAO,
        DT_PROPOSTA_PARTICAO, 
        TP_PESSOA, 
        CD_INSTITUICAO, 
        NM_MAE, 
        DT_NASCIMENTO, 
        CD_CEP, 
        DS_LOGRADOURO, 
        NR_LOGRADOURO, 
        DS_COMPLEMENTO, 
        DS_BAIRRO, 
        DS_CIDADE, 
        CD_UF, 
        CD_DDD, 
        NR_TELEFONE, 
        DS_RAMAL, 
        TP_TELEFONE, 
        DS_CATEGORIA_PRODUTO, 
        DS_MATRICULA_OPERADOR, 
        VL_TAXA_INSTALACAO, 
        FG_BIOMETRIA, 
        DS_SEGMENTACAO_CLIENTE, 
        DS_EMAIL_REP_LEGAL, 
        NR_DOC_REP_LEGAL, 
        NM_REP_LEGAL, 
        DS_POSSUI_WPP, 
        DS_REASONCODECREDITO  , 
        DS_PLANORECOMENDADO, 
        DS_REASONCODEPREVENCAO, 
        DS_REASONCODEATUAL, -- Usado na lógica final
        DS_DECISAOFINAL, 
        DT_INICIO_MOTOR, 
        DT_FIM_MOTOR, 
        DH_INICIO_EXECUCAO, 
        DH_FIM_EXECUCAO, 
        DS_REGR_DEFIN_NOME, 
        DS_BUREAU_SERVICO, 
        DS_RESPOSTA_SUCESSO, 
        DS_RESULTADO_BUREAU, 
        DS_STATUS_RECEITA, 
        DS_POSSE_CARTAO, 
        DT_ATUALIZACAO, 
        FG_RESTRITIVO, 
        DS_SCORE_CUSTOMIZADO, -- Mantendo original também caso precise
        DS_ABERTURA, 
        CD_CLUSTER_FIXA,
        -- CD_CLASSIFICACAO_MOVEL e FIBRA já foram renomeados acima
         CD_SAP
         ,NM_CANAL
        ,NM_GESTAO1
        ,NM_GESTAO2
        ,NM_GESTAO3
        ,rz_social
        ,nm_pdv_rel
    FROM `lakehouse-prd-refined.refined_motor_pii_final.vw_ft_motor_b2e_pii` A
    left join lakehouse-sbox-credit.sbox_processos.TB_CRDT_CLASSLIST_NOVA B 
    on LPAD(CAST(A.NR_DOCUMENTO AS STRING), 14, '0') = B.NR_PESSOA
    left join BASE_CANAIS C
    ON cast(A.DS_PONTO_VENDA as int) = cast(C.CD_SAP as INT)
    -- Filtro de Data
   -- WHERE DATE(SAFE_CAST(DT_SOLICITACAO AS TIMESTAMP)) < CURRENT_DATE('America/Sao_Paulo')
)
--select * from base_tratada_
,



base_tratada as (SELECT * FROM base_tratada_
-- Filtra para manter apenas a linha mais recente (maior ID_PROPOSTA) para cada Codigo
QUALIFY ROW_NUMBER() OVER(
        PARTITION BY Codigo, DataAdesao 
        ORDER BY ID_PROPOSTA DESC
    ) = 1

)

--select * from base_tratada


,calculos_iniciais AS (
    -- =================================================================================
    -- ETAPA 2: APLICAÇÃO DAS REGRAS INICIAIS (USANDO AS VARIÁVEIS CRIADAS)
    -- =================================================================================
    SELECT 
        *,
        
        -- 2.1 MOTIVO (Lógica Inicial)
        CASE 
            WHEN DS_REASONCODEATUAL in ('DP06') THEN 'Débito Nio'
            WHEN DS_REASONCODEATUAL = 'DP07' THEN 'Débito Fibra'
            WHEN DS_REASONCODEATUAL = 'DP15' THEN 'Cliente possui baixo score'
            WHEN DS_REASONCODEATUAL IN ('DP04', 'DP40') THEN 'Possui divergências cadastrais'
            WHEN DS_REASONCODEATUAL = 'DP08' THEN 'Biometria'
            WHEN DS_REASONCODEATUAL = 'DP01' THEN 'CPF/CNPJ não ativo na Receita Federal'
            WHEN DS_REASONCODEATUAL = 'DP32' THEN 'Informar novos telefones de contato validos'
            WHEN DS_REASONCODEATUAL = 'DP10' THEN 'Idade inferior a 18 anos'
            WHEN DS_REASONCODEATUAL IN ('PP01', 'PP02') THEN 'Aprovado TMP'
            WHEN DS_REASONCODEATUAL = 'PP03' THEN 'Aprovado CC'
            WHEN DS_REASONCODEATUAL = 'RR09' THEN 'Pendente(aprovado crédito)'
           -- WHEN DS_REASONCODEATUAL = 'DP05' then 'Erro ao consultar listas'
            ELSE DS_REASONCODEATUAL 
        END AS MOTIVO,

        -- 2.2 DECISAO_CONSOLIDADA_PREVIA (Será refinada na etapa final)
        CASE 
            WHEN Status LIKE '%RECUSADO%' AND (RegraDecisora LIKE '%CLIENTE NAO POSITIVOU - DP13%' OR RegraDecisora LIKE '%NOTIFICACAO BIOMETRIA%' OR RegraDecisora LIKE '%DP08%') THEN 'ABANDONO'
            WHEN (Status = 'AGUARDANDO POSITIVACAO' AND RegraDecisora LIKE '%BIOMETRIA ENVIO%') OR (Status = 'EM ESPERA' AND RegraDecisora LIKE '%CLASSIFICACAO MEI%') OR (Status = 'EM ESPERA' AND RegraDecisora LIKE '%LISTA PDV - BIOMETRIA%') THEN 'DERIVADO'
            WHEN Status LIKE '%RECUSADO%' AND (RegraDecisora LIKE '%BIOMETRIA ENVIO%' OR RegraDecisora LIKE '%BIOMETRIA REPROVADA%') THEN 'NEGADO'
            WHEN STATUS like '%APROVADO%' THEN 'APROVADO'
            ELSE 'NEGADO' 
        END AS DECISAO_CONSOLIDADA_PREVIA,

        -- 2.3 MOTIVO_ATT
        CASE 
            WHEN Status = 'AGUARDANDO POSITIVACAO' AND RegraDecisora LIKE '%BIOMETRIA ENVIO%' THEN 'Pendente Bio - cliente'
            WHEN Status = 'EM ESPERA' AND RegraDecisora LIKE '%CLASSIFICACAO MEI%' THEN 'Pendente Bio - vendedor'
            WHEN Status = 'EM ESPERA' AND RegraDecisora LIKE '%LISTA PDV - BIOMETRIA%' THEN 'Pendente Bio - vendedor'
            WHEN RegraDecisora LIKE '%BIOMETRIA EM ANALISE%' THEN 'Pendente Bio - cliente'
            WHEN RegraDecisora LIKE '%DADOS RECOMPRA%' THEN 'Recompra'
            WHEN RegraDecisora LIKE '%BIOMETRIA REPROVADA%' AND RegraDecisora LIKE '%DP13%' THEN 'Biometria'
            WHEN (RegraDecisora LIKE '%BLOCKLIST%' OR RegraDecisora LIKE '%CPF DESLOCADO%' OR RegraDecisora LIKE '%RISCO DE FRAUDE REPROVADO%' OR RegraDecisora LIKE '%CLEARSALE - ERRO%') THEN 'Outros Fraude'
            WHEN Status LIKE '%RECUSADO%' AND RegraDecisora LIKE '%CLIENTE NAO POSITIVOU%' THEN 'Desistência Bio - Cliente'
            WHEN Status LIKE '%RECUSADO%' AND RegraDecisora LIKE '%DP08%' THEN 'Desistência Vendedor'
            WHEN Status LIKE '%RECUSADO%' AND RegraDecisora LIKE '%BIOMETRIA ENVIO%' THEN 'Erro Envio Link'
            WHEN Status LIKE '%RECUSADO%' AND RegraDecisora LIKE '%BIOMETRIA REPROVADA%' THEN 'Biometria'
            WHEN RegraDecisora LIKE '%DP06%' THEN 'Débito Nio'
            WHEN RegraDecisora LIKE '%DP07%' THEN 'Débito Fibra'
            WHEN RegraDecisora LIKE '%DP15%' THEN 'Cliente possui baixo score'
            WHEN (RegraDecisora LIKE '%DP04%' OR RegraDecisora LIKE '%DP40%' OR RegraDecisora LIKE '%RR04%' OR RegraDecisora LIKE '%UF - VINCULADA%') THEN 'Possui divergências cadastrais'
            WHEN RegraDecisora LIKE '%DP08%' THEN 'Biometria'
            WHEN RegraDecisora LIKE '%DP01%' THEN 'CPF/CNPJ não ativo na Receita Federal'
            WHEN RegraDecisora LIKE '%DP32%' THEN 'Informar novos telefones de contato validos'
            WHEN RegraDecisora LIKE '%DP10%' THEN 'Idade inferior a 18 anos'
            WHEN RegraDecisora LIKE '%PP01%' OR RegraDecisora LIKE '%PP02%' THEN 'Aprovado TMP'
            WHEN RegraDecisora LIKE '%PP03%' OR RegraDecisora LIKE '%APROVACAO CREDITO%' THEN 'Aprovado CC'
            WHEN RegraDecisora LIKE '%WHITELIST%' OR RegraDecisora LIKE '%BIOMETRIA APROVADA%' THEN 'Aprovado CC'
            WHEN RegraDecisora LIKE '%RR09%' THEN 'Pendente(aprovado crédito)'
            ELSE RegraDecisora
        END AS MOTIVO_ATT,

        -- 2.4 COD_ATUAL_CREDITO (Usa as variáveis SCORE, CD_CLASSIFICACAO_MOVEL, CD_CLASSIFICACAO_FIBRA definidas na CTE anterior)
        CASE 
            WHEN RegraDecisora = 'SCORE BAIXO - DP15' THEN 'DP15'
            WHEN RegraDecisora = 'CNPJ ATIVO - DP01' THEN 'DP01'
            WHEN RegraDecisora = 'CLASSIFICACAO NAO AVALIADA - DP15' THEN 'DP15'
            WHEN RegraDecisora = 'CLIENTE INADIMPLENTE - DP06' THEN 'DP06'
            WHEN RegraDecisora = 'RAZAO SOCIAL - MEI - DP15' THEN 'DP15'
            WHEN RegraDecisora = 'RISCO DE FRAUDE APROVADO' and DS_REASONCODECREDITO = 'PP02' then 'PP02'
            WHEN RegraDecisora = 'RISCO DE FRAUDE APROVADO' and DS_REASONCODECREDITO = 'PP03' then 'PP03'
            WHEN RegraDecisora = 'CPF REGULAR - DP01' THEN 'DP01'
            ELSE 
                CASE 
                    WHEN UPPER(TipoCliente) IN ('PESSOA JURIDICA','PESSOA JURÍDICA') THEN 
                        CASE WHEN COD_MAILING = 'K' THEN 'PP03' ELSE 'PP02' END 
                    ELSE 
                        -- Lógica Pessoa Física
                        CASE 
                            WHEN SCORE >= 495 THEN 'PP02' 
                            ELSE 
                                CASE 
                                    WHEN DataEnvio <= '2025-11-13' THEN 
                                        CASE 
                                            WHEN CD_CLASSIFICACAO_MOVEL NOT IN ('DIGI','INDR') THEN CASE WHEN SCORE BETWEEN 400 AND 495 THEN 'PP03' ELSE 'PP02' END 
                                            WHEN CD_CLASSIFICACAO_MOVEL = 'DIGI' THEN CASE WHEN SCORE >= 350 THEN 'PP02' ELSE 'DP15' END 
                                            WHEN CD_CLASSIFICACAO_MOVEL = 'INDR' THEN 
                                                CASE WHEN CD_CLASSIFICACAO_FIBRA = 'INBO' THEN CASE WHEN SCORE >= 400 THEN 'PP02' ELSE 'DP15' END 
                                                ELSE CASE WHEN SCORE BETWEEN 400 AND 480 THEN 'PP03' ELSE 'PP02' END END 
                                        END 
                                    ELSE 
                                        -- DataEnvio > 2025-11-13
                                        CASE 
                                            WHEN CD_CLASSIFICACAO_MOVEL NOT IN ('DIGI','INDR') THEN CASE WHEN SCORE BETWEEN 400 AND 495 THEN 'PP03' ELSE 'PP02' END 
                                            WHEN CD_CLASSIFICACAO_MOVEL = 'DIGI' THEN CASE WHEN SCORE >= 350 THEN 'PP02' ELSE 'DP15' END 
                                            WHEN CD_CLASSIFICACAO_MOVEL = 'INDR' THEN 
                                                CASE WHEN CD_CLASSIFICACAO_FIBRA = 'INBO' THEN CASE WHEN SCORE >= 400 THEN 'PP02' ELSE 'DP15' END 
                                                ELSE CASE WHEN SCORE BETWEEN 400 AND 480 THEN 'PP03' ELSE 'PP02' END END 
                                        END 
                                END 
                        END 
                END 
        END AS COD_ATUAL_CREDITO_MANUAL

    FROM base_tratada
)

-- =================================================================================
-- ETAPA 3: REFINAMENTO FINAL E GERAÇÃO DA TABELA
-- =================================================================================


--FROM calculos_iniciais









, pre_consolidacao AS (
    SELECT 
        *,
        -- Lógica base da Decisão (Etapa 3.1 original)
        CASE 
            WHEN Status IN ('DERIVAR MESA', 'EM ANALISE', 'EM PROCESSAMENTO') THEN 'DERIVADO'
            WHEN Status LIKE '%APROVADO%' THEN 'APROVADO'
            WHEN Status LIKE '%RECUSADO%' AND (RegraDecisora LIKE '%BIOMETRIA ENVIO%' OR RegraDecisora LIKE '%CLIENTE NAO POSITIVOU - DP13%' OR RegraDecisora LIKE '%NOTIFICACAO BIOMETRIA%' OR RegraDecisora LIKE '%DP08%') THEN 'ABANDONO'
            WHEN Status LIKE '%RECUSADO%' AND (RegraDecisora LIKE '%BIOMETRIA REPROVADA - DP13%' OR RegraDecisora LIKE '%BLOCKLIST CEP - DP04%' OR RegraDecisora LIKE '%BLOCKLIST CPF - DP04%' OR RegraDecisora LIKE '%BLOCKLIST TELEFONE - DP04%' OR RegraDecisora LIKE '%CLASSIFICACAO NAO AVALIADA - DP15%' OR RegraDecisora LIKE '%CLEARSALE - ERRO%' OR RegraDecisora LIKE '%CLIENTE INADIMPLENTE - DP06%' OR RegraDecisora LIKE '%CPF REGULAR - DP01%' OR RegraDecisora LIKE '%DADOS RECOMPRA - DP04%' OR RegraDecisora LIKE '%RISCO DE FRAUDE REPROVADO - DP40%' OR RegraDecisora LIKE '%SCORE BAIXO - DP15%') THEN 'NEGADO'
            ELSE DECISAO_CONSOLIDADA_PREVIA 
        END AS DECISAO_BASE,

        -- Lógica base do Motivo Crédito (Etapa 3.2 original)
        CASE 
            WHEN DS_REASONCODECREDITO = 'PP02' or DS_REASONCODECREDITO is null and DS_REASONCODEATUAL = 'PP02' THEN 'Aprovado TMP'
            WHEN DS_REASONCODECREDITO = 'PP03' or DS_REASONCODECREDITO is null and DS_REASONCODEATUAL = 'PP03' THEN 'Aprovado CC'
            WHEN DS_REASONCODECREDITO = 'DP01' THEN 'CPF/CNPJ não ativo na Receita Federal'
            WHEN DS_REASONCODECREDITO in ('DP06') THEN 'Débito Nio'
            WHEN DS_REASONCODECREDITO = 'DP15' THEN 'Cliente possui baixo score'
            WHEN DS_REASONCODECREDITO = 'DP16' then 'Possui divergências cadastrais'
            WHEN DS_REASONCODECREDITO = 'DP10' Then 'Idade inferior a 18 anos'
            --WHEN DS_REASONCODECREDITO = 'DP05' then 'Erro ao consultar lista'
            Else 'Outros Fraude'--DS_REASONCODEATUAL 
        END AS MOTIVO_CREDITO,
        CASE 
            WHEN COD_ATUAL_CREDITO_MANUAL = 'PP02' or COD_ATUAL_CREDITO_MANUAL is null and DS_REASONCODEATUAL = 'PP02' THEN 'Aprovado TMP'
            WHEN COD_ATUAL_CREDITO_MANUAL = 'PP03' or COD_ATUAL_CREDITO_MANUAL is null and DS_REASONCODEATUAL = 'PP03' THEN 'Aprovado CC'
            WHEN COD_ATUAL_CREDITO_MANUAL = 'DP01' THEN 'CPF/CNPJ não ativo na Receita Federal'
            WHEN COD_ATUAL_CREDITO_MANUAL = 'DP06' THEN 'Débito Nio'
            WHEN COD_ATUAL_CREDITO_MANUAL = 'DP15' THEN 'Cliente possui baixo score'
            Else DS_REASONCODEATUAL 
        END AS MOTIVO_CREDITO_MANUAL,

        -- Renomeia para facilitar o uso na lógica final
        MOTIVO_ATT AS MOTIVO_BASE
    FROM calculos_iniciais
)

-- =================================================================================
-- ETAPA 4: APLICAÇÃO DOS UPDATES (Refinamento Final)
-- =================================================================================
SELECT
    T1.* EXCEPT(DECISAO_CONSOLIDADA_PREVIA, DECISAO_BASE, MOTIVO_BASE, DS_REASONCODECREDITO),
    DS_REASONCODECREDITO as COD_ATUAL_CREDITO , 

    -- 4.1 DECISAO_ATUAL (Com os Updates aplicados)
    CASE 
        -- Update 2: Divergência Cadastral em Derivado vira Negado
        WHEN T1.MOTIVO_BASE = 'Possui divergências cadastrais' AND T1.DECISAO_BASE = 'DERIVADO' THEN 'Negado'
        -- Update 3: Recompra Aprovada vira Negado
        WHEN T1.MOTIVO_BASE = 'Recompra' AND T1.DECISAO_BASE = 'APROVADO' THEN 'Negado'
  
        WHEN UPPER(T1.DECISAO_BASE) = 'DERIVADO' AND (T1.MOTIVO_BASE = '' OR T1.MOTIVO_BASE IS NULL) THEN 'Negado'
        -- Update 6: Derivado por Fraude vira Negado
        WHEN UPPER(T1.DECISAO_BASE) = 'DERIVADO' AND T1.MOTIVO_BASE = 'Outros Fraude' THEN 'Negado'
        -- Mantém a decisão base calculada se não cair em nenhuma regra acima
        WHEN upper(T1.DECISAO_BASE)  = 'NEGADO' and T1.MOTIVO_BASE ='Pendente(aprovado crédito)' THEN 'Negado'
        ELSE T1.DECISAO_BASE 
    END AS DECISAO_CONSOLIDADA_ATT,

    -- 4.2 MOTIVO_ATUAL (Com os Updates aplicados)
    CASE 
        -- Update 8: Propostas específicas
        -- Update 1: Divergência Cadastral Aprovada puxa o motivo do Crédito
        WHEN T1.MOTIVO_BASE = 'Possui divergências cadastrais' AND T1.DECISAO_BASE = 'APROVADO' THEN T1.MOTIVO_CREDITO
        -- Update 4: Correção de grafia 'desistência'
        WHEN UPPER(T1.DECISAO_BASE) = 'APROVADO' AND T1.MOTIVO_BASE = 'desistência Vendedor' THEN 'Desistência Vendedor'
        -- Update 7: Erro DP05 Negado vira Outros Fraude
        WHEN UPPER(T1.DECISAO_BASE) = 'NEGADO' AND T1.MOTIVO_BASE = 'ERRO AO CONSULTAR CLASSIFICATION LIST - DP05' THEN 'Outros Fraude'
        -- Update 11: Negado sem motivo vira Outros Fraude
        WHEN UPPER(T1.DECISAO_BASE) = 'NEGADO' AND T1.MOTIVO_BASE IS NULL THEN 'Outros Fraude'
        -- Mantém o motivo base se não cair em nenhuma regra
        WHEN upper(T1.DECISAO_BASE)  = 'NEGADO' and T1.MOTIVO_BASE ='Pendente(aprovado crédito)' THEN 'Outros Fraude'
        WHEN upper(T1.DECISAO_BASE)  = 'APROVADO' and T1.MOTIVO_BASE ='RISCO DE FRAUDE APROVADO' and motivo_credito = 'Aprovado CC' THEN 'Aprovado CC'
        WHEN upper(T1.DECISAO_BASE)  = 'APROVADO' and T1.MOTIVO_BASE ='RISCO DE FRAUDE APROVADO' and motivo_credito = 'Aprovado TMP' THEN 'Aprovado TMP'
        WHEN upper(T1.DECISAO_BASE)  = 'DERIVADO' and T1.MOTIVO_BASE ='RISCO DE FRAUDE APROVADO' and motivo_credito in ('Aprovado TMP','Aprovado CC') THEN 'Pendente Bio - cliente'
        ELSE T1.MOTIVO_BASE 

    END AS MOTIVO_ATUAL,--'Pendente Bio - cliente'

    -- 4.3 Razão Code Final
    DS_REASONCODEATUAL AS COD_ATUAL_ATT,

    -- 4.4 Update com JOIN (Vendas Líquidas)
    CASE 
        WHEN T2.nr_documento_pii IS NOT NULL THEN 'SIM' 
        ELSE 'NÃO'
    END AS CLIENTE_VL

FROM pre_consolidacao T1
-- Left Join para trazer a marcação de Vendas Líquidas (Update 12)
LEFT JOIN `lakehouse-prd-refined.refined_crm_pii_final.vw_ft_vendas_pii`   T2
    ON lpad(T1.Documento,14,'0') = lpad(T2.nr_documento_pii,14,'0');

--Failed to parse input string ""
