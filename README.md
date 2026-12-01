# Biotech Catalyst Tracker (CS 3200)

How do biotech stocks react to FDA decisions and clinical trial results? This project links
companies, their clinical trials (ClinicalTrials.gov), FDA actions (openFDA), SEC filings (EDGAR)
and daily stock prices in MySQL, then measures each event's **abnormal return**: the stock's move
minus the XBI biotech index's move over the same days.

**Contents:** [For graders](#for-graders) · [Run the website](#run-the-website) ·
[Project structure](#project-structure) · [Databases](#databases) ·
[The sql/ files](#the-sql-files) · [Loading real data](#loading-real-data) ·
[Troubleshooting](#troubleshooting)

---

## For graders

Everything is in the database backup, **`projectbackup.sql`** (handed in with the project). It
holds the full real dataset: all 12 tables, the views, and the stored functions and procedure.
You don't need to download any data or run any Python.

**You need:** MySQL 8. Use **either** MySQL Workbench **or** the `mysql` command-line tool, which
comes with every MySQL install (see [Troubleshooting](#troubleshooting) if your terminal can't
find it). Run the terminal commands from the folder that has `projectbackup.sql`, with the
repo's `sql/` folder next to it, or adjust the paths.

### Step 1: Restore the database

**Workbench (Windows, Mac or Linux):** File → Open SQL Script → `projectbackup.sql`, then click
**Execute All** (the plain lightning bolt).

**Terminal:**

| Windows (PowerShell) | Mac or Linux |
|---|---|
| `mysql -u root -p -e "source projectbackup.sql"` | `mysql -u root -p < projectbackup.sql` |

It asks for your MySQL password, creates the `biotech_catalyst` database and fills it.

### Step 2: Check it worked

**Workbench:** run `SELECT COUNT(*) FROM biotech_catalyst.events;` and you should see **141**.

**Terminal:**

| Windows (PowerShell) | Mac or Linux |
|---|---|
| `mysql -u root -p -e "SELECT COUNT(*) FROM biotech_catalyst.events"` | `mysql -u root -p -e "SELECT COUNT(*) FROM biotech_catalyst.events"` |

### Step 3: See the queries

The queries are in `sql/03_queries.sql`. Each one starts with a comment giving its plain-English
question; **Queries 1–6 are the graded ones.**

**Workbench:** open `sql/03_queries.sql` and click **Execute All**. Each query's result opens in
its own tab.

**Terminal** (prints every result as a table):

| Windows (PowerShell) | Mac or Linux |
|---|---|
| `mysql -u root -p -t -e "source sql/03_queries.sql"` | `mysql -u root -p -t < sql/03_queries.sql` |

**Optional:** `CALL compute_abnormal_returns(NULL);` (on `biotech_catalyst`) lists every event
with its abnormal return, biggest first. The website shows the same data with charts and runs
every query live: see [Run the website](#run-the-website). The backup is all it needs.

The tests in `sql/04_tests.sql` run on a small fake data set rather than the backup: see
[Test DB](#test-db).

---

## Run the website

The database must be filled first. The quickest way, for teammates too, is to restore the
backup ([For graders](#for-graders), step 1) instead of rerunning the pipeline; or build a
database as in [Databases](#databases). You also need **Python 3.12** and **Node 20 or newer**.
Run every command in the repo folder.

### One time: set up

| Step | Windows (PowerShell) | Mac or Linux |
|---|---|---|
| 1. Python packages | `python -m venv venv`<br>`.\venv\Scripts\python.exe -m pip install -r requirements.txt` | `python3 -m venv venv`<br>`./venv/bin/pip install -r requirements.txt` |
| 2. Your settings file | `Copy-Item .env.example .env` | `cp .env.example .env` |
| 3. Website packages | `cd frontend`<br>`npm install`<br>`cd ..` | `(cd frontend && npm install)` |

**Copy `.env.example` to `.env` and fill in your own values** (step 2, then open `.env` in any
text editor). For the website you only need `DB_PASSWORD`, your MySQL root password.
`SEC_USER_AGENT` is only needed to run the pipeline. See [About .env](#about-env) for details.

### Every time: start it

Use two terminals, both in the repo folder.

| | Windows (PowerShell) | Mac or Linux |
|---|---|---|
| **Terminal 1: the API** | `.\venv\Scripts\python.exe -m uvicorn backend.main:app --reload --port 8000` | `./venv/bin/uvicorn backend.main:app --reload --port 8000` |
| **Terminal 2: the website** | `cd frontend`<br>`npm run dev` | `cd frontend`<br>`npm run dev` |

Then open **http://localhost:5173**. The API's interactive docs are at http://localhost:8000/docs.
Stop either one with **Ctrl+C**.

### Pages

- **Dashboard**: headline numbers and the average reaction by outcome
- **Events**: every catalyst, with filters and sorting
- **Event detail**: the stock vs XBI for 10 trading days either side, plus the trial or FDA
  action and the SEC filing
- **Companies / company profile**: price history with events marked, pipeline, FDA history,
  filings
- **Trials**: trials by phase, status and condition
- **SQL Showcase**: every query in `sql/03_queries.sql`, graded ones first, each with its
  question, its SQL and a button that runs it live

### About .env

`.env` lives in the repo folder and is never committed. `.env.example` (committed) lists every
setting with a placeholder and a one-line explanation.

- `DB_PASSWORD`: your MySQL root password. If it contains `#`, spaces or quotes, wrap it in
  single quotes: `DB_PASSWORD='p@ss#word'`.
- `SEC_USER_AGENT=Your Name your.email@northeastern.edu`: only needed to run the pipeline. The
  SEC requires a name and email on every request.
- Optional, commented out in `.env.example`: `PIPELINE_START_DATE` (earliest date for filings,
  prices and events; default 2015-01-01) and `DATABASE_URL` (use a different database instead of
  the local MySQL one).
- On Windows, don't create `.env` with `echo ... > .env`: Windows PowerShell 5.1 writes UTF-16,
  and Python then fails with `UnicodeDecodeError`. Copy `.env.example` instead, and save it as
  UTF-8 if your editor asks.

The Windows commands call `.\venv\Scripts\python.exe` directly, so you don't need to activate the
venv (PowerShell often blocks `Activate.ps1`). PyCharm users can keep their own run
configurations in `.run/`; that folder is ignored by git.

---

## Project structure

| Folder or file | What it's for |
|---|---|
| `backend/` | The website's API (FastAPI), the backend-only SQL views, and a demo data generator |
| `data/` | Inputs for the pipeline: the companies to load, and press-release events entered by hand |
| `docs/` | EER diagram and presentation |
| `frontend/` | The website (React + TypeScript, built with Vite) |
| `pipeline/` | Data loaders for SEC EDGAR, openFDA, ClinicalTrials.gov, Yahoo Finance and events |
| `scripts/` | Older helper scripts that nothing else depends on |
| `sql/` | Test data, calculations, all queries and the tests, run in order 01 → 04 |
| `.env.example` | Every setting `.env` can hold, with placeholders: copy it to `.env` |
| `.gitignore` | Files git ignores: `.env`, `venv/`, `node_modules/`, `.run/` and caches |
| `README.md` | This file |
| `database.py` | Database connection (reads `DB_PASSWORD` or `DATABASE_URL` from `.env`) |
| `datacreator.py` | Creates the 12 tables (used for the Test and Demo databases) |
| `models.py` | The schema: the 12 tables as SQLAlchemy models |
| `requirements.txt` | Python packages |
| `run_pipeline.py` | Runs the data loaders in order to build the real database |

**Inside the folders:**

| File | What it is |
|---|---|
| `sql/01_test_data.sql` | Small fake data set with hand-worked answers. **Test databases only** |
| `sql/02_calculations.sql` | The return calculations: `daily_return`, `window_return` and `event_window_end` functions, the `event_returns` view, the `compute_abnormal_returns` procedure |
| `sql/03_queries.sql` | Every query. `graded: yes` ones go in the queries PDF; the SQL Showcase page shows all of them |
| `sql/04_tests.sql` | Checks against the hand-worked answers. Every row must say PASS |
| `backend/sql/views.sql` | Backend-only views: `price_index` and `event_windows` (5-day returns) |
| `backend/seed_demo.py` | Fills the database with **fictional** demo data |
| `data/companies.csv` | The companies to load |
| `data/manual_events.csv` | Trial results (and any missing FDA rejections) entered by hand from press releases |
| `scripts/price_loader.py` | Earlier standalone price loader, replaced by the pipeline's price step |

Not in git, but on your machine after setup: `.env`, `venv/` (Python packages),
`frontend/node_modules/` (website packages) and, for PyCharm users, `.run/`.

---

## Databases

Everything uses one database, `biotech_catalyst`. Fill it with **one** kind of data at a time:

| | What's in it | Use it for |
|---|---|---|
| **Backup** | The real data, ready to restore | Grading, the website, the queries PDF |
| **Real DB** | Built from the sources by the pipeline (the companies in `data/companies.csv`) | Making a new backup |
| **Test DB** | `sql/01_test_data.sql`: 3 fake companies, 6 events | `04_tests.sql`, checking queries by hand |
| **Demo DB** | `backend/seed_demo.py`: 8 fictional companies, 2 years of prices | Trying the website without real data |

> **Never load two kinds of data into the same database.** `04_tests.sql` expects only the test
> data (it uses fixed IDs, like XBI = security 3), and the test and demo data both create an XBI
> security. `seed_demo.py` refuses to run if the database already has companies.

**How to read the steps below**

- **"Start fresh"** means running this in Workbench, or in the terminal with
  `mysql -u root -p -e "DROP DATABASE IF EXISTS biotech_catalyst; CREATE DATABASE biotech_catalyst"`:

  ```sql
  DROP DATABASE IF EXISTS biotech_catalyst;
  CREATE DATABASE biotech_catalyst;
  ```

- **"Run `sql/X.sql`"** means: in Workbench, open the file and click Execute All; or in the
  terminal, `mysql -u root -p -e "source sql/X.sql"` (Windows) or
  `mysql -u root -p < sql/X.sql` (Mac or Linux). Add `-t` to see results as tables.
- **`python`** means `.\venv\Scripts\python.exe` on Windows and `./venv/bin/python` on Mac or
  Linux (see [Run the website](#run-the-website) for the one-time setup).

### Backup

Restore it as in [For graders](#for-graders), step 1. It replaces every table in
`biotech_catalyst`, so don't restore it into a database you're using as a Test DB.

**Making a new backup** (after a fresh Real DB load):

- **Workbench:** Server → Data Export, select `biotech_catalyst`, tick **Dump Stored Procedures
  and Functions** and **Include Create Schema**, choose Export to Self-Contained File.
- **Terminal:** `mysqldump -u root -p --routines --databases biotech_catalyst > projectbackup.sql`

Without the stored procedures and functions (`--routines`), the backup leaves out `daily_return`
and the other functions, and `event_returns` fails after a restore. Without the create schema
(`--databases`), there's no `CREATE DATABASE` / `USE` line, so the import would need the target
database picked by hand.

### Real DB

1. Start fresh.
2. Create the tables and load everything: `python run_pipeline.py --create-tables`
   (needs `SEC_USER_AGENT` in `.env`; see [Loading real data](#loading-real-data)).
3. Run `sql/02_calculations.sql`.
4. Create the backend views: `python -m backend.setup_views`

### Test DB

1. Start fresh.
2. Create the tables: `python datacreator.py`
3. Run `sql/01_test_data.sql`, then `sql/02_calculations.sql`.
4. Run `sql/04_tests.sql` (with `-t` in the terminal). **All 13 rows must say PASS.**

To run the whole of `03_queries.sql` on a Test DB, also run `python -m backend.setup_views`
first: Queries 7 and 10 use the backend's `event_windows` view.

### Demo DB

1. Start fresh.
2. Create the tables: `python datacreator.py`
3. Run `sql/02_calculations.sql` (its last line shows an empty report; that's fine).
4. Create the backend views and load the demo data:
   `python -m backend.setup_views`, then `python -m backend.seed_demo`

`seed_demo.py --reset` replaces the demo data and `--clear` removes it. Demo companies have CIKs
starting `999999`, and the website shows a "Demo data" badge while any are present.

---

## The sql/ files

Run them in order **01 → 02 → 03 → 04**, in Workbench or the `mysql` terminal tool (see
[How to read the steps](#databases)).

| File | What it does | When |
|---|---|---|
| `01_test_data.sql` | Loads 3 fake companies and 6 events | Test DB only |
| `02_calculations.sql` | Creates the return functions, the `event_returns` view and `compute_abnormal_returns` | Every database except a restored backup, before the website starts |
| `03_queries.sql` | Runs every query, each with its question. Queries 1–6 are graded and have "Expected with test data" comments | Any time after 02 |
| `04_tests.sql` | Prints one row per check | Test DB only; every row must say **PASS** |

> **`02_calculations.sql` must be run with Workbench or the `mysql` tool, not Python.** It uses
> `DELIMITER`, which only the MySQL clients understand. The website needs its `event_returns`
> view.

`python -m backend.setup_views` creates the backend-only views (`price_index`, `event_windows`).
Re-run it after editing `backend/sql/views.sql`. It never touches `event_returns`.

---

## Loading real data

`run_pipeline.py` pulls each source and writes it to the database:

```text
python run_pipeline.py --create-tables     # create the tables and run every step
python run_pipeline.py trials prices       # run only some steps
```

The steps run in this order. Each is safe to re-run: rows are updated, never duplicated.

| Step | Source | Tables |
|---|---|---|
| `companies` | `data/companies.csv` + SEC ticker → CIK lookup | companies, company_aliases, securities (incl. XBI) |
| `filings` | SEC EDGAR submissions API | filings (8-K, 8-K/A) |
| `fda` | openFDA drugsfda: original applications only, no generics (ANDA) | fda_actions, drugs |
| `trials` | ClinicalTrials.gov API v2 (by lead sponsor) | trials, conditions, trial_conditions, drugs, trial_drugs |
| `prices` | Yahoo Finance (yfinance) | prices |
| `events` | FDA approvals, FDA rejections (openFDA complete response letters) and `data/manual_events.csv` | events |

**Code layout**

- `pipeline/sources/`: one API client per source. They return plain dicts and contain no
  database code.
- `pipeline/loaders/`: map API output to `company_id` and write it to the tables.
- `pipeline/normalize.py`: name, date and intervention cleaning.

### Adding companies

Add a row to `data/companies.csv`:

- `ctgov_sponsors`: the lead-sponsor search term for ClinicalTrials.gov.
- `openfda_prefixes`: the first word of the openFDA `sponsor_name`, e.g. `VERTEX` matches
  "VERTEX PHARMS INC".

Separate multiple values with `|`. Every spelling seen in a source is recorded in
`company_aliases`.

### Manual events (press releases)

`data/manual_events.csv` holds trial results, which no API provides, and any FDA rejection
missing from openFDA's published letters. One row per event:

| Column | Notes |
|---|---|
| `ticker` | Must be in `companies.csv` |
| `event_type` | `trial_readout` or `fda_decision` |
| `outcome` | `approved`, `rejected`, `positive`, `negative` or `mixed` |
| `event_timestamp` | Time from the press release, e.g. `2024-02-05T07:00`. No offset means US/Eastern. A time of day is required |
| `nct_number` / `application_number` | Optional subject (at most one); it must already be loaded |
| `accession_number` / `source_url` | Evidence (at least one) |

### Event timing

Timestamps are stored in UTC. For press releases, `trading_day` is the first trading day (from
XBI's price history) whose close reflects the news:

- before 4pm New York time on a trading day → that day
- at or after 4pm, or on a weekend or holiday → the next trading day

openFDA gives approval dates without a time, and approvals are announced both during the session
and after the close. So for FDA decisions, `trading_day` is the first trading day on or after the
decision date, and `02_calculations.sql` measures them over a **2-day window**: that day plus the
next trading day. Trial results use a 1-day window. `event_returns.window_days` says which
applies.

Why: picking one day from 8-K timing missed three of the four biggest approval moves in our data.
Aduhelm (+34% on the approval day), Vyondys 53 (+31% the day after) and Ingrezza (+24% the day
after) were all measured two days late, because the 8-K was filed late or was about something
else.

The pipeline links an 8-K as evidence only if it was accepted on the decision date itself, and
then uses its time as `event_timestamp`; otherwise the timestamp is the decision date at 4pm New
York time. A 2-day window can also pick up other news from the same company the next day, so
check for events less than two trading days apart before reading too much into one result.

### Known limitations

- openFDA drugsfda leaves out vaccines and other CBER biologics.
- Generic drugs are excluded: ANDA (abbreviated) applications are skipped for both approvals and
  rejections, because a generic copy isn't a new medicine. All NDAs and BLAs are kept, including
  505(b)(2) NDAs (reformulations of approved drugs), which openFDA doesn't mark separately in the
  fields the pipeline loads.
- FDA rejections come from openFDA's complete response letters (`transparency/crl`), which the
  FDA began publishing in 2025, back to 2002. Each letter becomes a `rejected` `fda_decision`
  event, with the letter's PDF as `source_url`. Letters for supplements (new uses of approved
  drugs) are skipped, and two letters for one company on the same day become one event.
- Rejection events aren't linked to `fda_actions`. That table allows one row per application,
  and a drug rejected first and approved later already has its approval row, which owns its
  single event. The website shows the application number from the letter's file name instead.
- A letter's date is when the FDA sent it, which is usually but not always the day the company
  announced it. The 2-day window covers announcements on the next trading day.
- Only letters the FDA has published are included. Companies sometimes announce rejections the
  FDA hasn't published yet: add those to `manual_events.csv`, but not one that's already loaded
  from openFDA, or it will be counted twice.
- Two approvals for the same company at the same moment become one event, because of the
  `no_duplicate_events` constraint. A warning is logged.
- Trial drug names are stored as ClinicalTrials.gov reports them, apart from placebo filtering.
  The same disease can appear under several names (e.g. "SMA" and "Spinal Muscular Atrophy").

---

## Troubleshooting

- **The terminal can't find `mysql`** ("not recognized" or "command not found"): use its full
  path, or restore with Workbench instead.
  - Windows: `& "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe" -u root -p ...`
  - Mac: `/usr/local/mysql/bin/mysql -u root -p ...`
  - Linux: install the client, e.g. `sudo apt install mysql-client`.
- **`Access denied for user 'root'`**: the password you typed for `mysql -p` (or the one in
  `.env`) is wrong.
- **`WARNING: event_returns is missing`** from `setup_views`, or pages show errors: run
  `sql/02_calculations.sql` (not needed after restoring the backup).
- **"Couldn't load this data. Unexpected token '<'"** on every page: the website can't reach the
  API. Check that Terminal 1 is running. If you switched git branches while `npm run dev` was
  running, stop it with Ctrl+C and start it again.
- **`address already in use`** or **`only one usage of each socket address`**: an old API or
  website is still running. Close its terminal, or stop the process using port 8000 or 5173.
- **`DB_PASSWORD is not set`**: create `.env` in the repo folder (see
  [Run the website](#run-the-website)).
- **`Max retries exceeded ... api.fda.gov`** while loading data: openFDA's servers are having
  trouble. Wait a few minutes, start fresh and rerun the pipeline.
