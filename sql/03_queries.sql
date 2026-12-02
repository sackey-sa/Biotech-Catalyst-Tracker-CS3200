-- =============================================================
-- 03_queries.sql
-- Every question our database answers.
-- Run after 02_calculations.sql.
--
-- Most queries read from the event_returns view and the
-- window_return function in sql/02_calculations.sql, which compute
-- each event's stock and XBI returns from adjusted closing prices.
-- The same file has a stored procedure, compute_abnormal_returns,
-- that returns every event's abnormal return in one call and flags
-- any event with a missing price. Query 1 shows the full price math
-- by hand. Queries 7 and 10 also use the backend-only event_windows
-- view (5-day returns), created by:  python -m backend.setup_views
--
-- Each query starts with the same header:
--   -- QUERY N
--   -- title: Short name
--   -- question: The question in plain English
--   -- graded: yes | no
-- Only "graded: yes" queries go in the queries PDF.
--
-- "Expected with test data" comments show results on the small fake
-- dataset in sql/01_test_data.sql (used by sql/04_tests.sql).
-- Results on the real data are in group21_queries_and_output.pdf.
--
-- "Abnormal return" = the stock's move minus XBI's move over the
-- event's window: the part of the move caused by the company's own
-- news. The window is 1 trading day for trial readouts and 2 for
-- FDA decisions, whose time of day isn't known (02_calculations.sql).
-- "Move size" = the abnormal return ignoring up or down, so a
-- big drop and a big jump both count as big.
-- =============================================================

USE biotech_catalyst;


-- -------------------------------------------------------------
-- QUERY 1
-- title: Biggest reactions to FDA approvals
-- question: Which FDA approvals produced the largest abnormal returns?
-- graded: yes
--
-- Calculates each approval's 2-day return straight from prices:
-- LAG finds the close before the approval day and LEAD the close
-- on the day after it, so the window covers news that came out
-- during the session or after the close. Those returns are joined
-- twice: once for the company's stock, once for XBI.
-- -------------------------------------------------------------
WITH two_day_returns AS (
  SELECT
    security_id,
    trade_date,
    LEAD(adjusted_close) OVER (PARTITION BY security_id ORDER BY trade_date)
      / LAG(adjusted_close) OVER (PARTITION BY security_id ORDER BY trade_date)
      - 1 AS two_day_return
  FROM prices
)
SELECT
  c.name                                                 AS company,
  d.brand_name                                           AS drug,
  e.trading_day,
  ROUND(stock_win.two_day_return * 100, 2)               AS stock_pct,
  ROUND(xbi_win.two_day_return   * 100, 2)               AS xbi_pct,
  ROUND((stock_win.two_day_return - xbi_win.two_day_return) * 100, 2) AS abnormal_pct
FROM events e
JOIN fda_actions     fa        ON fa.fda_action_id = e.fda_action_id
JOIN drugs           d         ON d.drug_id        = fa.drug_id
JOIN companies       c         ON c.company_id     = e.company_id
JOIN securities      stock     ON stock.company_id = e.company_id
JOIN securities      xbi       ON xbi.ticker       = 'XBI'
JOIN two_day_returns stock_win ON stock_win.security_id = stock.security_id
                              AND stock_win.trade_date  = e.trading_day
JOIN two_day_returns xbi_win   ON xbi_win.security_id   = xbi.security_id
                              AND xbi_win.trade_date    = e.trading_day
WHERE e.outcome = 'approved'
ORDER BY abnormal_pct DESC;

-- Expected with test data:
--   company       drug       trading_day  stock_pct  xbi_pct  abnormal_pct
--   Acme Bio      Acmezumab  2024-03-11      10.15     1.00          9.15
--   Gamma Pharma  Gammanib   2024-03-12       1.39    -0.49          1.87
--   Gamma Pharma  Gammavir   2024-03-13      -7.84    -0.49         -7.35
-- (Gammavir's window, March 13-14, includes Gamma's failed trial on the 14th.)


