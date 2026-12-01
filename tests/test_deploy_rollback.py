#!/usr/bin/env python3
"""`make deploy` rolls the live checkout back only when this repo's own deploy fails.

An external dependency outage (the inference gateway) must leave the checkout on its branch: an older
commit cannot fix it. Runs the real scripts in a throwaway repo with stubbed system commands:

    ~/.hermes/hermes-agent/venv/bin/python3 tests/test_deploy_rollback.py
"""

import json
import os
import shutil
import subprocess
import tempfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def stub(path, body):
    with open(path, "w") as f:
        f.write("#!/bin/bash\n" + body + "\n")
    os.chmod(path, 0o755)


def sandbox():
    """A temp dir with an empty scripts/, bin/ on PATH and a fake HOME."""
    root = tempfile.mkdtemp(prefix="hermes-deploy-test-")
    for d in ("repo/scripts", "bin", "home/.hermes", "home/.local/bin"):
        os.makedirs(f"{root}/{d}")
    env = dict(os.environ, HOME=f"{root}/home", PATH=f"{root}/bin:{os.environ['PATH']}")
    env.update(GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1")
    for k in [k for k in env if k.startswith(("MAKE", "MFLAGS"))]:
        del env[k]
    return root, env


def git(root, env, *args):
    cmd = ["git", "-C", f"{root}/repo", "-c", "user.name=t", "-c", "user.email=t@example.com", *args]
    return subprocess.run(cmd, env=env, check=True, capture_output=True, text=True).stdout.strip()


def run_deploy(*verify_codes):
    """Deploys the second of two commits; verify.sh exits with verify_codes in order, the last repeating."""
    root, env = sandbox()
    shutil.copy(f"{REPO}/scripts/deploy.sh", f"{root}/repo/scripts/deploy.sh")
    codes = " ".join(map(str, verify_codes))
    stub(
        f"{root}/repo/scripts/verify.sh",
        f'codes=({codes}); n=$(cat "{root}/runs" 2>/dev/null || echo 0); echo $((n+1)) > "{root}/runs"\n'
        'exit "${codes[n]:-${codes[${#codes[@]}-1]}}"',
    )
    with open(f"{root}/repo/Makefile", "w") as f:
        f.write("setup:\n\t@true\n")
    stub(f"{root}/bin/launchctl", "exit 0")
    stub(f"{root}/bin/sleep", "exit 0")
    git(root, env, "init", "-q", "-b", "master")
    git(root, env, "add", "-A")
    git(root, env, "commit", "-qm", "one")
    git(root, env, "commit", "-qm", "two", "--allow-empty")
    head = git(root, env, "rev-parse", "HEAD")
    # VERIFY_TIMEOUT=0 skips the quiet polls: each deploy attempt is exactly one verify run.
    run = subprocess.run(
        ["bash", f"{root}/repo/scripts/deploy.sh"],
        env=dict(env, VERIFY_TIMEOUT="0"), capture_output=True, text=True, timeout=60,
    )
    branch = git(root, env, "rev-parse", "--abbrev-ref", "HEAD")
    at_head = git(root, env, "rev-parse", "HEAD") == head
    shutil.rmtree(root)
    return run.returncode, run.stdout + run.stderr, branch, at_head


def run_verify(gateway_lines, host="localhost", serve_gated=True, gateway_exit=None):
    """The real verify.sh against stubbed probes; returns (exit code, output).

    The stubbed gateway checker exits like the real one (1 after a fail line) unless gateway_exit is set.
    """
    root, env = sandbox()
    shutil.copy(f"{REPO}/scripts/verify.sh", f"{root}/repo/scripts/verify.sh")
    if gateway_exit is None:
        gateway_exit = int(any(l.startswith("fail ") for l in gateway_lines))
    stub(
        f"{root}/repo/scripts/inference-gateway-check.sh",
        "\n".join([*(f"echo '{l}'" for l in gateway_lines), f"exit {gateway_exit}"]),
    )
    stub(f"{root}/home/.local/bin/secrets-run", f"echo '{host}'")
    status = json.dumps({"auth_required": serve_gated})
    stub(
        f"{root}/bin/curl",
        f'case "$*" in *ws-ticket*) printf 401 ;; */api/status*) echo \'{status}\' ;; *) printf 200 ;; esac',
    )
    stub(f"{root}/bin/make", "echo '    ✓ stub'")
    with open(f"{root}/home/.hermes/gateway_state.json", "w") as f:
        json.dump({"pid": os.getpid(), "gateway_state": "running",
                   "platforms": {"api_server": {"state": "connected"}}}, f)
    run = subprocess.run(
        ["bash", f"{root}/repo/scripts/verify.sh"], env=env, capture_output=True, text=True, timeout=60
    )
    shutil.rmtree(root)
    return run.returncode, run.stdout + run.stderr


def check(name, ok, detail=""):
    print(f"  {'✓' if ok else '✗'} {name}")
    assert ok, detail


def main():
    code, out, branch, at_head = run_deploy(3)
    check("external-only failure: non-zero, no rollback, still on the branch",
          code != 0 and branch == "master" and at_head and "external dependency" in out, out)

    code, out, branch, at_head = run_deploy(1, 0)
    check("own failure rolls back", code != 0 and branch == "HEAD" and not at_head and "ROLLED BACK:" in out, out)

    code, out, branch, at_head = run_deploy(1, 3)
    check("rollback during an outage counts as rolled back",
          code != 0 and not at_head and "ROLLED BACK:" in out and "ALSO FAILED" not in out, out)

    code, out, branch, at_head = run_deploy(0)
    check("healthy deploy exits 0", code == 0 and branch == "master" and at_head, out)

    healthy = ["ok inference gateway answering (build x)", "ok door token accepted (HTTP 200)"]
    down = ["fail inference gateway /health -> HTTP 503", "fail door token skipped: inference gateway unreachable"]

    code, out = run_verify(healthy)
    check("verify: healthy is 0", code == 0, out)
    code, out = run_verify(down)
    check("verify: inference gateway down is 3 and says why",
          code == 3 and "HTTP 503 [external dependency]" in out, out)
    code, out = run_verify(healthy, host="")
    check("verify: unresolved API host is 3", code == 3, out)
    code, out = run_verify(down, serve_gated=False)
    check("verify: an own failure beside an external one is 1", code == 1, out)
    code, out = run_verify([], gateway_exit=127)
    check("verify: a silent crashing checker is 1", code == 1 and "broke (exit 127" in out, out)
    code, out = run_verify([], gateway_exit=0)
    check("verify: a checker with no verdict is 1", code == 1 and "broke (exit 0" in out, out)
    code, out = run_verify(healthy[:1], gateway_exit=1)
    check("verify: a non-zero checker without a fail line is 1", code == 1, out)


if __name__ == "__main__":
    main()
