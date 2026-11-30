-- =============================================================
-- 04_tests.sql
-- Checks the calculations and queries against answers worked
-- out by hand from 01_test_data.sql.
--
-- How to run:
--   1. Run 01_test_data.sql
--   2. Run 02_calculations.sql
--   3. Run this file. Every row should say PASS.
--
-- Never run 01_test_data.sql on the real database:
-- the fake companies would show up in real results.
-- =============================================================

USE biotech_catalyst;

SELECT
  test,
  expected,
  actual,
  IF(actual <=> expected, 'PASS', 'FAIL') AS result
FROM (

  -- ---------------- Calculations ----------------

  -- 1. One day's return: XBI, Monday March 11 vs Friday March 8
  --    92.10 / 90.30 - 1 = 1.99%
  SELECT 'XBI daily return is 1.99%' AS test,
         '1.99' AS expected,
         CAST(ROUND(daily_return(3, '2024-03-11') * 100, 2) AS CHAR) AS actual

  UNION ALL

  -- 2. Weekend skip: ACME Monday 24.50 / Friday 21.88 - 1 = 11.97%
  SELECT 'Monday compares to Friday (ACME +11.97%)',
         '11.97',
         CAST(ROUND(daily_return(1, '2024-03-11') * 100, 2) AS CHAR)

  UNION ALL

  -- 3. Good news, 2-day window (FDA decisions): Monday March 11 + Tuesday March 12
  --    ACME 24.10 / 21.88 - 1 = 10.15%, XBI 91.20 / 90.30 - 1 = 1.00%
  --    10.15% - 1.00% = 9.15%
  SELECT 'Acme approval abnormal return is +9.15% (2-day window)',
         '9.15',
         CAST(ROUND(abnormal_return * 100, 2) AS CHAR)
  FROM event_returns WHERE event_id = 1

  UNION ALL

  -- 4. Bad news, 2-day window: March 12 + 13
  --    BETA 22.00 / 40.00 - 1 = -45.00%, XBI 91.65 / 92.10 - 1 = -0.49%
  --    -45.00% - (-0.49%) = -44.51%
  SELECT 'Beta rejection abnormal return is -44.51% (2-day window)',
         '-44.51',
         CAST(ROUND(abnormal_return * 100, 2) AS CHAR)
  FROM event_returns WHERE event_id = 2

  UNION ALL

  -- 5. Missing price: no number is made up
  SELECT 'Event with no price returns NULL',
         'NULL',
         IFNULL(CAST(abnormal_return AS CHAR), 'NULL')
  FROM event_returns WHERE event_id = 3

  UNION ALL

  -- 6. No double counting: one row per event
  SELECT 'One result row per event',
         CAST((SELECT COUNT(*) FROM events) AS CHAR),
         CAST(COUNT(*) AS CHAR)
  FROM event_returns

  UNION ALL

  -- ---------------- Queries ----------------

  -- 7. Query 2: bad news average move size = (44.51 + 7.22) / 2 = 25.87%
  --    (exact: (44.5114 + 7.2211) / 2 = 25.866, rounds to 25.87)
  SELECT 'Query 2: bad news moves 25.87% on average',
         '25.87',
         CAST(ROUND(AVG(ABS(abnormal_return)) * 100, 2) AS CHAR)
  FROM event_returns
  WHERE outcome IN ('rejected', 'negative')
    AND abnormal_return IS NOT NULL

  UNION ALL

  -- 8. Query 3: Gamma Pharma has 2 approved drugs (Gammanib, Gammavir).
  --    GX-204 is only in a trial, so it must not be counted.
  SELECT 'Query 3: Gamma Pharma has 2 approved drugs',
         '2',
         CAST(COUNT(DISTINCT drug_id) AS CHAR)
  FROM fda_actions
  WHERE company_id = 3

  UNION ALL

  -- 9. Query 5: Gamma Pharma has 2 Phase 3 trials
  SELECT 'Query 5: Gamma Pharma has 2 Phase 3 trials',
         '2',
         CAST(COUNT(*) AS CHAR)
  FROM trials
  WHERE company_id = 3 AND phase = 'PHASE3'

  UNION ALL

  -- 10. Query 6: four events beat twice XBI's average move (2.00%):
  --     Acme approval 9.15, Beta rejection 44.51, Gamma failed trial 7.22,
  --     and Gamma's second approval 7.35 (its 2-day window, March 13-14,
  --     includes the failed trial the next day; see 02_calculations.sql)
  SELECT 'Query 6: 4 events beat twice the sector move',
         '4',
         CAST(COUNT(*) AS CHAR)
  FROM event_returns er
  WHERE ABS(er.abnormal_return) > 2 * (
    SELECT AVG(ABS(daily_return(p.security_id, p.trade_date)))
    FROM prices p
    JOIN securities s ON s.security_id = p.security_id
    WHERE s.ticker = 'XBI'
  )

  UNION ALL

  -- 11. Query 3: a company with no approvals shows 0, not missing.
  --     Beta's rejection came from a press release, so Beta has no
  --     fda_actions rows.
  SELECT 'Query 3: Beta Therapeutics has 0 approved drugs',
         '0',
         CAST(COALESCE(approved.drugs, 0) AS CHAR)
  FROM companies c
  LEFT JOIN (
    SELECT company_id, COUNT(DISTINCT drug_id) AS drugs
    FROM fda_actions
    GROUP BY company_id
  ) AS approved ON approved.company_id = c.company_id
  WHERE c.company_id = 2

  UNION ALL

  -- 12. Query 4: Acmezumab was tested in Phase 1 and Phase 3 before its
  --     approval (event 1). The approval must be counted once, under
  --     its highest pre-approval phase.
  SELECT 'Query 4: Acme approval counted once, under PHASE3',
         '1 PHASE3',
         CONCAT(COUNT(*), ' ', MAX(phase))
  FROM (
    SELECT er.event_id, MAX(t.phase) AS phase
    FROM event_returns er
    JOIN fda_actions fa ON fa.fda_action_id = er.fda_action_id
    JOIN trial_drugs td ON td.drug_id       = fa.drug_id
    JOIN trials t       ON t.nct_number     = td.nct_number
    WHERE er.event_id = 1
      AND t.phase IN ('PHASE1', 'PHASE1/PHASE2', 'PHASE2', 'PHASE2/PHASE3', 'PHASE3')
      AND (t.start_date IS NULL OR t.start_date <= fa.action_date)
    GROUP BY er.event_id
  ) AS acme_approval

) AS checks;

-- Expected: twelve rows, all PASS.