-- -------------------------------------------------------------
-- QUERY 2
-- title: Good news vs. bad news
-- question: Does bad news move stocks more than good news?
-- graded: yes
--
-- Groups events into good news (approved, positive results) and
-- bad news (rejected, negative results), then compares them.
-- It reads the event_returns view (sql/02_calculations.sql), which
-- joins events to companies and to securities twice (the stock and
-- XBI) and computes each return from prices with window_return().
--
-- Outlier: Scholar Rock's SAPPHIRE readout (+363%, Oct 2024) is in
-- good news. On the real data (36 companies, from 2015), good news
-- has an average abnormal return of +8.76% and an average move size
-- of 12.64% with it, and +4.68% and 8.61% without it.
-- -------------------------------------------------------------
SELECT
  CASE
    WHEN outcome IN ('approved', 'positive') THEN 'good news'
    WHEN outcome IN ('rejected', 'negative') THEN 'bad news'
    ELSE 'mixed'
  END                                      AS news_type,
  COUNT(*)                                 AS events,
  ROUND(AVG(abnormal_return) * 100, 2)     AS avg_abnormal_pct,
  ROUND(AVG(ABS(abnormal_return)) * 100, 2) AS avg_move_size_pct
FROM event_returns
WHERE abnormal_return IS NOT NULL
GROUP BY news_type
ORDER BY avg_move_size_pct DESC;

-- Expected with test data:
--   news_type  events  avg_abnormal_pct  avg_move_size_pct
--   bad news        2            -25.87              25.87
--   good news       3              1.22               6.12


-- -------------------------------------------------------------
-- QUERY 3
-- title: Fewer approved drugs, bigger swings?
-- question: Do companies with fewer approved drugs swing harder?
-- graded: yes
--
-- A subquery counts each company's FDA-approved drugs (from
-- fda_actions), then compares that to how big its stock moves were.
-- Drugs that only appear in trials aren't counted: real trials also
-- list placebos, comparators and other companies' drugs. Companies
-- with no approvals show 0 (LEFT JOIN) instead of disappearing.
-- -------------------------------------------------------------
SELECT
  c.name                                       AS company,
  COALESCE(approved.drugs, 0)                  AS approved_drugs,
  COUNT(er.event_id)                           AS events,
  ROUND(AVG(ABS(er.abnormal_return)) * 100, 2) AS avg_move_size_pct
FROM companies c
LEFT JOIN (
  SELECT company_id, COUNT(DISTINCT drug_id) AS drugs
  FROM fda_actions
  GROUP BY company_id
) AS approved            ON approved.company_id = c.company_id
JOIN event_returns er    ON er.company_id       = c.company_id
WHERE er.abnormal_return IS NOT NULL
GROUP BY c.company_id, c.name, approved.drugs
ORDER BY approved_drugs, avg_move_size_pct DESC;

-- Expected with test data:
--   company            approved_drugs  events  avg_move_size_pct
--   Beta Therapeutics               0       1              44.51
--   Acme Bio                        1       1               9.15
--   Gamma Pharma                    2       3               5.48
-- (Gamma's GX-204 is only in a trial, so it isn't counted.)


-- -------------------------------------------------------------
-- QUERY 4
-- title: Stock moves by trial phase
-- question: How do stock moves differ by trial phase?
-- graded: yes
--
-- Each event is counted once, under one phase:
--   * Trial results use their own trial's phase.
--   * FDA decisions use the drug's highest phase before approval:
--     events -> fda_actions -> drugs -> trial_drugs -> trials, keeping
--     Phase 1-3 trials (Phase 4 comes after approval) that started on
--     or before the decision. A drug goes through every phase, so
--     without this an approval would be counted under each of them.
--     MAX works because the phase names sort in order (PHASE1 <
--     PHASE1/PHASE2 < PHASE2 < PHASE2/PHASE3 < PHASE3).
--
-- Limitation: an approval only counts if its drug can be matched to a
-- trial. openFDA and ClinicalTrials.gov often name the same drug
-- differently (a brand name like JOURNAVX vs. a chemical name or a
-- development code like VX-548), so they end up as separate drug rows
-- and some approvals have no phase. On the real data (36 companies,
-- from 2015), 22 of the 86 approvals with prices match a trial.
--
-- Outlier: Scholar Rock's SAPPHIRE readout (+363%, Oct 2024) is a
-- Phase 3 result. On the real data, Phase 3 has an average move size
-- of 33.11% with it and 15.74% without it.
-- -------------------------------------------------------------
SELECT
  phase,
  COUNT(*)                                  AS events,
  ROUND(AVG(ABS(abnormal_return)) * 100, 2) AS avg_move_size_pct
