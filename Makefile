HERMES_REPO   := $(shell pwd)
HERMES_DIR    := $(HOME)/.hermes
# Upstream Hermes checkout the patches/ dir is applied to (see `make patch-check`).
HERMES_SRC    := $(HERMES_DIR)/hermes-agent
# Skills symlinked into ~/.hermes/skills/ — the curated set, 23 dirs (agent-platform Wave 2,
# 2026-10-04: 20, was 126; `prose` added 2026-10-19, `fleet` 2026-11-07, `agw-web` 2026-11-15). Retired siblings were folded into `<skill>/references/*.md` or deleted;
# git history is the archive. `skills/work/iu-*/` is gitignored (employer-internal) and rides
# inside the `work` symlink. Skills in HERMES_EXTERNAL_SKILLS have their source outside this
# repo (`fleet`: software-factory/integrations/hermes/fleet) and are linked from there.
HERMES_SKILLS := capture argo-api work karakeep obsidian reading wildrift agw-research agw-web image-delivery podcast prose briefing-tts hyperdx homelab homelab-ops hermes-gateway human-queue herdr verify home iris fleet

# Skills whose source lives in the software-factory checkout: name -> $(FACTORY_DIR)/integrations/hermes/<name>.
FACTORY_DIR ?= $(HOME)/SourceRoot/software-factory
HERMES_EXTERNAL_SKILLS := fleet

# Gateway plugins symlinked into ~/.hermes/plugins/ (none today). A plugin that lives only
# under ~/.hermes/ is one `hermes update` from unreviewable state, so a new one belongs here
# and must also be enabled once (`hermes plugins enable`).
HERMES_PLUGINS :=

# Scheduled jobs run as user LaunchAgents, not macOS crontab — see the Setup
# banner below for why. Templates live in launchd/, rendered into ~/Library/LaunchAgents.
LAUNCHD_DIR   := $(HERMES_REPO)/launchd
LAUNCHAGENTS  := $(HOME)/Library/LaunchAgents
# com.jkrumm.hermes-triage left with the act-loop it ran (2026-09-09); nothing replaced it.
# hermes-serve{,-liveness}: `hermes serve` for Hermes Desktop, restored 2026-10-15
# (owner decision — Desktop, the :8642 API (Iris) and the CLI are the surfaces).
HERMES_PLISTS := com.jkrumm.hermes-liveness com.jkrumm.hermes-backup \
                 com.jkrumm.hermes-serve com.jkrumm.hermes-serve-liveness
# Labels this repo used to install and no longer does. `_agents` unloads and
# removes each one, so a rename can never leave two agents racing the same port.
# com.parantoux.hermes-webui: hand-written into ~/Library/LaunchAgents by the
# agent on 2026-08-25 under a foreign reverse-DNS prefix, superseded by
# com.jkrumm.hermes-webui. The two hermes-webui{,-liveness} labels: the
# third-party WebUI clone, torn down 2026-09-07 and not coming back (the serve
# pair torn down with it was restored 2026-10-15, see HERMES_PLISTS).
HERMES_PLISTS_RETIRED := com.parantoux.hermes-webui \
                         com.jkrumm.hermes-webui com.jkrumm.hermes-webui-liveness
# The gateway's own LaunchAgent is installed by `hermes gateway install` (stock
# plist), not rendered from launchd/ — graded by `make status` alongside ours.
HERMES_GATEWAY_LABEL := ai.hermes.gateway

# TTS/STT is served by the agent-workflows audio door (http://127.0.0.1:7792/v1,
# LaunchAgent com.jkrumm.agent-workflows-audio) — Hermes only points its native
# openai TTS/STT providers at it in config.yaml, authenticated by the hermes line of
# the door-token file. No local audio service to install here.

# ============================================================================
# Setup — Mac Mini-only. Symlinks config + skills into ~/.hermes/, installs the
# liveness + backup LaunchAgents. Claude Code skills (hermes-validate,
# hermes-update) live committed at .claude/skills/ — no setup step needed; they
# auto-load when Claude is started inside this repo.
#
# `make setup` must be runnable non-interactively (from an agent on the headless
# mini, not just a human at a screen). Nothing in this chain may block on a TCC
# prompt — which is why the two scheduled jobs moved off macOS crontab, whose
# WRITE path (`crontab -`) needs Full Disk Access on the invoking process and
# hangs forever when it isn't granted. See _agents and cron-migrate below.
# ============================================================================

