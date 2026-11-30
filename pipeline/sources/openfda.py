"""openFDA: approvals (drugsfda) and rejections (complete response letters).

Notes:
- drugsfda: sponsor_name is an exact-match field, so we search by prefix ("VERTEX*").
  Vaccines and other CBER biologics (e.g. Moderna's) are not in drugsfda.
- transparency/crl: complete response letters (CRLs), the FDA's "not approved in its
  current form" decisions. FDA began publishing them in 2025, back to 2002. Each letter
  has a date but no time, and is served as a PDF from download.open.fda.gov.
"""
import re
from datetime import date, datetime

from pipeline import config
from pipeline.http import ApiClient
from pipeline.normalize import parse_yyyymmdd

_client = ApiClient("https://api.fda.gov", config.DEFAULT_USER_AGENT, min_interval=0.3)
_PAGE = 1000


def _original_submission(app: dict) -> dict | None:
    """Pick the ORIG submission: the earliest approval if there is one, else the latest ORIG."""
    origs = [s for s in app.get("submissions", [])
             if s.get("submission_type") == "ORIG" and parse_yyyymmdd(s.get("submission_status_date"))]
    if not origs:
        return None
    approved = [s for s in origs if s.get("submission_status") == "AP"]
    if approved:
        return min(approved, key=lambda s: s["submission_status_date"])
    return max(origs, key=lambda s: s["submission_status_date"])


def _drug(app: dict) -> dict:
    """Brand name and active ingredient(s) of the application's first product."""
    products = app.get("products") or [{}]
    first = products[0]
    ingredients = sorted({i["name"].strip() for i in first.get("active_ingredients", []) if i.get("name")})
    brand = first.get("brand_name") or (app.get("openfda", {}).get("brand_name") or [None])[0]
    return {"brand_name": brand, "active_ingredient": "; ".join(ingredients) or brand or "UNKNOWN"}


def applications_by_sponsor_prefix(prefix: str) -> list[dict]:
    """Original applications whose sponsor name starts with the first word of `prefix`.

    openFDA rejects a wildcard search that spans words ("UNITED?THERAP*" -> 400 Bad Request),
    so we search on the first word only. The caller (loaders/fda.py) then keeps sponsors whose
    leading words equal all of the prefix's words, which drops e.g. "UNITED GUARDIAN".
    """
    first_word = prefix.split()[0].upper()
    search = f"sponsor_name:{first_word}*"
    out, skip = [], 0
    while True:
        data = _client.get("drug/drugsfda.json", {"search": search, "limit": _PAGE, "skip": skip},
                           allow_404=True)  # openFDA returns 404 for "no matches"
        if not data:
            return out
        for app in data["results"]:
            sub = _original_submission(app)
            if sub is None:
                continue
            out.append({
                "application_number": app["application_number"],
                "sponsor_name": app.get("sponsor_name"),
                "submission_type": sub["submission_type"],
                "status": sub.get("submission_status") or "UNKNOWN",
                "action_date": parse_yyyymmdd(sub["submission_status_date"]),
                **_drug(app),
            })
        skip += _PAGE
        if skip >= data["meta"]["results"]["total"]:
            return out


CRL_PDF_BASE = "https://download.open.fda.gov/crl/"
# "BLA 761303/Original 1" -> ("BLA", "761303", ""); "NDA 209531/S-012" -> ("NDA", "209531", "/S-012")
_APP = re.compile(r"\b(NDA|BLA|ANDA)\s*(\d{6})(\s*/\s*S-?\d+)?", re.IGNORECASE)


def _parse_us_date(value: str | None) -> date | None:
    try:
        return datetime.strptime((value or "").strip(), "%m/%d/%Y").date()
    except ValueError:
        return None


def complete_response_letters() -> list[dict]:
    """Every published complete response letter (all companies), one dict per letter.

    application_numbers use the drugsfda spelling ("BLA761303"). is_supplement is True when
    every application in the letter is a supplement (a new use of an approved drug), which
    the drugsfda side of the pipeline doesn't load either.
    """
    out, skip = [], 0
    while True:
        data = _client.get("transparency/crl.json", {"limit": _PAGE, "skip": skip}, allow_404=True)
        if not data:
            return out
        for letter in data["results"]:
            if (letter.get("letter_type") or "").upper() != "COMPLETE RESPONSE":
                continue
            raw_apps = letter.get("application_number") or []  # a list, e.g. ["BLA 761303/Original 1"]
            apps = _APP.findall(" ".join(raw_apps) if isinstance(raw_apps, list) else str(raw_apps))
            company = letter.get("company_name")
            if isinstance(company, list):
                company = company[0] if company else None
            letter_date = _parse_us_date(letter.get("letter_date"))
            if not apps or letter_date is None or not letter.get("file_name"):
                continue
            out.append({
                "application_numbers": [f"{kind.upper()}{num}" for kind, num, _ in apps],
                "is_supplement": all(supp for _, _, supp in apps),
                "company_name": company,
                "letter_date": letter_date,
                "pdf_url": CRL_PDF_BASE + letter["file_name"],
                "later_status": letter.get("approval_status"),  # "Approved" or "Unapproved" today
            })
        skip += _PAGE
        if skip >= data["meta"]["results"]["total"]:
            return out