FROM (
  -- Trial results: the trial's own phase
  SELECT er.event_id, t.phase, er.abnormal_return
  FROM event_returns er
  JOIN trials t ON t.nct_number = er.nct_number
  WHERE er.abnormal_return IS NOT NULL

  UNION ALL

  -- FDA decisions: the drug's highest phase before the decision
  SELECT er.event_id, MAX(t.phase), er.abnormal_return
  FROM event_returns er
  JOIN fda_actions fa ON fa.fda_action_id = er.fda_action_id
  JOIN trial_drugs td ON td.drug_id       = fa.drug_id
  JOIN trials t       ON t.nct_number     = td.nct_number
  WHERE er.abnormal_return IS NOT NULL
    AND t.phase IN ('PHASE1', 'PHASE1/PHASE2', 'PHASE2', 'PHASE2/PHASE3', 'PHASE3')
    AND (t.start_date IS NULL OR t.start_date <= fa.action_date)
  GROUP BY er.event_id, er.abnormal_return
) AS event_phases
GROUP BY phase
ORDER BY phase;

-- Expected with test data:
--   phase   events  avg_move_size_pct
--   PHASE2       1               7.22
--   PHASE3       3               6.12
-- (Beta's rejection has no trial or FDA record, so it isn't counted.)


-- -------------------------------------------------------------
-- QUERY 5
-- title: Phase 3 leaders and their moves
-- question: Which companies have the most Phase 3 trials, and how big were their stock moves?
-- graded: yes
--
-- A subquery counts each company's Phase 3 trials; a second
-- subquery finds its average move size.
-- -------------------------------------------------------------
SELECT
  c.name                    AS company,
  phase3.phase3_trials,
  (SELECT ROUND(AVG(ABS(er.abnormal_return)) * 100, 2)
   FROM event_returns er
   WHERE er.company_id = c.company_id
     AND er.abnormal_return IS NOT NULL) AS avg_move_size_pct
FROM companies c
JOIN (
  SELECT company_id, COUNT(*) AS phase3_trials
  FROM trials
  WHERE phase = 'PHASE3'
  GROUP BY company_id
) AS phase3 ON phase3.company_id = c.company_id
ORDER BY phase3.phase3_trials DESC, c.name;

-- Expected with test data:
--   company            phase3_trials  avg_move_size_pct
--   Gamma Pharma                   2               5.48
--   Acme Bio                       1               9.15
--   Beta Therapeutics              1              44.51


-- -------------------------------------------------------------
-- QUERY 6
-- title: Moves beyond twice the sector
-- question: Which events moved more than twice the sector's average move over the same number of days?
-- graded: yes
--
-- A subquery finds XBI's average move size over 1 trading day and
-- over 2 (LAG = the close before, LEAD = the close after, as in
-- Query 1). Each event is compared with the window it's measured
-- over: 1 day for trial readouts, 2 for FDA decisions. A 2-day move
-- is naturally bigger than a 1-day one, so one daily threshold would
-- let FDA decisions pass too easily.
--
-- Baseline: on the real data (36 companies, from 2015), 54% of
-- events pass, while on ordinary days (no event within 3 days) the
-- same stocks beat the same thresholds 23-26% of the time.
-- -------------------------------------------------------------
SELECT
  er.event_id,
  er.company_name,
  er.outcome,
  er.trading_day,
  er.window_days,
  ROUND(er.abnormal_return * 100, 2)   AS abnormal_pct,
  ROUND(2 * IF(er.window_days = 2, sector.avg_move_2d, sector.avg_move_1d) * 100, 2) AS threshold_pct
