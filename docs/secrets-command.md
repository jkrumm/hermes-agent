# Secrets — native `secrets.command` over the headless cache

There is **no plaintext `~/.hermes/.env`** and **no launch wrapper**. Hermes resolves its
own secrets at startup through v0.19's `SecretSource` interface, configured in
`config.yaml` under `secrets.command`:

```yaml
secrets:
  command:
    enabled: true
    command: "$HOME/.local/bin/secrets-run export --env-file=$HOME/.hermes/.env.tpl | sed 's/^export //'"
    helper_timeout_seconds: 15
    override_existing: true
```

`secrets-run` is the dotfiles shim that decrypts the age-encrypted offline cache (see
global CLAUDE.md → "Headless secrets"). `.env.tpl` stays the single list of
`KEY=op://vault/item/field` refs — it is now consumed by the `command` source instead of
by an `op run` wrapper. The `sed` exists because `secrets-run export` emits
`export K='V'` while the bulk parser wants bare `K=V` (it strips one quote layer itself).
Measured 0.29s for 29 refs, well inside the budget (the source's default is a tight 3s).

**Why not `secrets.onepassword`** (also shipped in v0.19): it authenticates either via an
interactive `op` session — which **hangs** on this headless mini's biometric prompt, the
exact problem the cache solves — or via a standing `OP_SERVICE_ACCOUNT_TOKEN`. That token
is a *live* credential with continuous read access to its scoped vaults sitting on an
always-on box; the sealed cache is strictly stronger, because its contents are the
explicit `dotfiles-private/headless.refs` allowlist (T0/T1 only, `op://Private/*` refused
at seed time) and it cannot reach anything that wasn't deliberately sealed into it.

**What this replaced:** `scripts/gateway-cache-launch.sh`, a wrapper that `export`ed the
cache into the environment and `exec`'d the gateway, wired in as the launchd
`ProgramArguments`. It was fragile because `hermes gateway install` regenerates the
plist and drops the wrapper. The plist is now stock — the live `ProgramArguments`
runs `hermes_cli.stderr_timestamp` wrapping
`venv/bin/python -m hermes_cli.main gateway run --external-supervisor` — so a
reinstall is a no-op. Bonus: secrets now resolve for **every** hermes invocation
(gateway, CLI, cron), not just the launchd-started gateway — previously a manual
`hermes …` on the mini ran with *no* credentials at all, which made ad-hoc
dev/debug/monitoring work awkward.

**Fail-soft, and how that's covered.** The wrapper failed **closed** (non-zero exit →
gateway never started credential-less). The `command` source can't abort startup — it
degrades to "no secrets applied" plus a warning. Two layers close that gap, so the
regression is monitored rather than merely accepted:

- **Total failure** was already covered: `scripts/hermes-liveness.sh` (cron, every 5 min)
  only pings the UptimeKuma heartbeat when `platforms.api_server.state == "connected"`. A
  credential-less gateway has no API server key and can't bind it → no ping → UK alerts within ~6 min.
- **Partial failure** — e.g. the API server key renders but `HOMELAB_API_KEY` doesn't, so
  liveness looks green while every argo call 401s — is covered by an assertion added to
  the same script: it counts `KEY=` assignments in `.env.tpl` and requires `secrets-run
  export` to render at least that many, else it skips the ping. (`secrets-run` actually
  fails atomically on any unresolvable ref, so a partial cache yields 0 and trips this
  immediately; the count check also catches a ref *added* to `.env.tpl` but never seeded
  into `headless.refs` — the likeliest real-world drift.) The render is **retried once**
  after a 2s pause: it decrypts every ref 288×/day, and a single transient failure must
  not suppress the heartbeat and page for a healthy gateway. Both `secrets-run` calls are
  `timeout`-bounded so the 5-min cron can never hang and overlap. Residual, accepted: an
  empty or absent `.env.tpl` makes the assertion vacuous (`WANT=0`) — a gateway with no
  secrets can't bring the API server up, so the connected-check below catches that case anyway.

**What a terminal command sees is narrower than what the gateway holds.** Upstream strips
provider, tool and adapter credentials from terminal children, and also **every name a
`config.yaml` credential field references** (`api_key: ${NAME}`, `key_env`; `mcp_servers`
excepted). `terminal.env_passthrough` and a skill's `required_environment_variables` cannot
re-admit such a name. So a secret a skill curls with must not be referenced there: an unread
`homelab_api.api_key: ${HOMELAB_API_KEY}` block emptied the key in every turn and Argo answered
401. The door token is referenced by `tts.openai` / `stt.openai` (and is the model key), so
skills and cron prompts read its file inside the command instead.
`tests/test_terminal_secret_env.py` (`make check`, `make verify`) runs upstream's child-env
builder over this `config.yaml` for every secret a skill or cron prompt names.