.PHONY: setup
setup:
	@echo ""
	@echo "  Setting up Hermes Agent (Mac Mini-only)..."
	@echo ""
	@$(MAKE) --no-print-directory _precheck
	@$(MAKE) --no-print-directory _symlinks
	@$(MAKE) --no-print-directory _agents
	@echo ""
	@echo "  Done. Follow-up:"
	@echo "    1. Create push monitors in UptimeKuma UI (Hermes Agent - Push, Hermes Backup - Push)"
	@echo "    2. Store push URLs:"
	@echo "         op item create --account tkrumm --vault hermes --category login \\"
	@echo "           --title uptime-kuma agent-push-url=<url> backup-push-url=<url>"
	@echo "    3. Confirm secrets resolve: 'make status' shows '✓ secrets (N refs …)'"
	@echo "       (no ~/.hermes/.env — config.yaml 'secrets.command' reads the secrets-run cache)"
	@echo ""

.PHONY: _precheck
_precheck:
	@echo "  Prerequisites..."
	@if ! command -v hermes >/dev/null 2>&1; then \
		echo "    ✗ hermes CLI not installed — run install per README.md §2"; \
		exit 1; \
	fi
	@echo "    ✓ hermes $$(hermes --version 2>/dev/null | head -1)"
	@mkdir -p "$(HERMES_DIR)"
	@mkdir -p "$(HERMES_DIR)/memories"
	@mkdir -p "$(HERMES_DIR)/skills"

.PHONY: _symlinks
_symlinks:
	@echo "  Hermes config symlinks..."
	@$(MAKE) --no-print-directory _link \
		SRC="$(HERMES_REPO)/config.yaml" \
		DST="$(HERMES_DIR)/config.yaml"
	@$(MAKE) --no-print-directory _link \
		SRC="$(HERMES_REPO)/.env.tpl" \
		DST="$(HERMES_DIR)/.env.tpl"
	@$(MAKE) --no-print-directory _link \
		SRC="$(HERMES_REPO)/serve.env.tpl" \
		DST="$(HERMES_DIR)/serve.env.tpl"
	@$(MAKE) --no-print-directory _link \
		SRC="$(HERMES_REPO)/SOUL.md" \
		DST="$(HERMES_DIR)/SOUL.md"
	@$(MAKE) --no-print-directory _link \
		SRC="$(HERMES_REPO)/cron" \
		DST="$(HERMES_DIR)/cron"
	@$(MAKE) --no-print-directory _link \
		SRC="$(HERMES_REPO)/scripts" \
		DST="$(HERMES_DIR)/scripts"
	@$(MAKE) --no-print-directory _link \
		SRC="$(HERMES_REPO)/hooks" \
		DST="$(HERMES_DIR)/hooks"
	@$(MAKE) --no-print-directory _link \
		SRC="$(HERMES_REPO)/config" \
		DST="$(HERMES_DIR)/config"
	@for plugin in $(HERMES_PLUGINS); do \
		$(MAKE) --no-print-directory _link \
			SRC="$(HERMES_REPO)/plugins/$$plugin" \
			DST="$(HERMES_DIR)/plugins/$$plugin"; \
	done
	@for skill in $(HERMES_SKILLS); do \
		src="$(HERMES_REPO)/skills/$$skill"; \
		case " $(HERMES_EXTERNAL_SKILLS) " in *" $$skill "*) src="$(FACTORY_DIR)/integrations/hermes/$$skill"; \
			[ -d "$$src" ] || { echo "  WARNING: external skill $$skill skipped, source missing: $$src"; continue; };; \
		esac; \
		$(MAKE) --no-print-directory _link SRC="$$src" DST="$(HERMES_DIR)/skills/$$skill"; \
	done
	@$(MAKE) --no-print-directory _copy \
		SRC="$(HERMES_REPO)/USER.md" \
		DST="$(HERMES_DIR)/memories/USER.md"
	@if [[ ! -f "$(HERMES_REPO)/scripts/briefing-state.json" ]]; then \
		echo "  Seeding briefing-state.json from .example..."; \
		cp "$(HERMES_REPO)/scripts/briefing-state.example.json" \
			"$(HERMES_REPO)/scripts/briefing-state.json"; \
	fi
	@if [[ ! -f "$(HERMES_REPO)/skills/capture/state.json" ]]; then \
		echo "  Seeding capture/state.json from .example..."; \
		cp "$(HERMES_REPO)/skills/capture/state.example.json" \
			"$(HERMES_REPO)/skills/capture/state.json"; \
	fi
	@if [[ ! -f "$(HERMES_REPO)/skills/karakeep/state.json" ]]; then \
		echo "  Seeding karakeep/state.json from .example..."; \
		cp "$(HERMES_REPO)/skills/karakeep/state.example.json" \
			"$(HERMES_REPO)/skills/karakeep/state.json"; \
	fi