FROM event_returns er
CROSS JOIN (
  SELECT AVG(ABS(xbi.return_1d)) AS avg_move_1d,
         AVG(ABS(xbi.return_2d)) AS avg_move_2d
  FROM (
    SELECT
      p.adjusted_close
        / LAG(p.adjusted_close) OVER (ORDER BY p.trade_date) - 1 AS return_1d,
      LEAD(p.adjusted_close) OVER (ORDER BY p.trade_date)
        / LAG(p.adjusted_close) OVER (ORDER BY p.trade_date) - 1 AS return_2d
    FROM prices p
    JOIN securities s ON s.security_id = p.security_id
    WHERE s.ticker = 'XBI'
  ) AS xbi
) AS sector
WHERE ABS(er.abnormal_return)
      > 2 * IF(er.window_days = 2, sector.avg_move_2d, sector.avg_move_1d)
ORDER BY ABS(er.abnormal_return) DESC;

-- Expected with test data:
--   event_id  company_name       outcome   trading_day  window_days  abnormal_pct  threshold_pct
--          2  Beta Therapeutics  rejected  2024-03-12             2        -44.51           2.27
--          1  Acme Bio           approved  2024-03-11             2          9.15           2.27
--          6  Gamma Pharma       approved  2024-03-13             2         -7.35           2.27
--          5  Gamma Pharma       negative  2024-03-14             1         -7.22           2.00
-- (Gamma's other approval, +1.87% over 2 days, falls below 2.27%.)


-- -------------------------------------------------------------
-- QUERY 7
-- title: Market reaction by catalyst type and outcome
-- question: For each kind of catalyst (FDA decision or trial readout) and each outcome, how many events were there, and how much did the stock beat or trail the XBI biotech index on the day and over the following week?
-- graded: no
--
-- Event-window returns (1 day, or 2 for FDA decisions) come from
-- event_returns; 5-day returns from the backend's event_windows
-- view. Events with a missing price are
-- counted but left out of the averages.
-- -------------------------------------------------------------
SELECT r.event_type,
       r.outcome,
       COUNT(*)                                  AS events,
       ROUND(AVG(r.stock_return) * 100, 2)       AS avg_stock_move_window_pct,
       ROUND(AVG(r.abnormal_return) * 100, 2)    AS avg_abnormal_window_pct,
       ROUND(AVG(w.abnormal_return_5d) * 100, 2) AS avg_abnormal_5d_pct,
       ROUND(MIN(r.abnormal_return) * 100, 2)    AS worst_window_pct,
       ROUND(MAX(r.abnormal_return) * 100, 2)    AS best_window_pct
FROM event_returns r
LEFT JOIN event_windows w ON w.event_id = r.event_id
GROUP BY r.event_type, r.outcome
ORDER BY r.event_type, avg_abnormal_window_pct DESC;


-- -------------------------------------------------------------
-- QUERY 8
-- title: Do later-stage trials move stocks more?
-- question: For trial readouts, how big is the typical stock reaction (in either direction) at each clinical phase, and what share of readouts were positive?
-- graded: no
--
-- Absolute abnormal return measures how much news there was,
-- regardless of direction.
-- -------------------------------------------------------------
SELECT t.phase,
       COUNT(*)                                               AS readouts,
       ROUND(AVG(ABS(r.abnormal_return)) * 100, 2)            AS avg_size_of_move_pct,
       ROUND(100 * SUM(e.outcome = 'positive') / COUNT(*), 1) AS pct_positive,
       ROUND(AVG(t.enrollment))                               AS avg_enrollment
FROM events e
JOIN trials t         ON t.nct_number = e.nct_number
JOIN event_returns r  ON r.event_id = e.event_id
WHERE e.event_type = 'trial_readout'
GROUP BY t.phase
ORDER BY avg_size_of_move_pct DESC;


-- -------------------------------------------------------------
-- QUERY 9
-- title: Biggest drops after failed trials
-- question: Which negative or mixed trial readouts caused the largest one-day drops relative to XBI, and what disease and drug were being tested?
-- graded: no
--
-- Events with a missing price are skipped: MySQL sorts NULL first,
-- so they would otherwise top the list. Conditions and drugs are
-- LEFT JOINs, so a trial with none recorded still appears (with an
-- empty cell) instead of dropping out.
-- -------------------------------------------------------------
SELECT c.name                                                   AS company,
       s.ticker,
       e.trading_day,
       t.nct_number,
       t.phase,
       GROUP_CONCAT(DISTINCT co.condition_name SEPARATOR '; ')  AS conditions,
       GROUP_CONCAT(DISTINCT d.active_ingredient SEPARATOR '; ') AS drugs,
       e.outcome,
       ROUND(r.abnormal_return * 100, 2)                        AS abnormal_1d_pct
FROM events e
JOIN companies c              ON c.company_id = e.company_id
JOIN securities s             ON s.company_id = c.company_id
JOIN trials t                 ON t.nct_number = e.nct_number
LEFT JOIN trial_conditions tc ON tc.nct_number = t.nct_number
LEFT JOIN conditions co       ON co.condition_id = tc.condition_id
LEFT JOIN trial_drugs td      ON td.nct_number = t.nct_number
LEFT JOIN drugs d             ON d.drug_id = td.drug_id
JOIN event_returns r          ON r.event_id = e.event_id
WHERE e.outcome IN ('negative', 'mixed')
  AND r.abnormal_return IS NOT NULL
GROUP BY e.event_id, c.name, s.ticker, e.trading_day, t.nct_number, t.phase, e.outcome, r.abnormal_return
ORDER BY r.abnormal_return
LIMIT 10;


-- -------------------------------------------------------------
-- QUERY 10
-- title: FDA approvals vs. remaining pipeline
-- question: For each FDA approval, how did the stock do against XBI over the following week, and how many other trials did the company still have running at the time?
-- graded: no
--
-- The correlated subquery counts trials that started before the
-- decision and had not completed by then. 5-day returns come from
-- the backend's event_windows view. Approvals without prices (e.g. a
-- company not yet listed in the US at the time) are skipped.
-- Approvals are measured over a 2-day window (see 02_calculations.sql).
-- -------------------------------------------------------------
SELECT c.name                                       AS company,
       s.ticker,
       COALESCE(d.brand_name, d.active_ingredient)  AS drug,
       fa.application_number,
       fa.action_date,
       ROUND(r.abnormal_return * 100, 2)            AS abnormal_2d_pct,
       ROUND(w.abnormal_return_5d * 100, 2)         AS abnormal_5d_pct,
       (SELECT COUNT(*)
          FROM trials t
         WHERE t.company_id = c.company_id
           AND t.start_date <= fa.action_date
           AND (t.completion_date IS NULL OR t.completion_date > fa.action_date)) AS trials_running_at_decision
