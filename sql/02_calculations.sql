-- =============================================================
-- 02_calculations.sql
-- How much each stock moved because of its own news.
-- Run after the tables exist. Safe to run again.
-- =============================================================

USE biotech_catalyst;

DROP PROCEDURE IF EXISTS compute_abnormal_returns;
DROP VIEW      IF EXISTS event_returns;
DROP FUNCTION  IF EXISTS event_window_end;
DROP FUNCTION  IF EXISTS window_return;
DROP FUNCTION  IF EXISTS daily_return;


-- -------------------------------------------------------------
-- 1. daily_return: how much one stock moved on one day
--
--    return = today's price / previous trading day's price - 1
--
--    "Previous trading day" = the closest earlier date with a price,
--    so a Monday compares to the Friday before it.
--    Returns NULL if a price is missing.
-- -------------------------------------------------------------
DELIMITER //

CREATE FUNCTION daily_return(stock_id INT, on_date DATE)
RETURNS DECIMAL(12,6)
READS SQL DATA
BEGIN
  DECLARE today_price    DECIMAL(12,4);
  DECLARE previous_price DECIMAL(12,4);

  -- Price on the day itself
  SET today_price = (
    SELECT adjusted_close
    FROM prices
    WHERE security_id = stock_id
      AND trade_date = on_date
  );

  -- Price on the most recent trading day before it
  SET previous_price = (
    SELECT adjusted_close
    FROM prices
    WHERE security_id = stock_id
      AND trade_date < on_date
    ORDER BY trade_date DESC
    LIMIT 1
  );

  IF today_price IS NULL OR previous_price IS NULL THEN
    RETURN NULL;
  END IF;

  RETURN today_price / previous_price - 1;
END //

DELIMITER ;


-- -------------------------------------------------------------
-- 2. window_return: how much one stock moved over a few days
--
--    return = price on last_day / price on the trading day
--             before first_day - 1
--
--    With first_day = last_day this is exactly daily_return.
--    Returns NULL if a price is missing.
-- -------------------------------------------------------------
DELIMITER //

CREATE FUNCTION window_return(stock_id INT, first_day DATE, last_day DATE)
RETURNS DECIMAL(12,6)
READS SQL DATA
BEGIN
  DECLARE end_price   DECIMAL(12,4);
  DECLARE start_price DECIMAL(12,4);

  -- Price at the end of the window
  SET end_price = (
    SELECT adjusted_close
    FROM prices
    WHERE security_id = stock_id
      AND trade_date = last_day
  );

  -- Price on the most recent trading day before the window starts
  SET start_price = (
    SELECT adjusted_close
    FROM prices
    WHERE security_id = stock_id
      AND trade_date < first_day
    ORDER BY trade_date DESC
    LIMIT 1
  );

  IF end_price IS NULL OR start_price IS NULL THEN
    RETURN NULL;
  END IF;

  RETURN end_price / start_price - 1;
END //

DELIMITER ;


-- -------------------------------------------------------------
-- 3. event_window_end: the last trading day of an event's window
--
--    Trial readouts come from press releases with an exact time,
--    so trading_day is the day the news hit: a 1-day window.
--
--    FDA decisions from openFDA only have a date. The news can come
--    during the session or after the close, so the market can react
--    that day or the next. They get a 2-day window: trading_day
--    (the first trading day on or after the decision) plus the next
--    trading day. With one day we missed three of the four biggest
--    approval moves (Aduhelm, Vyondys 53, Ingrezza).
--
--    "Next trading day" uses XBI's price dates as the calendar.
--    Returns NULL if that day isn't loaded yet.
-- -------------------------------------------------------------
DELIMITER //

CREATE FUNCTION event_window_end(kind VARCHAR(50), first_day DATE)
RETURNS DATE
READS SQL DATA
BEGIN
  IF kind <> 'fda_decision' THEN
    RETURN first_day;
  END IF;

  RETURN (
    SELECT MIN(p.trade_date)
    FROM prices p
    JOIN securities s ON s.security_id = p.security_id
    WHERE s.ticker = 'XBI'
      AND p.trade_date > first_day
  );
END //

DELIMITER ;


-- -------------------------------------------------------------
-- 4. event_returns: every event with its abnormal return
--
--    abnormal return = stock's move - XBI's move,
--    both over the event's window (1 day, or 2 for FDA decisions)
--
--    All the queries build on this view.
-- -------------------------------------------------------------
CREATE VIEW event_returns AS
SELECT
  e.event_id,
  e.company_id,
  c.name        AS company_name,
  stock.ticker,
  e.event_type,
  e.outcome,
  e.trading_day,
  event_window_end(e.event_type, e.trading_day)            AS window_end,
  IF(e.event_type = 'fda_decision', 2, 1)                  AS window_days,
  e.nct_number,
  e.fda_action_id,

  window_return(stock.security_id, e.trading_day,
                event_window_end(e.event_type, e.trading_day)) AS stock_return,
  window_return(xbi.security_id, e.trading_day,
                event_window_end(e.event_type, e.trading_day)) AS xbi_return,

  window_return(stock.security_id, e.trading_day,
                event_window_end(e.event_type, e.trading_day))
    - window_return(xbi.security_id, e.trading_day,
                    event_window_end(e.event_type, e.trading_day)) AS abnormal_return

FROM events e
JOIN companies  c     ON c.company_id     = e.company_id
JOIN securities stock ON stock.company_id = e.company_id
JOIN securities xbi   ON xbi.ticker       = 'XBI';


-- -------------------------------------------------------------
-- 5. compute_abnormal_returns: a readable report
--
--    Shows moves as percentages, biggest first.
--    CALL compute_abnormal_returns(NULL);  -- every event
--    CALL compute_abnormal_returns(1);     -- just event 1
-- -------------------------------------------------------------
DELIMITER //

CREATE PROCEDURE compute_abnormal_returns(IN which_event INT)
BEGIN
  SELECT
    event_id,
    company_name,
    event_type,
    outcome,
    trading_day,
    window_days,
    ROUND(stock_return    * 100, 2) AS stock_pct,
    ROUND(xbi_return      * 100, 2) AS xbi_pct,
    ROUND(abnormal_return * 100, 2) AS abnormal_pct,
    IF(abnormal_return IS NULL, 'missing price', 'ok') AS status
  FROM event_returns
  WHERE which_event IS NULL
     OR event_id = which_event
  ORDER BY ABS(abnormal_return) DESC;
END //

DELIMITER ;


-- -------------------------------------------------------------
-- Try it
-- -------------------------------------------------------------
CALL compute_abnormal_returns(NULL);

-- Expected with the test data (biggest moves first):
--   event  company            type           outcome   days  stock    xbi     abnormal  status
--   2      Beta Therapeutics  fda_decision   rejected     2  -45.00   -0.49   -44.51    ok
--   1      Acme Bio           fda_decision   approved     2   10.15    1.00     9.15    ok
--   6      Gamma Pharma       fda_decision   approved     2   -7.84   -0.49    -7.35    ok
--   5      Gamma Pharma       trial_readout  negative     1   -8.20   -0.98    -7.22    ok
--   4      Gamma Pharma       fda_decision   approved     2    1.39   -0.49     1.87    ok
--   3      Acme Bio           trial_readout  positive     1   NULL     0.49     NULL    missing price
-- Event 6's 2-day window (March 13-14) includes Gamma's failed trial on
-- the 14th: a window can pick up other news from the same company.