.PHONY: _agents
_agents:
	@echo "  LaunchAgents (liveness + backup ping UptimeKuma; triage is the gateway-independent act-loop)..."
	@chmod +x $(HERMES_REPO)/scripts/hermes-liveness.sh $(HERMES_REPO)/scripts/hermes-backup.sh
	@mkdir -p "$(LAUNCHAGENTS)"
	@for label in $(HERMES_PLISTS_RETIRED); do \
		PLIST="$(LAUNCHAGENTS)/$$label.plist"; \
		if [ -f "$$PLIST" ]; then \
			launchctl bootout "gui/$$(id -u)/$$label" 2>/dev/null || launchctl unload "$$PLIST" 2>/dev/null || true; \
			rm -f "$$PLIST"; \
			echo "  → removed retired agent $$label"; \
		fi; \
	done
	@$(MAKE) --no-print-directory _render-plists PLISTS="$(HERMES_PLISTS)"
	@$(MAKE) --no-print-directory _legacy-cron-warn

# Renders __HOME__ into each $(LAUNCHD_DIR)/<label>.plist.template and (re)loads
# it only when the rendered content actually differs — so re-running `make setup`
# is a no-op that neither rewrites the file nor bounces a healthy agent. Same
# shape as dotfiles' _render-plists; kept local because this repo does not source
# that Makefile.
.PHONY: _render-plists
_render-plists:
	@for label in $(PLISTS); do \
		SRC="$(LAUNCHD_DIR)/$$label.plist.template"; \
		DST="$(LAUNCHAGENTS)/$$label.plist"; \
		TMP="$$(mktemp)"; \
		sed "s|__HOME__|$(HOME)|g" "$$SRC" > "$$TMP"; \
		if [ ! -f "$$DST" ] || ! diff -q "$$TMP" "$$DST" >/dev/null 2>&1; then \
			mv "$$TMP" "$$DST"; \
			launchctl unload "$$DST" 2>/dev/null || true; \
			launchctl load "$$DST"; \
			echo "    ✓ $$label (installed + loaded)"; \
		else \
			rm "$$TMP"; \
			echo "    · $$label (up to date)"; \
		fi; \
	done

# The liveness/backup jobs lived in macOS crontab until 2026-08-02. Leaving the
# old entries in place alongside the LaunchAgents double-fires both jobs — for
# the 03:00 backup that means two concurrent rsyncs onto the same destination, so
# this warns loudly rather than quietly tolerating the overlap. It does NOT clean
# up on its own: removing them is a `crontab -` WRITE, the exact TCC-blocking
# call this migration exists to keep out of `make setup`. That lives behind the
# explicit, bounded `make cron-migrate` below.
.PHONY: _legacy-cron-warn
_legacy-cron-warn:
	@if crontab -l 2>/dev/null | grep -q "hermes-liveness.sh\|hermes-backup.sh"; then \
		echo ""; \
		echo "    ⚠ legacy crontab entries still present — both jobs now fire TWICE"; \
		echo "      (the 03:00 backup would run two concurrent rsyncs to homelab)."; \
		echo "      Remove them once:  make cron-migrate"; \
	fi

## Remove the superseded hermes crontab entries (one-time, after the LaunchAgent
## migration). Separate from `make setup` on purpose: `crontab -` needs Full Disk
## Access on the invoking process, and without it macOS raises a TCC dialog that
## a headless mini has nobody to answer — the call then blocks indefinitely (one
## such `make setup` sat wedged for 19h). Bounded by `timeout` so the worst case
## is a 15s failure with instructions, never a hang. Run it from a terminal that
## HAS Full Disk Access (System Settings → Privacy & Security → Full Disk Access).
.PHONY: cron-migrate
cron-migrate:
	@if ! crontab -l 2>/dev/null | grep -q "hermes-liveness.sh\|hermes-backup.sh"; then \
		echo "  · no hermes crontab entries — nothing to migrate"; exit 0; \
	fi
	@TO=$$(command -v timeout || command -v gtimeout || true); \
	NEW=$$(crontab -l 2>/dev/null | grep -v "hermes-liveness.sh" | grep -v "hermes-backup.sh"); \
	if [ -z "$$TO" ]; then \
		echo "  ✗ no 'timeout' binary — refusing to run an unbounded 'crontab -'."; \
		echo "    brew install coreutils, or edit by hand: crontab -e"; exit 1; \
	fi; \
	if printf '%s\n' "$$NEW" | sed '/^$$/d' | $$TO 15 crontab -; then \
		echo "  ✓ hermes crontab entries removed (jobs now run as LaunchAgents)"; \
	else \
		echo "  ✗ 'crontab -' failed or timed out — almost certainly a TCC prompt"; \
		echo "    this process cannot answer. Re-run from a terminal with Full Disk"; \
		echo "    Access, or remove the two hermes lines by hand: crontab -e"; \
		exit 1; \
	fi