FROM fda_actions fa
JOIN events e             ON e.fda_action_id = fa.fda_action_id
JOIN companies c          ON c.company_id = fa.company_id
JOIN securities s         ON s.company_id = c.company_id
JOIN drugs d              ON d.drug_id = fa.drug_id
JOIN event_returns r      ON r.event_id = e.event_id
LEFT JOIN event_windows w ON w.event_id = e.event_id
WHERE e.outcome = 'approved'
  AND r.abnormal_return IS NOT NULL
ORDER BY abnormal_5d_pct DESC;


-- -------------------------------------------------------------
-- QUERY 11
-- title: How fast does news reach the SEC?
-- question: For events backed by an SEC filing, how many hours passed between the news and the filing's acceptance, and did after-hours news get filed more slowly?
-- graded: no
--
-- After-hours = news at or after 4pm New York time, which trades the
-- next day. Timestamps are UTC, so the derived table converts them:
-- New York is UTC-4 during daylight saving time and UTC-5 otherwise
-- (4pm = 20:00 UTC in summer, 21:00 UTC in winter). US daylight saving
-- runs from the second Sunday of March at 07:00 UTC to the first Sunday
-- of November at 06:00 UTC. Worked out here because MySQL often has no
-- time zone tables, so CONVERT_TZ(..., 'America/New_York') returns NULL.
--
-- Events whose time *is* the filing's acceptance time are skipped:
-- the pipeline dates FDA approvals by that day's 8-K, so their lag is
-- 0 by definition. What's left are events timed from a press release.
-- -------------------------------------------------------------
SELECT e.event_type,
       CASE WHEN TIME(ny.ny_time) >= '16:00:00' THEN 'after close' ELSE 'before/during market' END AS news_timing,
       COUNT(*)                                                                   AS events,
       ROUND(AVG(TIMESTAMPDIFF(MINUTE, e.event_timestamp, f.acceptance_timestamp)) / 60, 1) AS avg_hours_to_filing,
       ROUND(MAX(TIMESTAMPDIFF(MINUTE, e.event_timestamp, f.acceptance_timestamp)) / 60, 1) AS slowest_hours,
       SUM(f.filing_date > DATE(ny.ny_time))                                      AS filed_next_day_or_later
