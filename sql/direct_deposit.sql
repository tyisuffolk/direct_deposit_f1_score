MERGE INTO datalake.dev.ddep_cortex_classified t
USING (

    WITH RawData AS (
        SELECT
            r.acctnbr,
            r.rtxnsourcecd,
            rs.rtxnsourcedesc,
            a.branchorgnbr,
            o.orgname,
            r.rtxnnbr,
            r.currrtxnstatcd,
            r.origpostdate,
            r.rtxntypcd,
            rt.custviewyn,
            rt.rtxntypdesc,
            rc.rtxntypcatdesc,
            i.intrtxndesctext,
            e.extrtxndesctext,
            r.tranamt
        FROM TDW_P.ODS_13954.DNA_RTXN r
        LEFT JOIN TDW_P.ODS_13954.DNA_EXTRTXNDESC e
            ON r.extrtxndescnbr = e.extrtxndescnbr
        LEFT JOIN TDW_P.ODS_13954.DNA_INTRTXNDESC i
            ON r.intrrtxndescnbr = i.intrtxndescnbr
        INNER JOIN TDW_P.ODS_13954.DNA_RTXNTYP rt
            ON r.rtxntypcd = rt.rtxntypcd
        INNER JOIN TDW_P.ODS_13954.DNA_RTXNSOURCE rs
            ON r.rtxnsourcecd = rs.rtxnsourcecd
        INNER JOIN TDW_P.ODS_13954.DNA_RTXNTYPCAT rc
            ON rt.rtxntypcatcd = rc.rtxntypcatcd
        INNER JOIN TDW_P.ODS_13954.DNA_ACCT a
            ON r.acctnbr = a.acctnbr
            AND a.current_flag = 1
        INNER JOIN TDW_P.ODS_13954.DNA_ORG o
            ON a.branchorgnbr = o.orgnbr
            AND o.current_flag = 1
        WHERE r.origpostdate >= '2025-06-01'
          AND r.tranamt <> 0
          AND r.current_flag = 1
          AND r.rtxntypcd = 'XDEP'
          AND r.rtxnsourcecd = 'ACH'
          AND e.extrtxndesctext IS NOT NULL

          AND NOT EXISTS (
              SELECT 1
              FROM datalake.dev.ddep_cortex_classified t
              WHERE t.acctnbr = r.acctnbr
                AND t.rtxnnbr = r.rtxnnbr
          )

        ORDER BY r.origpostdate, r.acctnbr, r.rtxnnbr
        LIMIT 10000
    ),

    Classified AS ( 
        SELECT 
            *,
            AI_CLASSIFY(
                extrtxndesctext,
                [
                    'PAYROLL_DIRECT_DEPOSIT',
                    'GOVERNMENT_BENEFIT',
                    'PENSION_RETIREMENT',
                    'EMPLOYER_REIMBURSEMENT',
                    'P2P_TRANSFER',
                    'MERCHANT_REFUND',
                    'OTHER_ACH_CREDIT'
                ]
            ):labels[0]::string AS cortex_match_category
        FROM RawData
    )

    SELECT
        *,
        CASE 
            WHEN cortex_match_category IN (
                'PAYROLL_DIRECT_DEPOSIT',
                'GOVERNMENT_BENEFIT',
                'PENSION_RETIREMENT'
            )
            THEN 'Y'

            WHEN cortex_match_category IN (
                'EMPLOYER_REIMBURSEMENT',
                'OTHER_ACH_CREDIT'
            )
            THEN 'REVIEW'

            ELSE 'N'
        END AS direct_deposit_flag
    FROM Classified

) s
ON t.acctnbr = s.acctnbr
AND t.rtxnnbr = s.rtxnnbr

WHEN NOT MATCHED THEN INSERT (
    acctnbr,
    rtxnsourcecd,
    rtxnsourcedesc,
    branchorgnbr,
    orgname,
    rtxnnbr,
    currrtxnstatcd,
    origpostdate,
    rtxntypcd,
    custviewyn,
    rtxntypdesc,
    rtxntypcatdesc,
    intrtxndesctext,
    extrtxndesctext,
    tranamt,
    cortex_match_category,
    direct_deposit_flag,
    insert_date
)
VALUES (
    s.acctnbr,
    s.rtxnsourcecd,
    s.rtxnsourcedesc,
    s.branchorgnbr,
    s.orgname,
    s.rtxnnbr,
    s.currrtxnstatcd,
    s.origpostdate,
    s.rtxntypcd,
    s.custviewyn,
    s.rtxntypdesc,
    s.rtxntypcatdesc,
    s.intrtxndesctext,
    s.extrtxndesctext,
    s.tranamt,
    s.cortex_match_category,
    s.direct_deposit_flag,
    CURRENT_TIMESTAMP()
);