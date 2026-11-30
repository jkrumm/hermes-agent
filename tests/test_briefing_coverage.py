#!/usr/bin/env python3
"""The TickTick blocks `scripts/briefing-coverage.py` prints are the only task
data the briefing prompts get, so their names and the overdue / today / soon
split are pinned here. No network: the HTTP and `gh` reads are replaced.

Run: ~/.hermes/hermes-agent/venv/bin/python3 tests/test_briefing_coverage.py
"""

import contextlib
import datetime as dt
import importlib.util
import io
import sys
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent.parent / "scripts" / "briefing-coverage.py"
spec = importlib.util.spec_from_file_location("briefing_coverage", SCRIPT)
cov = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cov)

failures: list[str] = []


def check(name: str, ok: bool, detail: str = "") -> None:
    if not ok:
        failures.append(f"{name}: {detail}")


def day(offset: int) -> str:
    return (dt.date.today() + dt.timedelta(days=offset)).isoformat()


def task(title: str, due: str | None, status: int = 0) -> dict:
    return {"title": title, "dueDate": due, "status": status, "priority": 5}


def run(broken: bool = False) -> str:
    tasks = [task("late", day(-2)), task("now", day(0)), task("soon", day(7)),
             task("far", day(8)), task("done", day(-1), status=2), task("someday", None)]

    def fake_get(url, headers):
        if url.endswith("/ticktick/projects"):
            return {"data": [{"id": "a", "name": "A"}, {"id": "b", "name": "B"}]}
        if "/projects/a/" in url:
            return {"data": {"tasks": tasks}}
        return None if broken else {"data": {"tasks": []}}

    cov.http_get_json = fake_get
    cov.gh_search = lambda kind: []
    cov.resolve_api_key = lambda: "test-key"
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        cov.main()
    return out.getvalue()


def block(out: str, name: str) -> str:
    return out.split(f"{name}=[\n", 1)[1].split("\n]", 1)[0] if f"{name}=[" in out else ""


out = run()
check("totals", "TICKTICK_DUE_TOTAL=1 overdue, 1 today, 1 in the next 7 days" in out, out)
check("overdue", block(out, "TICKTICK_OVERDUE") == f"  - {day(-2)} P5 A: late", out)
check("due soon", block(out, "TICKTICK_DUE_SOON")
      == f"  - {day(0)} P5 A: now\n  - {day(7)} P5 A: soon", out)
check("complete read", "TICKTICK_FAILED_PROJECTS" not in out, out)
out = run(broken=True)
check("failed project is reported", "TICKTICK_FAILED_PROJECTS=1" in out, out)

for failure in failures:
    print(failure)
print("ok" if not failures else f"{len(failures)} failed")
sys.exit(1 if failures else 0)