FROM events e
JOIN filings f ON f.accession_number = e.accession_number
JOIN (
  SELECT d.event_id,
         d.ts - INTERVAL IF(d.ts >= d.dst_start AND d.ts < d.dst_end, 4, 5) HOUR AS ny_time
  FROM (
    SELECT y.event_id,
           y.ts,
           TIMESTAMP(y.mar1 + INTERVAL ((8 - DAYOFWEEK(y.mar1)) % 7 + 7) DAY, '07:00:00') AS dst_start,
           TIMESTAMP(y.nov1 + INTERVAL ((8 - DAYOFWEEK(y.nov1)) % 7) DAY, '06:00:00')     AS dst_end
    FROM (
      SELECT event_id,
             event_timestamp                                         AS ts,
             MAKEDATE(YEAR(event_timestamp), 1) + INTERVAL 2 MONTH   AS mar1,
             MAKEDATE(YEAR(event_timestamp), 1) + INTERVAL 10 MONTH  AS nov1
      FROM events
    ) AS y
  ) AS d
) AS ny ON ny.event_id = e.event_id
WHERE f.acceptance_timestamp IS NOT NULL
  AND e.event_timestamp <> f.acceptance_timestamp
GROUP BY e.event_type, news_timing
ORDER BY e.event_type, news_timing;


-- -------------------------------------------------------------
-- QUERY 12
-- title: Disease areas scorecard
-- question: For each disease area, how many trials and companies are working on it, how many readouts have there been, and what was the average market reaction to those readouts?
-- graded: no
--
-- Uses a derived table of readouts per trial, so trials without a
-- readout still count toward the trial and company totals. Only
-- diseases with at least one readout are shown (top 20): real data
-- has 1,000+ conditions, most with no readouts.
-- -------------------------------------------------------------
SELECT co.condition_name,
       COUNT(DISTINCT t.nct_number)                AS trials,
       COUNT(DISTINCT t.company_id)                AS companies,
       COUNT(rd.event_id)                          AS readouts,
       SUM(rd.outcome = 'positive')                AS positive_readouts,
       ROUND(AVG(rd.abnormal_return) * 100, 2)     AS avg_readout_abnormal_1d_pct
FROM conditions co
JOIN trial_conditions tc ON tc.condition_id = co.condition_id
JOIN trials t            ON t.nct_number = tc.nct_number
LEFT JOIN (
    SELECT e.event_id, e.nct_number, e.outcome, r.abnormal_return
    FROM events e
    JOIN event_returns r ON r.event_id = e.event_id
    WHERE e.event_type = 'trial_readout'
) rd ON rd.nct_number = t.nct_number
GROUP BY co.condition_id, co.condition_name
HAVING COUNT(rd.event_id) > 0
ORDER BY readouts DESC, trials DESC
LIMIT 20;
