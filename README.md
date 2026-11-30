# Biotech-Catalyst-Tracker-CS3200

How do biotech stocks react to FDA decisions and clinical trial readouts? This project links
companies, their trials (ClinicalTrials.gov), FDA actions (openFDA), SEC filings (EDGAR) and daily
prices in MySQL, then measures each event's **abnormal return**: the stock's move minus the XBI
biotech index's move, from the close before the news.

## Project structure

| Folder or file | What it's for |
|---|---|
| `backend/` | FastAPI read-only API for the website, the backend-only SQL views, and the demo data generator |
| `data/` | Hand-maintained inputs for the pipeline: the companies to load and press-release events |
| `docs/` | EER diagram and presentation |
| `frontend/` | The website: React + TypeScript app (Vite) |
| `pipeline/` | Data loaders for SEC EDGAR, openFDA, ClinicalTrials.gov, Yahoo Finance and events |
| `scripts/` | One-off and older helper scripts that nothing else depends on |
| `sql/` | Test data, calculations, all queries and tests, run in Workbench in order 01 → 04 |
| `.gitignore` | Files git ignores: `.env`, `venv/`, `node_modules/`, `.run/` and caches |
| `README.md` | This file: setup, how to run everything, and known limitations |
| `database.py` | Database connection (reads `DB_PASSWORD` or `DATABASE_URL` from `.env`) |
| `datacreator.py` | Creates the 12 tables, used for the Test and Demo DBs |
| `models.py` | The schema: the 12 tables as SQLAlchemy models |
| `requirements.txt` | Python packages |
| `run_pipeline.py` | Runs the data loaders, in order, to build the Real DB |

Not in git, but on your machine after setup: `.env` (your passwords, never committed), `venv/`
(Python packages), `frontend/node_modules/` (website packages) and, for PyCharm users, `.run/`.

### Key files

| Path | What it is |
|---|---|
| `models.py`, `database.py`, `datacreator.py` | SQLAlchemy schema (12 tables), connection, table creation |
| `sql/01_test_data.sql` | Small fake data set with hand-worked answers. **Test databases only** |
| `sql/02_calculations.sql` | `daily_return` function, `event_returns` view, `compute_abnormal_returns` procedure |
| `sql/03_queries.sql` | Every query. `graded: yes` ones go in the queries PDF; the SQL Showcase page shows all of them |
| `sql/04_tests.sql` | Checks against the hand-worked answers. Every row must say PASS |
| `backend/` | FastAPI read-only API for the frontend |
| `backend/sql/views.sql` | Backend-only views: `price_index` and `event_windows` (5-day returns) |
| `backend/seed_demo.py` | Fills the database with **fictional** demo data |
| `run_pipeline.py`, `pipeline/` | Loads real data from SEC EDGAR, openFDA, ClinicalTrials.gov and Yahoo Finance |
| `data/companies.csv`, `data/manual_events.csv` | The companies to load, and press-release events entered by hand |
| `scripts/price_loader.py` | Earlier standalone Yahoo Finance price loader, replaced by the pipeline's price step |
| `frontend/` | React + TypeScript app (Vite, React Router, TanStack Query, Recharts, Tailwind) |
| `docs/eer.png`, `docs/presentation.pdf` | EER diagram and presentation |

## Requirements

- MySQL 8 running on `127.0.0.1:3306` (user `root`)
- **MySQL Workbench** (you run the files in `sql/` with it)
- Python 3.12
- Node 20 or newer

## Setup (once)

Run these from the repo folder. On Windows the commands call `.\venv\Scripts\python.exe`
directly, so you don't need to activate the venv (PowerShell often blocks `Activate.ps1`).

**Windows (PowerShell)**

```powershell
python -m venv venv
.\venv\Scripts\python.exe -m pip install -r requirements.txt
Set-Content -Path .env -Value "DB_PASSWORD=your-mysql-root-password" -Encoding ascii
cd frontend
npm install
cd ..
```

**Mac / Linux**

```bash
python3 -m venv venv
./venv/bin/pip install -r requirements.txt
printf 'DB_PASSWORD=your-mysql-root-password\n' > .env
(cd frontend && npm install)
```

About `.env`:

- It holds your MySQL root password and is never committed (it's in `.gitignore`).
- If the password contains `#`, spaces or quotes, wrap it in single quotes:
  `DB_PASSWORD='p@ss#word'`.
- On Windows, don't create it with `echo ... > .env`: Windows PowerShell 5.1 writes UTF-16 by
  default, and Python then fails with `UnicodeDecodeError`. Use the `Set-Content` line above or
  any text editor (saved as UTF-8).
- Without `DB_PASSWORD` the app stops with `DB_PASSWORD is not set`.
- To load real data, also add `SEC_USER_AGENT=Your Name your.email@northeastern.edu`. The SEC
  requires a name and email on every request.
- Optional: `PIPELINE_START_DATE=2015-01-01` (earliest date for filings, prices and events) and
  `DATABASE_URL=...` (use a different database instead of the local MySQL one).

Then create a database. See [Databases](#databases) for which data to load.

## The `sql/` files

Run them **in Workbench**, in this order: **01 → 02 → 03 → 04**. Open a file, then click
**Execute All** (the plain lightning bolt).

| File | What it does | When |
|---|---|---|
| `01_test_data.sql` | Loads 3 fake companies and 6 events | Test DB only |
| `02_calculations.sql` | Creates `daily_return`, `event_returns` and `compute_abnormal_returns` | **Every database, before the app starts** |
| `03_queries.sql` | Runs all queries, each with its question; Queries 1–6 have "Expected with test data" comments | Any time after 02 |
| `04_tests.sql` | Prints one row per check | Test DB only; all rows must say **PASS** |

> **`sql/02_calculations.sql` must be run in Workbench (or the `mysql` client) before the app
> starts.** It uses `DELIMITER`, which only the MySQL clients understand, so Python can't run it.
> The app needs its `event_returns` view; without it, `setup_views` prints a warning and most
> pages fail.

**Running the tests:**

1. Make a Test DB (below).
2. Run `sql/04_tests.sql`. All 13 rows must say **PASS**.

Queries 7 and 10 in `03_queries.sql` also use the backend's `event_windows` view, so on a
Test DB run `setup_views` (see [Demo DB](#databases), step 4, first command only) before running
the whole file.

## Databases

Everything uses one database called `biotech_catalyst`. Fill it with **one** kind of data:

| | Test DB | Demo DB | Real DB |
|---|---|---|---|
| Data | `sql/01_test_data.sql`: 3 companies, 6 events | `backend/seed_demo.py`: 8 fictional companies, 2 years of prices | `run_pipeline.py`: the companies in `data/companies.csv` |
| For | `04_tests.sql` and checking queries by hand | Trying the app with realistic-looking data | The real analysis and the queries PDF |

> **Never load two kinds of data into the same database.** In particular, never load
> `seed_demo.py` and `sql/01_test_data.sql` together, and never load either into the Real DB.
> `04_tests.sql` expects only the test data (it uses fixed IDs, like XBI = security 3), and both
> create an XBI security. `seed_demo.py` refuses to run if the database already has companies.

**Start fresh** (in Workbench) before switching between them:

```sql
DROP DATABASE IF EXISTS biotech_catalyst;
CREATE DATABASE biotech_catalyst;
```

**Test DB**

1. Start fresh (above).
2. Create the tables: `.\venv\Scripts\python.exe datacreator.py` (Mac/Linux: `./venv/bin/python datacreator.py`)
3. In Workbench, run `sql/01_test_data.sql`, then `sql/02_calculations.sql`.
4. In Workbench, run `sql/04_tests.sql`. All rows must say PASS.

**Demo DB**

1. Start fresh (above).
2. Create the tables: `.\venv\Scripts\python.exe datacreator.py`
3. In Workbench, run `sql/02_calculations.sql`. Its last line shows an empty report; that's fine.
4. Create the backend views and load the demo data:

   ```powershell
   .\venv\Scripts\python.exe -m backend.setup_views
   .\venv\Scripts\python.exe -m backend.seed_demo
   ```

   Mac/Linux: `./venv/bin/python -m backend.setup_views` and `./venv/bin/python -m backend.seed_demo`

`seed_demo.py --reset` replaces the demo data and `--clear` removes it. Demo companies have CIKs
starting `999999`, and the app shows a "Demo data" badge while any are present.

**Real DB**

1. Start fresh (above).
2. Create the tables and load everything. This needs `SEC_USER_AGENT` in `.env`; see
   [Loading real data](#loading-real-data).

   ```powershell
   .\venv\Scripts\python.exe run_pipeline.py --create-tables
   ```

   Mac/Linux: `./venv/bin/python run_pipeline.py --create-tables`
3. In Workbench, run `sql/02_calculations.sql`.
4. Create the backend views: `.\venv\Scripts\python.exe -m backend.setup_views`

Re-run `setup_views` after editing `backend/sql/views.sql`. It only creates `price_index` and
`event_windows`, and never touches the team's `event_returns`.

## Restoring the database backup

The backup (`projectbackup.sql`, handed in with the project, not stored in this repo) is a
complete Real DB: all 12 tables with their data, the views (`event_returns`, `price_index`,
`event_windows`), and the functions and procedure from `02_calculations.sql`. Restoring it
replaces the pipeline, `02_calculations.sql` and `setup_views`; nothing else needs to run.

1. In Workbench, open the file (File → Open SQL Script → `projectbackup.sql`) and click
   **Execute All**. It creates the `biotech_catalyst` database if needed and selects it.
   (Or use Server → Data Import → Import from Self-Contained File.)
2. Check it worked:

   ```sql
   SELECT COUNT(*) FROM events;           -- 141
   CALL compute_abnormal_returns(NULL);    -- every event with its abnormal return
   ```

3. Run `sql/03_queries.sql` in Workbench, or start the app ([Run the app](#run-the-app)). The
   app also needs `.env` with your `DB_PASSWORD` (see [Setup](#setup-once)).

> Restoring replaces every table in `biotech_catalyst`. It's real data, so don't restore it
> into a database you're using as a Test DB.

**Making a new backup** (after a fresh Real DB load):

- Workbench: Server → Data Export, select `biotech_catalyst`, and tick **Dump Stored
  Procedures and Functions** and **Include Create Schema**. Then choose Export to
  Self-Contained File.
- Command line: `mysqldump -u root -p --routines --databases biotech_catalyst > projectbackup.sql`

Without the stored procedures and functions option (`--routines`), the backup leaves out
`daily_return` and the other functions, and `event_returns` fails after a restore. Without
Include Create Schema (`--databases`), there's no `CREATE DATABASE` / `USE` line, so you'd
have to pick the target database by hand when importing.

## Loading real data

`run_pipeline.py` pulls each source and writes it to the database.

```powershell
.\venv\Scripts\python.exe run_pipeline.py --create-tables   # create tables and run every step
.\venv\Scripts\python.exe run_pipeline.py trials prices     # run only some steps
```

Mac/Linux: `./venv/bin/python run_pipeline.py --create-tables`

Steps run in this order. Each one is safe to re-run because rows are upserted, never duplicated.

| Step | Source | Tables |
|---|---|---|
| `companies` | `data/companies.csv` + SEC ticker→CIK lookup | companies, company_aliases, securities (incl. XBI) |
| `filings` | SEC EDGAR submissions API | filings (8-K, 8-K/A) |
| `fda` | openFDA drugsfda (ORIG submissions only) | fda_actions, drugs |
| `trials` | ClinicalTrials.gov API v2 (by lead sponsor) | trials, conditions, trial_conditions, drugs, trial_drugs |
| `prices` | yfinance | prices |
| `events` | FDA approvals + FDA rejections (openFDA complete response letters) + `data/manual_events.csv` | events |

### Code layout

- `pipeline/sources/`: one API client per source. They return plain dicts and contain no database code.
- `pipeline/loaders/`: map API output to `company_id` and write it to the tables.
- `pipeline/normalize.py`: name, date, and intervention cleaning.

### Adding companies

Add a row to `data/companies.csv`:

- `ctgov_sponsors`: the lead-sponsor search term for ClinicalTrials.gov.
- `openfda_prefixes`: the first word of the openFDA `sponsor_name`, e.g. `VERTEX` matches "VERTEX PHARMS INC".

Use `|` to separate multiple values. Every spelling seen in a source is recorded in `company_aliases`.

### Manual events (press releases)

`data/manual_events.csv` holds trial readouts, which no API provides, and any FDA rejection missing from openFDA's published letters. One row per event:

| column | notes |
|---|---|
| `ticker` | must be in companies.csv |
| `event_type` | `trial_readout` or `fda_decision` |
| `outcome` | `approved`, `rejected`, `positive`, `negative`, `mixed` |
| `event_timestamp` | ISO time from the press release, e.g. `2024-02-05T07:00`. No offset means US/Eastern. A time of day is required. |
| `nct_number` / `application_number` | optional subject (at most one), must already be loaded |
| `accession_number` / `source_url` | evidence (at least one) |

### Event timing

Timestamps are stored in UTC. For manual events (press releases with a time), `trading_day` is the first trading day (from XBI price history) whose close reflects the news:

- before 16:00 ET on a trading day → that day
- at or after 16:00 ET, or on a weekend or holiday → the next trading day

openFDA gives approval dates without times, and approvals are announced both during the session and after the close. So for approvals, `trading_day` is the first trading day on or after the approval date, and `sql/02_calculations.sql` measures **every FDA decision over a 2-day window**: that day plus the next trading day. Trial readouts use a 1-day window. `event_returns.window_days` says which applies.

Why: picking a single day from 8-K timing missed three of the four biggest approval moves in our data. Aduhelm (+34% on the approval day), Vyondys 53 (+31% the day after) and Ingrezza (+24% the day after) were all measured two days late, because the 8-K was filed late or was about something else.

The pipeline links an 8-K as evidence only if it was accepted on the approval date itself, and uses its time as `event_timestamp`; otherwise the timestamp is the approval date at 16:00 ET.

A 2-day window can also pick up other news from the same company the next day. Check for events less than two trading days apart before reading too much into one result.

### Known limitations

- openFDA drugsfda leaves out vaccines and other CBER biologics.
- Generic drugs are excluded: ANDA (abbreviated) applications are skipped in both the approvals and the rejections steps, because a generic copy isn't a new medicine. All NDAs and BLAs are kept, including 505(b)(2) NDAs (reformulations of approved drugs), which openFDA doesn't mark separately in the fields the pipeline loads.
- FDA rejections come from openFDA's complete response letters (`transparency/crl`), which the FDA began publishing in 2025, back to 2002. Each letter becomes a `rejected` `fda_decision` event, with the letter's PDF as `source_url`. Letters for supplements (new uses of approved drugs) are skipped, like supplements on the approvals side. Two letters for one company on the same day become one event.
- Rejection events are not linked to `fda_actions`. That table allows one row per application, and a drug rejected first and approved later already has its approval row, which owns its single event. The app shows the application number from the letter's file name instead.
- A letter's date is when the FDA sent it, which is usually but not always the day the company announced it. The 2-day window covers announcements on the next trading day.
- Only letters the FDA has published are included. Companies sometimes announce rejections the FDA hasn't published yet; add those to `manual_events.csv`, but don't enter one that's already loaded from openFDA, or it will be counted twice.
- Two approvals for the same company at the same timestamp collapse to one event, because of the `no_duplicate_events` constraint. A warning is logged.
- Trial intervention names are stored as ClinicalTrials.gov reports them, apart from placebo filtering.

## Run the app

Two terminals, both starting in the repo folder.

**Terminal 1, the API**

```powershell
.\venv\Scripts\python.exe -m uvicorn backend.main:app --reload --port 8000
```

Mac/Linux: `./venv/bin/uvicorn backend.main:app --reload --port 8000`

**Terminal 2, the website**

```powershell
cd frontend
npm run dev
```

Open http://localhost:5173. The API's interactive docs are at http://localhost:8000/docs.
Stop either one with Ctrl+C.

PyCharm users can keep their own run configurations in `.run/`; that folder is ignored by git, so each person sets up their own.

## Pages

- **Dashboard**: headline numbers and the average reaction by outcome
- **Events**: every catalyst, with filters and sorting
- **Event detail**: stock vs XBI for 10 trading days either side, plus the trial or FDA action and the SEC filing
- **Companies / company profile**: price history with events marked, pipeline, FDA history, filings
- **Trials**: trials by phase, status and condition
- **SQL Showcase**: every query in `sql/03_queries.sql`, graded ones first, each with its question,
  its SQL and a button that runs it live

## Troubleshooting

- **`WARNING: event_returns is missing`** from `setup_views`, or pages show errors: run
  `sql/02_calculations.sql` in Workbench.
- **"Couldn't load this data. Unexpected token '<'"** on every page: the website can't reach the
  API. Check that Terminal 1 is running. If you switched git branches while `npm run dev` was
  running, stop it with Ctrl+C and start it again.
- **`address already in use`** or **`only one usage of each socket address`**: an old API or
  website is still running. Close its terminal, or stop the process using port 8000 or 5173.
- **`DB_PASSWORD is not set`**: create `.env` in the repo folder (see Setup).
- **`Access denied for user 'root'`**: the password in `.env` is wrong.