**One value is not a 1Password ref:** the `hermes` door token, the bearer for the agent-workflows
audio door (`tts.openai` / `stt.openai` `api_key: ${AUDIO_DOOR_TOKEN}`) and inference gateway, under
five names (the "Secrets" section below). It lives in the local file
`~/.agent-workflows/data/door-tokens` (`hermes=<token>`, mode 0600, created by agent-workflows' deploy), so
`secrets.command` is `{ <secrets-run export | sed>; t=$(sed -n 's/^hermes=//p' <file> 2>/dev/null); [ -z "$t" ] || printf '%s=%s\n' <NAME "$t" for each of the five>; true; }`
— the token reaches the process environment like any other secret and never enters git. A missing
file leaves the variable unset (audio 401s); `make status` grades the `hermes=` line.

Manual check after any secrets change: `Command helper: applied 28 secrets` in
`hermes gateway status`, and `✓ secrets (23 refs …)` from `make status`; the 5 extra are the door-token names.

**launchd genuinely supervises the gateway** — `hermes gateway status` reports
it as such, so auto-start at login and auto-restart on crash are live.
`hermes gateway install` still prints `Bootstrap failed: 5` while repairing the
definition — that message is noise; check `gateway status` for the real state,
never `launchctl load` the plist by hand.

<!-- MOVED-SECRETS: moved verbatim from the root AGENTS.md (Secrets, 3395 bytes) -->

## Secrets — native `secrets.command` over the headless cache (v0.19.0+)

No plaintext `~/.hermes/.env`, no launch wrapper. `config.yaml`:

```yaml
secrets:
  command:
    enabled: true
    command: "{ <secrets-run export --env-file=$HOME/.hermes/.env.tpl | sed 's/^export //'>; <door token, below>; true; }"
    helper_timeout_seconds: 15
    override_existing: true
```

`secrets-run` is the dotfiles shim over the age-encrypted offline cache; `.env.tpl` stays the
list of `KEY=op://vault/item/field` refs. The `sed` exists because `export` emits
`export K='V'` while the bulk parser wants `K=V`. 0.29s for 29 refs (default budget 3s), and
secrets resolve for **every** hermes invocation — gateway, CLI, cron.

- **Not a 1Password ref: the door token, two names.** The `hermes=` line of the local
  `~/.agent-workflows/data/door-tokens` opens the audio door (:7792) and the inference gateway
  (:7794). The `command` reads it once into `t` and prints `AUDIO_DOOR_TOKEN` and
  `ANTHROPIC_API_KEY` (`OPENAI_API_KEY` and the two `HERMES_CUSTOM_*` key names went with the
  OpenAI leg, 2026-11-15). Write it `$t`, never `${t}`: config
  loading expands `${...}` first. A chained `sed` cannot do this, the first substitution changes
  the line the second one matches. A missing file leaves both unset (every model call and
  TTS/STT 401), graded by `make status` ("door token"), and pinned by
  `tests/test_gateway_provider.py`. Rotation: edit the file, restart the gateway **and**
  `com.jkrumm.hermes-serve`.
- **The gateway also renders `serve.env.tpl`** (second `secrets-run export` in the same command, fail-soft). Since v0.22.7 the gateway mounts the dashboard listener itself, and with `dashboard.public_url` set it exits at startup (`SystemExit: Refusing to bind dashboard…`, no log line — only a traceback from inside `start_gateway`) unless `HERMES_DASHBOARD_BASIC_AUTH_*` are in its env. A crash loop at "Stopping gateway..." 1 s after "Mounted plugin API routes" is this.
- **Not `secrets.onepassword`**: it needs an interactive `op` session (hangs headless) or a
  standing `OP_SERVICE_ACCOUNT_TOKEN` (a live credential on an always-on box). The sealed cache
  is strictly stronger — its contents are the explicit `dotfiles-private/headless.refs` allowlist.
- **Fail-soft, monitored.** The `command` source can't abort startup; it degrades to "no secrets
  applied" + a warning. `hermes-liveness.sh` covers both halves — total failure via
  `platforms.api_server.state == "connected"`, partial via `KEY=` count vs rendered count.
- Manual check: `Command helper: applied 28 secrets` in `hermes gateway status` (23 refs + the 3 serve refs + the 2
  door-token names), `✓ secrets (23 refs …)` from `make status`.
- **Never run `hermes model` on the mini** — it writes a plaintext `~/.hermes/.env`
  (`save_env_value`) that shadows the door-token names (`.env` wins over the secret scope); deleted 2026-09-07,
  and `hermes-backup.sh` excludes it so a recreated one never reaches homelab.
- **launchd works** — `ai.hermes.gateway` is genuinely supervised. The plist is stock (wraps
  `venv/bin/python -m hermes_cli.main gateway run --external-supervisor` in
  `hermes_cli.stderr_timestamp`), so `hermes gateway install` is a no-op; its `Bootstrap failed: 5`
  output is noise — check `gateway status`.

Rationale + what this replaced: **`docs/secrets-command.md`**.
