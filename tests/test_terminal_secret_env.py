#!/usr/bin/env python3
"""A secret a skill curls with must reach the terminal tool's child process.

Upstream strips every env name config.yaml points a credential field at (`api_key: ${NAME}`),
so one such reference in this repo's config empties `$NAME` in every terminal command while the
gateway itself still has the value. Runs upstream's real child-env builder against config.yaml.

Run under the Hermes venv: ~/.hermes/hermes-agent/venv/bin/python tests/test_terminal_secret_env.py
"""
import os
import pathlib
import re
import shutil
import sys
import tempfile

REPO = pathlib.Path(__file__).resolve().parents[1]
HOME = tempfile.mkdtemp()
shutil.copy(REPO / "config.yaml", HOME)
os.environ["HERMES_HOME"] = HOME
sys.path.insert(0, str(pathlib.Path.home() / ".hermes/hermes-agent"))

from tools.environments.local import _make_run_env  # noqa: E402

# Everything secrets.command renders: both templates' names and the ones its printf adds.
RENDERED = {"AUDIO_DOOR_TOKEN", "ANTHROPIC_API_KEY"}.union(*(
    re.findall(r"^([A-Z][A-Z0-9_]*)=", (REPO / tpl).read_text(), re.M)
    for tpl in (".env.tpl", "serve.env.tpl")))
SECRET = re.compile(r"(KEY|TOKEN|SECRET|PASSWORD)$")
# The fleet skill lives in the software-factory checkout, so no scan of skills/ sees these.
REQUIRED = {"HOMELAB_API_KEY", "FACTORY_READ_TOKEN", "FACTORY_SIGNAL_TOKEN"}

# Shell ($NAME, ${NAME}, printenv NAME) and the heredoc Python the skills run (os.environ).
REFERENCE = re.compile(r"""(?:\$\{?|printenv |os\.environ(?:\.get\()?\[?["'])([A-Z][A-Z0-9_]*)""")

used = {}
for path in sorted([*(REPO / "skills").rglob("*.md"), *(REPO / "cron").glob("*.prompt.txt")]):
    # skills/work/iu-* is gitignored, employer-internal content.
    if any(part.startswith("iu-") for part in path.parts):
        continue
    for name in REFERENCE.findall(path.read_text()):
        if name in RENDERED and SECRET.search(name):
            used.setdefault(name, str(path.relative_to(REPO)))
for name in REQUIRED:
    used.setdefault(name, "required")

child = _make_run_env({name: "probe" for name in RENDERED})
shutil.rmtree(HOME, ignore_errors=True)

failures = [name for name in sorted(used) if child.get(name) != "probe"]
for name in sorted(used):
    print(f"  {'FAIL' if name in failures else 'ok'}  {name} reaches a terminal child ({used[name]})")
# The scrub itself must still be on, or every "ok" above is vacuous.
if "ANTHROPIC_API_KEY" in child:
    failures.append("ANTHROPIC_API_KEY leaked")
    print("  FAIL  ANTHROPIC_API_KEY is stripped")

if failures:
    print(f"FAILED ({len(failures)}): {', '.join(failures)} - see docs/secrets-command.md")
    sys.exit(1)
print("all checks passed")
