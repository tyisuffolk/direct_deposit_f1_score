
SELECT COUNT(*) AS remaining_records
FROM TDW_P.ODS_13954.DNA_RTXN r
LEFT JOIN TDW_P.ODS_13954.DNA_EXTRTXNDESC e
    ON r.extrtxndescnbr = e.extrtxndescnbr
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
  );