## Unload + remove the liveness/backup LaunchAgents.
.PHONY: agents-teardown
agents-teardown:
	@for label in $(HERMES_PLISTS); do \
		PLIST="$(LAUNCHAGENTS)/$$label.plist"; \
		launchctl unload "$$PLIST" 2>/dev/null || true; \
		rm -f "$$PLIST" "$$HOME/.local/state/jobs/$$label.json"; \
		echo "  ✓ $$label torn down (unloaded + plist + job state removed)"; \
	done

# ============================================================================
# Status
# ============================================================================

.PHONY: status
status:
	@echo ""
	@echo "  Hermes setup status"
	@command -v hermes >/dev/null 2>&1 \
		&& echo "    ✓ hermes CLI" \
		|| echo "    ✗ hermes CLI [not installed]"
	@$(MAKE) --no-print-directory _check DST="$(HERMES_DIR)/config.yaml"
	@$(MAKE) --no-print-directory _check DST="$(HERMES_DIR)/.env.tpl"
	@$(MAKE) --no-print-directory _check DST="$(HERMES_DIR)/serve.env.tpl"
	@$(MAKE) --no-print-directory _check DST="$(HERMES_DIR)/SOUL.md"
	@$(MAKE) --no-print-directory _check DST="$(HERMES_DIR)/cron"
	@$(MAKE) --no-print-directory _check DST="$(HERMES_DIR)/hooks"
	@$(MAKE) --no-print-directory _check DST="$(HERMES_DIR)/config"
	@for skill in $(HERMES_SKILLS); do \
		$(MAKE) --no-print-directory _check DST="$(HERMES_DIR)/skills/$$skill"; \
	done
	@# Secrets resolve natively via config.yaml `secrets.command` -> the dotfiles
	@# secrets-run cache. There is deliberately no ~/.hermes/.env any more, so this
	@# asserts the helper actually renders refs rather than checking for a file.
	@n=$$($(HOME)/.local/bin/secrets-run export --env-file="$(HERMES_DIR)/.env.tpl" 2>/dev/null | grep -c '^export ' || true); \
	if [ "$${n:-0}" -gt 0 ]; then \
		echo "    ✓ secrets ($$n refs via secrets-run cache)"; \
	else \
		echo "    ✗ secrets [secrets-run resolved nothing — gateway would start credential-less]"; \
	fi
	@curl -fsS http://127.0.0.1:7792/health >/dev/null 2>&1 \
		&& echo "    ✓ audio door (TTS/STT)" \
		|| echo "    ✗ audio door [not reachable — agent-workflows audio LaunchAgent on :7792]"
	@# agw inference gateway: health, then the door token (script owns the sequencing and wording)
	@/bin/bash scripts/inference-gateway-check.sh | sed -e 's/^ok /    ✓ /' -e 's/^fail /    ✗ /'
	@# `hermes serve` auth. Counted, not spot-checked: the launcher refuses below the
	@# full set (an absent username silently skips the provider), so a partial seed
	@# shows up as exit 78 there and as this line here.
	@n=$$(timeout 20 "$(HOME)/.local/bin/secrets-run" export --env-file="$(HERMES_DIR)/serve.env.tpl" 2>/dev/null | grep -c '^export ' || true); \
	w=$$(grep -cE '^[A-Za-z_][A-Za-z0-9_]*=' "$(HERMES_REPO)/serve.env.tpl"); \
	if [ "$${n:-0}" -ge "$$w" ]; then \
		echo "    ✓ serve auth ($$n/$$w refs via secrets-run cache)"; \
	else \
		echo "    ✗ serve auth [$${n:-0}/$$w refs — op://mini/hermes-serve/* unseeded]"; \
	fi
	@timeout 15 "$(HOME)/.local/bin/secrets-run" read op://hermes/uptime-kuma/serve-push-url >/dev/null 2>&1 \
		&& echo "    ✓ serve push url (UptimeKuma heartbeat)" \
		|| echo "    ✗ serve push url [op://hermes/uptime-kuma/serve-push-url unresolved]"
	@status=$$(curl -s --max-time 5 http://127.0.0.1:9119/api/status 2>/dev/null); \
	if printf '%s' "$$status" | /opt/homebrew/bin/jq -e '.auth_required == true' >/dev/null 2>&1; then \
		echo "    ✓ hermes serve (:9119, auth_required)"; \
	elif [ -n "$$status" ]; then \
		echo "    ✗ hermes serve [:9119 answers WITHOUT auth_required — the agent socket is open]"; \
	else \
		echo "    ✗ hermes serve [:9119 not answering]"; \
	fi
	@# LaunchAgents, graded the way dotfiles' doctor.sh grades them. A label that
	@# merely appears in `launchctl list` is not a healthy job: `launchctl print`
	@# is the only place the last exit code lives, and a KeepAlive job with no PID
	@# and a non-zero last exit is DOWN (launchd is respawning it into the same
	@# failure), not up. Exit 78 (EX_CONFIG) always fails — the job never started.
	@# A loaded-but-missing plist would survive a reboot only by luck, so the
	@# rendered file is asserted too. The gateway's stock plist is graded as well.
	@for label in $(HERMES_PLISTS) $(HERMES_GATEWAY_LABEL); do \
		PLIST="$(LAUNCHAGENTS)/$$label.plist"; \
		if [ ! -f "$$PLIST" ]; then \
			echo "    ✗ $$label [missing — run make setup]"; continue; \
		fi; \
		detail=$$(launchctl print "gui/$$(id -u)/$$label" 2>/dev/null) || { \
			echo "    ✗ $$label [plist present but not loaded — run make setup]"; continue; }; \
		exitcode=$$(printf '%s\n' "$$detail" | sed -n 's/.*last exit code = \([0-9]*\).*/\1/p' | head -1); \
		runs=$$(printf '%s\n' "$$detail" | sed -n 's/.*runs = \([0-9]*\).*/\1/p' | head -1); \
		keepalive=$$(/usr/bin/plutil -extract KeepAlive raw -o - "$$PLIST" 2>/dev/null || true); \
		running=0; printf '%s\n' "$$detail" | grep -q 'state = running' && running=1; \
		if [ "$${exitcode:-0}" = "78" ]; then \
			echo "    ✗ $$label [last exit 78 (EX_CONFIG — never started)$${runs:+ after $$runs runs}]"; \
		elif [ "$${exitcode:-0}" != "0" ] && [ "$$keepalive" = "true" ] && [ "$$running" -eq 0 ]; then \
			echo "    ✗ $$label [KeepAlive job is down, last exit $$exitcode$${runs:+ after $$runs runs}]"; \
		elif [ "$$running" -eq 1 ]; then \
			echo "    ✓ $$label (running)"; \
		else \
			echo "    ✓ $$label (last exit $${exitcode:-0}$${runs:+, $$runs runs})"; \
		fi; \
	done
	@if crontab -l 2>/dev/null | grep -q "hermes-liveness.sh\|hermes-backup.sh"; then \
		echo "    ✗ legacy crontab entries [double-firing — run make cron-migrate]"; \
	fi
	@# No approval prompts, no command guards (owner decision 2026-09-14):
	@# approvals.mode 'off', approve for every unattended context, the
	@# protected-instruction gate off (tirith left core upstream in config v50). A drift back is the 5-minute-approval-button
	@# stall again, so it is graded, not remembered.
	@"$(HERMES_DIR)/hermes-agent/venv/bin/python3" -c 'import yaml,sys;\
c=yaml.safe_load(open("$(HERMES_REPO)/config.yaml"));a=c.get("approvals") or {};\
bad=[k for k,v in (("mode","off"),("cron_mode","approve"),("single_query_mode","approve"),("unattended_mode","approve")) if str(a.get(k))!=v];\
s=c.get("security") or {};bad+=[k for k in ("protected_instruction_files",) if s.get(k) is not False];\
print("    ✓ approvals + guards off (no prompts)") if not bad else print("    ✗ approval prompts re-enabled [%s]" % ", ".join(bad))' 2>/dev/null \
		|| echo "    ✗ approvals check [could not parse config.yaml]"
	@$(MAKE) --no-print-directory cron-skills-check
	@$(MAKE) --no-print-directory skills-set-check
	@# The Hermes cron REGISTRY. jobs.json is gitignored runtime state, so the
	@# git-tracked list of what should be registered is the table in
	@# docs/scheduled-jobs.md, keyed by its State column (live | paused (<reason>)
	@# | retired). scripts/check-cron-registry.py owns the comparison logic
	@# (see tests/test_check_cron_registry.py for the unit coverage) — assert
	@# the live set against it in both directions: a `live` row with no live
	@# job (or a disabled/paused one) is a schedule that silently stopped; a
	@# `paused` row must have enabled:false AND a recorded paused_reason; a
	@# `retired` id must have NO live job; and any live job absent from the
	@# registry entirely is one that was created by hand and never written
	@# down — checked regardless of enabled (that is how the brain drift audit
	@# lived for three weeks in jobs.json alone).
	@python3 "$(HERMES_REPO)/scripts/check-cron-registry.py" \
		"$(HERMES_REPO)/docs/scheduled-jobs.md" "$(HERMES_DIR)/cron/jobs.json"
	@$(MAKE) --no-print-directory patch-check
	@$(MAKE) --no-print-directory seats-check
	@# Hermes writes into this repo through the skill symlinks during ordinary
	@# foreground use — it has authored whole nested skills under skills/homelab/
	@# and patched skills/homelab-ops/references/ in place. Those edits are real
	@# work and they are protected from the background curator (they resolve under
	@# skills.external_dirs), but nothing commits them and the watchdog's
	@# stray_skill source cannot see them: it skips symlinked top-level dirs, and
	@# would exclude anything under external_dirs anyway. Git is the only thing
	@# that notices, so ask it.
	@d=$$(git -C "$(HERMES_REPO)" status --porcelain -- skills 2>/dev/null); \
	if [ -z "$$d" ]; then \
		echo "    ✓ skills/ committed"; \
	else \
		echo "    ✗ skills/ has uncommitted agent-written content [read it, then commit or delete]"; \
		echo "$$d" | sed 's/^/        /'; \
	fi
	@echo "  CC skills (per-repo, auto-loaded by Claude Code inside this dir)"
	@for skill in hermes-update hermes-validate; do \
		if [ -d ".claude/skills/$$skill" ]; then \
			echo "    ✓ $$skill"; \
		else \
			echo "    ✗ $$skill [missing in .claude/skills/]"; \
		fi; \
	done
	@echo ""

# ============================================================================
# Local patches
# ============================================================================

# Asserts every patch in patches/ is currently applied to the live checkout.
#
# `git apply --reverse --check` succeeds exactly when a patch is already
# present, so this proves applied-ness without a worktree, without writing
# anything, and in milliseconds — cheap enough for `make status` to run on
# every invocation. It is the fast half of the guarantee the /hermes-update
# skill's byte-compare gives: that check also proves no *unpatched* local edit
# exists, which needs a scratch worktree and belongs in the update flow.
#
# Two distinct failures, deliberately reported apart, because the fixes differ:
#   not applied  — an update reset the tree and the re-apply loop was skipped
#                  or silently failed. Re-run the loop.
#   drifted      — the live file was edited past what the patch records. The
#                  patch is now the STALE half, and the next update's re-apply
#                  would silently revert the newer work. Regenerate it:
#                  git -C $(HERMES_SRC) diff HEAD -- <file> > patches/<name>.patch
.PHONY: patch-check
patch-check:
	@if [ ! -d "$(HERMES_SRC)/.git" ]; then \
		echo "    ✗ local patches [$(HERMES_SRC) is not a git checkout]"; exit 0; \
	fi; \
	ok=0; bad=""; \
	for p in "$(HERMES_REPO)"/patches/*.patch; do \
		[ -e "$$p" ] || continue; \
		n=$$(basename "$$p"); \
		f=$$(sed -n 's|^--- a/||p' "$$p" | head -1); \
		if git -C "$(HERMES_SRC)" apply --reverse --check "$$p" >/dev/null 2>&1; then \
			ok=$$((ok+1)); \
		elif [ -n "$$f" ] && ! git -C "$(HERMES_SRC)" diff --quiet HEAD -- "$$f" 2>/dev/null; then \
			bad="$$bad\n        · $$n [drifted — $$f is edited past the patch; regenerate]"; \
		else \
			bad="$$bad\n        · $$n [not applied — re-run the re-apply loop]"; \
		fi; \
	done; \
	total=$$(ls "$(HERMES_REPO)"/patches/*.patch 2>/dev/null | wc -l | tr -d ' '); \
	if [ -z "$$bad" ]; then \
		echo "    ✓ local patches ($$ok/$$total applied)"; \
	else \
		echo "    ✗ local patches ($$ok/$$total applied)"; \
		printf "$$bad\n"; \
	fi

# The five model seats (brain, compress, title, approval, vision) are literals in config.yaml but
# owned by agent-workflows' route table (`agw routes`, hermes.*). A drift check, not a render:
# config.yaml is read at gateway start and symlinked live, so a generated file would add a
# stale-until-setup state for nothing; a tier change fails here and is one edit plus a restart.
.PHONY: seats-check
seats-check:
	@$(HERMES_PY) "$(HERMES_REPO)/scripts/check-seats.py" "$(HERMES_REPO)/config.yaml"

# ============================================================================
# Repo contract (agent-platform): check / deploy / verify / logs
# ============================================================================

# Local validation, no side effects. Excludes test_checkpoint_store_excludes.py: its
# gc/cross-process-lock cases are timing-dependent and fail intermittently on a clean tree
# (run it by hand: `make test-checkpoint`).
# HERMES_DISABLE_LAZY_INSTALLS: since v0.21.6+669 upstream's bootstrap (prepare_launch) re-execs any
# process importing the tree into its managed store interpreter, which a bare test script never
# activates — every import then dies on `No module named 'ruamel'`. The tests import modules directly
# and need the venv as-is, so they opt out of that relaunch.
HERMES_PY := HERMES_DISABLE_LAZY_INSTALLS=1 $(HERMES_SRC)/venv/bin/python3

.PHONY: check
check:
	@fail=0; \
	for f in scripts/*.sh hooks/*.sh; do [ -e "$$f" ] || continue; bash -n "$$f" 2>/dev/null || zsh -n "$$f" || { echo "  ✗ syntax: $$f"; fail=1; }; done; \
	$(HERMES_PY) -m compileall -q scripts tests >/dev/null || { echo "  ✗ compileall"; fail=1; }; \
	$(MAKE) --no-print-directory patch-check | tee /dev/stderr | grep -q '✗' && fail=1; \
	$(MAKE) --no-print-directory seats-check | tee /dev/stderr | grep -q '✗' && fail=1; \
	for t in tests/test_*.py; do \
		[ "$$t" = tests/test_checkpoint_store_excludes.py ] && continue; \
		$(HERMES_PY) "$$t" >/tmp/hermes-check.out 2>&1 && echo "  ✓ $$t" || { echo "  ✗ $$t"; tail -15 /tmp/hermes-check.out; fail=1; }; \
	done; \
	exit $$fail

.PHONY: secret-env-check
secret-env-check:
	@$(HERMES_PY) tests/test_terminal_secret_env.py

.PHONY: test-checkpoint
test-checkpoint:
	$(HERMES_PY) tests/test_checkpoint_store_excludes.py

# Ships the checked-out HEAD: setup + gateway restart + verify; rolls back to HEAD~1 when this repo's
# deploy fails, not when only an external dependency check does (scripts/verify.sh exit 3).
.PHONY: deploy
deploy:
	@./scripts/deploy.sh

# Every skill a cron job preloads must actually resolve. The scheduler only
# logs a WARNING and runs anyway when one doesn't (cron/scheduler.py: "skill
# not found, skipping"), and the watchdog matches ERROR|CRITICAL only — so a
# renamed skill rots here invisibly. It did: the 2026-06 consolidation into
# argo-api/references/ left 7 dead names in the briefings for weeks.
.PHONY: cron-skills-check
cron-skills-check:
	@python3 -c 'import json,os,sys;\
p=os.path.expanduser("$(HERMES_DIR)/cron/jobs.json");\
sys.exit(0) if not os.path.exists(p) else None;\
d=json.load(open(p));\
bad=sorted({(j.get("name"),s) for j in d.get("jobs",[]) for s in (j.get("skills") or []) if not os.path.exists(os.path.expanduser("$(HERMES_DIR)/skills/"+s))});\
[print("    ✗ cron skill \"%s\" missing [job: %s]" % (s,n)) for n,s in bad];\
print("    ✓ cron job skills resolve") if not bad else None' 2>/dev/null \
		|| echo "    ✗ cron job skills [could not read jobs.json]"

# The live skill set must equal the declared one. Three drifts it catches: a repo skills/<dir>
# missing from HERMES_SKILLS (never linked), a live symlink into this repo that HERMES_SKILLS
# does not name (a retired skill still loaded), and a declared skill with no live link.
# Upstream-bundled and hub dirs under ~/.hermes/skills are not ours and are ignored.
# HERMES_EXTERNAL_SKILLS have no repo dir; their live symlinks point into $(FACTORY_DIR)/integrations/hermes/.
.PHONY: skills-set-check
skills-set-check:
	@declared=$$(printf '%s\n' $(HERMES_SKILLS) | sort); \
	declared_repo=$$(for n in $(HERMES_SKILLS); do echo " $(HERMES_EXTERNAL_SKILLS) " | grep -q " $$n " || echo "$$n"; done | sort); \
	repo=$$(find "$(HERMES_REPO)/skills" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; | sort); \
	live=$$(find "$(HERMES_DIR)/skills" -mindepth 1 -maxdepth 1 -type l -exec sh -c 'case "$$(readlink "$$1")" in "$(HERMES_REPO)/skills/"*|"$(FACTORY_DIR)/integrations/hermes/"*) basename "$$1";; esac' _ {} \; | sort); \
	bad=0; \
	for kind in repo live; do \
		eval "set=\$$$$kind"; \
		want="$$declared"; [ "$$kind" = repo ] && want="$$declared_repo"; \
		for n in $$set; do echo "$$want" | grep -qx "$$n" || { echo "    ✗ skills $$kind has undeclared: $$n [add to HERMES_SKILLS or retire]"; bad=1; }; done; \
		for n in $$want; do echo "$$set" | grep -qx "$$n" || { echo "    ✗ skills $$kind lacks declared: $$n [run make setup]"; bad=1; }; done; \
	done; \
	[ "$$bad" = 0 ] && echo "    ✓ live skill set matches HERMES_SKILLS ($$(echo "$$declared" | wc -l | tr -d ' '))" || true

# Probes the live gateway (process, API server, /health, patches). Exit 0 = healthy.
.PHONY: verify
verify:
	@./scripts/verify.sh

# Installed Hermes vs the newest stable upstream tag (`hermes --version` vs a fetched tag list).
# Exit 0 current, 1 behind (last line names /hermes-update), 2 could not tell. Weekly factory
# hygiene probe `upstream` (project.yaml); never updates or restarts anything.
.PHONY: upstream-check
upstream-check:
	@HERMES_SRC="$(HERMES_SRC)" ./scripts/upstream-check.sh

# The checkout is the live config, so the deployed commit is its HEAD. One line, read-only.
.PHONY: version
version:
	@git -C "$(HERMES_REPO)" rev-parse HEAD

# Bounded tail of the gateway logs, then exits.
.PHONY: logs
logs:
	@echo "== gateway.error.log (last 30) =="; tail -n 30 "$(HERMES_DIR)/logs/gateway.error.log"
	@echo "== errors.log (last 30) =="; tail -n 30 "$(HERMES_DIR)/logs/errors.log"
	@echo "== agent.log (last 60) =="; tail -n 60 "$(HERMES_DIR)/logs/agent.log"

# ============================================================================
# Helpers (lifted from dotfiles Makefile)
# ============================================================================

.PHONY: _link
_link:
	@if [ -L "$(DST)" ] && [ "$$(readlink $(DST))" = "$(SRC)" ]; then \
		echo "    · $(notdir $(DST)) (ok)"; \
	else \
		if [ -e "$(DST)" ] && [ ! -L "$(DST)" ]; then \
			echo "    Backing up $(DST) → $(DST).bak"; \
			mv "$(DST)" "$(DST).bak"; \
		fi; \
		ln -sfn "$(SRC)" "$(DST)"; \
		echo "    ✓ $(notdir $(DST))"; \
	fi

.PHONY: _copy
_copy:
	@if [ -f "$(DST)" ] && cmp -s "$(SRC)" "$(DST)"; then \
		echo "    · $(notdir $(DST)) (ok)"; \
	else \
		cp "$(SRC)" "$(DST)"; \
		echo "    ✓ $(notdir $(DST)) (copied)"; \
	fi

.PHONY: _check
_check:
	@if [ -L "$(DST)" ] && [ -e "$(DST)" ]; then \
		echo "    ✓ $(notdir $(DST))"; \
	elif [ -L "$(DST)" ]; then \
		echo "    ✗ $(notdir $(DST)) [BROKEN]"; \
	elif [ -e "$(DST)" ]; then \
		echo "    ✗ $(notdir $(DST)) [real file — run make setup]"; \
	else \
		echo "    ✗ $(notdir $(DST)) [missing — run make setup]"; \
	fi

# ============================================================================
# Help
# ============================================================================

.PHONY: help
help:
	@echo ""
	@echo "  hermes-agent"
	@echo ""
	@echo "  make setup           Mac Mini-only — config symlinks, LaunchAgents, CC skills"
	@echo "  make status          Verify symlinks, audio door, LaunchAgents (graded), cron registry, CC skills"
	@echo "  make check           Syntax + unit tests + patch-check (no side effects)"
	@echo "  make deploy          Setup + restart gateway + verify; roll back to HEAD~1 if this repo's deploy fails"
	@echo "  make verify          Probe the live gateway (exit 0 = healthy)"
	@echo "  make version         Print the deployed commit sha (checkout HEAD)"
	@echo "  make logs            Bounded tail of gateway logs"
	@echo "  make patch-check     Assert every patches/*.patch is applied to the live checkout"
	@echo "  make cron-migrate    One-time — drop the superseded crontab entries"
	@echo "  make agents-teardown Unload + remove the liveness/backup LaunchAgents"
	@echo ""
