#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 exc-D inc.

set -e

# ====================================================
# Dixlase setup script
# Purpose: Clone the core from GitHub and build the Docker environment.
#
# Usage:
#   ./setup.sh                  # Built-assets mode (no Vite dev server)
#   ./setup.sh --dev            # Development mode (Vite hot-reload)
#   ./setup.sh <ref>            # Clone the given branch or tag (default: newest release)
#   ./setup.sh --dev <ref>      # Development mode + the given branch or tag
# ====================================================

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

# Once the containers have run, app-entrypoint.sh owns several paths
# under html/ as www-data (storage/, bootstrap/cache/,
# resources/src/common/css/, plugins/, themes/) so php-fpm can write
# there. On hosts that do not virtualize bind-mount ownership (Linux)
# the host user can then no longer delete those paths or create entries
# inside them, which breaks re-running this script. Run such operations
# through a throwaway root container instead — the same approach
# reset.sh uses. Best-effort: a machine without a usable docker daemon
# has not run the containers either, so the host-side path still works.
docker_root() {
    docker run --rm -v "$SCRIPT_DIR:/work" alpine sh -c "$1" 2>/dev/null || true
}

# Prompts need a terminal. With stdin redirected or closed - a pipeline, a CI
# step, < /dev/null - read fails at end of input, and under set -e the run
# stopped there without saying anything. So ask() answers for itself and
# prints what it assumed. The assumed answer is always the one that keeps
# what is on disk, even where the interactive default deletes: a guess must
# not drop someone's database.
#
# $1 is the prompt, $2 the answer to assume. The answer is left in ANSWER.
# The database image is pinned in docker-compose.yml, overridable with DB_IMAGE
# in .env. MariaDB upgrades mysql/ in place when it starts and no older server
# will open that directory afterwards, so starting a line other than the one the
# data directory records cannot be undone. Read both and compare.
db_image_line() {
    # mariadb:12.3.3 -> 12.3, and 12.3.3-MariaDB -> 12.3. Everything the tag
    # cannot be read as a version (latest, a digest, no tag at all, a registry
    # that carries a port) comes back empty, so the caller skips a comparison
    # it has no business making.
    printf '%s\n' "$1" | sed 's|.*:||' | sed -n 's|^\([0-9][0-9]*\.[0-9][0-9]*\).*|\1|p'
}

db_image_setting() {
    _img=$(grep '^DB_IMAGE=' .env 2>/dev/null | cut -d'=' -f2- | tr -d '[:space:]"')
    if [ -z "$_img" ]; then
        _img=$(sed -n 's|^[[:space:]]*image: *[$]{DB_IMAGE:-\([^}]*\)}.*|\1|p' docker-compose.yml | head -1)
    fi
    printf '%s\n' "$_img"
}

ask() {
    if read -r -p "$1" ANSWER; then
        # bash prints the -p prompt only to a terminal, so a run that pipes its
        # answers in would log neither the question nor what was answered.
        [ -t 0 ] || echo "$1$ANSWER"
        return
    fi
    ANSWER="$2"
    echo "$1$ANSWER"
    echo "      (no answer: assumed $ANSWER, which keeps what is already there)"
}

# Repository URLs can be overridden via environment variables. Default is public HTTPS.
REPO_URL="${DIXLASE_REPO_URL:-https://github.com/Dixlase/dixlase-core.git}"

# The newest release tag in the core repository, read from the remote. A git
# command rather than the GitHub API: no new dependency, and no anonymous
# rate limit to run into. sort -t. -k1,1n rather than sort -V, which BSD and
# GNU do not agree on, and never a plain sort, which orders v0.1.9 after
# v0.1.12. The vX.Y.Z filter leaves out a suffixed tag, so a -dev or an -rc
# tag is never picked. Prints nothing when no tag matches or the remote
# cannot be reached.
resolve_newest_release_tag() {
    git ls-remote --tags --refs "$REPO_URL" 2>/dev/null \
        | awk '{print $2}' | sed 's|refs/tags/||' \
        | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' \
        | sed 's/^v//' | sort -t. -k1,1n -k2,2n -k3,3n | tail -n 1 | sed 's/^/v/'
}

# Parse arguments: --dev flag and the branch or tag to install
DEV_MODE=false
REF=""
for arg in "$@"; do
    case "$arg" in
        --dev) DEV_MODE=true ;;
        *) REF="$arg" ;;
    esac
done

# With no ref given, install the newest release rather than the tip of the
# development branch. Core squash-merges every pull request into main as it
# lands, so main is normally ahead of the newest tag, and a plain ./setup.sh
# used to install a build nobody had released. An explicit ref still wins, so
# ./setup.sh main installs the development branch.
if [ -n "$REF" ]; then
    CORE_LABEL="$REF"
else
    REF=$(resolve_newest_release_tag || true)
    if [ -n "$REF" ]; then
        CORE_LABEL="$REF (newest release)"
    else
        # A fork with no releases, or no network. Installing the development
        # branch is better than refusing to install at all; say which it is.
        REF="main"
        CORE_LABEL="main (no release tag found)"
    fi
fi

if [ "$DEV_MODE" = true ]; then
    MODE_LABEL="Development mode (Vite hot-reload)"
else
    # Not called "production mode": this stack is a local trial, and the name
    # invited people to treat it as hardened for a server. All it decides is
    # whether Vite serves the assets or they are built ahead of time.
    MODE_LABEL="Built-assets mode (no Vite dev server)"
fi

echo "========================================"
echo "  Dixlase Setup"
echo "  Mode:   $MODE_LABEL"
echo "  Core:   $CORE_LABEL"
echo "========================================"
echo ""

# A fresh html/ cannot use the database of an earlier install. Core finds a
# migrated database while INSTALLED=false, takes it for an install waiting
# to be finalized, and sends every wizard step to the completion screen; the
# new APP_KEY cannot read its encrypted values either. So before html/ is
# cloned, offer to remove a mysql/ that still holds data — the same pair
# reset.sh removes. rmdir clears an empty mysql/ without asking.
offer_to_remove_old_database() {
    if [ ! -d "mysql" ] || rmdir mysql 2>/dev/null; then
        return
    fi
    echo "  mysql/ holds the database of an earlier install. A fresh html/"
    echo "  cannot use it: the install wizard would skip to the completion screen."
    # Without a terminal this keeps mysql/: the interactive default deletes it,
    # which is not an answer to assume for a database.
    ask "  Delete mysql/ as well? (Y/n): " n
    if [ "$ANSWER" = "n" ] || [ "$ANSWER" = "N" ]; then
        echo "  Keeping mysql/. The install wizard will skip to the completion"
        echo "  screen; run ./reset.sh to start from an empty database."
        return
    fi
    echo "  Deleting mysql/..."
    # The database container keeps its files open; remove it first.
    docker compose rm -sf mysql >/dev/null 2>&1 || true
    docker_root 'rm -rf /work/mysql'
    rm -rf mysql 2>/dev/null || true
    if [ -d "mysql" ]; then
        echo "  Could not remove mysql/. Remove it by hand (or run ./reset.sh),"
        echo "  then run ./setup.sh again."
        exit 1
    fi
}

# -------------------------------------------------
# 1. Clone the core from GitHub
# -------------------------------------------------
if [ -d "html" ]; then
    echo "[1/6] html/ already exists."
    ask "  Delete and re-clone? (y/N): " n
    if [ "$ANSWER" = "y" ] || [ "$ANSWER" = "Y" ]; then
        offer_to_remove_old_database
        echo "  Deleting html/..."
        docker_root 'rm -rf /work/html'
        rm -rf html
        echo "  Cloning from GitHub..."
        git -c advice.detachedHead=false clone -b "$REF" "$REPO_URL" html
    else
        echo "  Keeping existing html/."
    fi
else
    echo "[1/6] Cloning from GitHub..."
    offer_to_remove_old_database
    git -c advice.detachedHead=false clone -b "$REF" "$REPO_URL" html
fi

cd html

# git clone of core left an empty placeholder directory for every
# submodule listed in core's .gitmodules. themes/DixlaseOnePage now
# arrives with composer install in step [5/6]; plugins are left to the
# wizard. Remove the empty placeholders so html/ does not look
# half-installed. rmdir is safe: it only deletes empty directories,
# so anything already populated by a re-run or local work is left
# untouched.
if [ -f .gitmodules ]; then
    while IFS= read -r submodule_path; do
        if [ -d "$submodule_path" ] && rmdir "$submodule_path" 2>/dev/null; then
            echo "  Removed empty submodule placeholder: $submodule_path"
        fi
    done < <(git config -f .gitmodules --get-regexp '^submodule\..*\.path$' | awk '{print $2}')
fi

cd ..

# -------------------------------------------------
# 2. Set up .env
# -------------------------------------------------
echo ""
echo "[2/6] Setting up .env..."

# Root .env (used by Docker Compose to interpolate ports / DB credentials).
# It holds the database passwords and the php-fpm reset token, so create it
# 0600 instead of inheriting the shell's umask (0644 on most systems, which
# on a multi-user host means every account can read them). An existing .env
# is left exactly as the operator has it, permissions included.
if [ ! -f ".env" ]; then
    (umask 077 && cp .env.example .env)
    chmod 600 .env
    echo "  Copied .env.example -> .env (for Docker Compose, mode 600)."
else
    echo "  .env already exists (skipped)."
fi

# Generate a random php-fpm opcache-reset token if .env does not already
# carry a non-empty one. docker-compose interpolates it into the app
# container's CORE_FPM_RESET_TOKEN, and the deployed core reads it on both
# ends of the /system/fpm-cache-reset call so web-triggered core updates
# can refresh php-fpm's opcache over HTTP instead of signalling php-fpm
# (PID 1), which the www-data worker cannot do.
CORE_FPM_RESET_TOKEN_VAL=$(grep '^CORE_FPM_RESET_TOKEN=' .env | cut -d'=' -f2- | tr -d '[:space:]"')
if [ -z "$CORE_FPM_RESET_TOKEN_VAL" ]; then
    NEW_FPM_RESET_TOKEN=$(openssl rand -hex 32)
    if grep -q '^CORE_FPM_RESET_TOKEN=' .env; then
        sed -i.bak "s|^CORE_FPM_RESET_TOKEN=.*|CORE_FPM_RESET_TOKEN=${NEW_FPM_RESET_TOKEN}|" .env && rm -f .env.bak
    else
        printf 'CORE_FPM_RESET_TOKEN=%s\n' "$NEW_FPM_RESET_TOKEN" >> .env
    fi
    echo "  Generated CORE_FPM_RESET_TOKEN for php-fpm opcache reset."
fi

# Generate a profiler key the same way, but only when the profiler is
# actually asked for. The key is what guards the profiler: without it
# app-entrypoint.sh leaves the extension unloaded, because the address PHP
# sees for every request is the web container's, so an address whitelist
# cannot tell an operator from a visitor.
PROFILER_VAL=$(grep '^PROFILER=' .env | cut -d'=' -f2- | tr -d '[:space:]"' | tr '[:upper:]' '[:lower:]')
if [ "$PROFILER_VAL" = "true" ]; then
    PROFILER_KEY_VAL=$(grep '^PROFILER_KEY=' .env | cut -d'=' -f2- | tr -d '[:space:]"')
    if [ -z "$PROFILER_KEY_VAL" ]; then
        NEW_PROFILER_KEY=$(openssl rand -hex 32)
        if grep -q '^PROFILER_KEY=' .env; then
            sed -i.bak "s|^PROFILER_KEY=.*|PROFILER_KEY=${NEW_PROFILER_KEY}|" .env && rm -f .env.bak
        else
            printf 'PROFILER_KEY=%s\n' "$NEW_PROFILER_KEY" >> .env
        fi
        echo "  Generated PROFILER_KEY for the request profiler."
    fi
    echo "  PROFILER=true: the image carries the profiler. Keep this off on a server."
fi

# Derive NGINX_VARIANT from the HTTPS flag and COMPOSE_PROFILES from
# VITE / REDIS. Values are exported to setup.sh's process environment
# so docker-compose picks them up below; we deliberately do NOT write
# them back to .env (.env is user-owned). --dev forces VITE on.
HTTPS_VAL=$(grep '^HTTPS=' .env | cut -d'=' -f2 | tr -d '[:space:]"' | tr '[:upper:]' '[:lower:]')
if [ "$HTTPS_VAL" = "true" ] || [ "$HTTPS_VAL" = "1" ]; then
    NGINX_VARIANT=https
else
    NGINX_VARIANT=http
fi

VITE_VAL=$(grep '^VITE=' .env | cut -d'=' -f2 | tr -d '[:space:]"' | tr '[:upper:]' '[:lower:]')
REDIS_VAL=$(grep '^REDIS=' .env | cut -d'=' -f2 | tr -d '[:space:]"' | tr '[:upper:]' '[:lower:]')
CRON_VAL=$(grep '^CRON=' .env | cut -d'=' -f2 | tr -d '[:space:]"' | tr '[:upper:]' '[:lower:]')
TOOLS_VAL=$(grep '^TOOLS=' .env | cut -d'=' -f2 | tr -d '[:space:]"' | tr '[:upper:]' '[:lower:]')
RUNTIME_VAL=$(grep '^DIXLASE_RUNTIME=' .env | cut -d'=' -f2 | tr -d '[:space:]"' | tr '[:upper:]' '[:lower:]')
if [ "$DEV_MODE" = true ]; then
    VITE_VAL=true
fi
COMPOSE_PROFILES=""
if [ "$VITE_VAL" = "true" ] || [ "$VITE_VAL" = "1" ]; then
    COMPOSE_PROFILES="dev"
fi
# REDIS defaults to false when unset/empty.
if [ "$REDIS_VAL" = "true" ] || [ "$REDIS_VAL" = "1" ]; then
    [ -n "$COMPOSE_PROFILES" ] && COMPOSE_PROFILES="${COMPOSE_PROFILES},redis" || COMPOSE_PROFILES="redis"
fi
# CRON defaults to true when unset/empty so the Laravel scheduler runs
# out of the box (required for automatic extension update checks).
# Operators that already invoke `php artisan schedule:run` from a host
# cron set CRON=false to opt out.
if [ -z "$CRON_VAL" ] || [ "$CRON_VAL" = "true" ] || [ "$CRON_VAL" = "1" ]; then
    [ -n "$COMPOSE_PROFILES" ] && COMPOSE_PROFILES="${COMPOSE_PROFILES},cron" || COMPOSE_PROFILES="cron"
fi
# TOOLS defaults to true when unset (Adminer + Mailpit), which is also what
# a .env written before this flag existed means. Both are published on
# 127.0.0.1 only; TOOLS=false does not start them at all.
if [ -z "$TOOLS_VAL" ] || [ "$TOOLS_VAL" = "true" ] || [ "$TOOLS_VAL" = "1" ]; then
    [ -n "$COMPOSE_PROFILES" ] && COMPOSE_PROFILES="${COMPOSE_PROFILES},tools" || COMPOSE_PROFILES="tools"
fi
# DIXLASE_RUNTIME defaults to fpm, which is also what an .env written before
# this flag existed means. octane adds a FrankenPHP container beside php-fpm
# rather than in place of it, so one install can be served and measured on
# both runtimes.
if [ "$RUNTIME_VAL" = "octane" ]; then
    [ -n "$COMPOSE_PROFILES" ] && COMPOSE_PROFILES="${COMPOSE_PROFILES},octane" || COMPOSE_PROFILES="octane"
fi

export NGINX_VARIANT COMPOSE_PROFILES

echo "  Selected nginx variant: nginx.$NGINX_VARIANT.conf (HTTPS=$HTTPS_VAL)"
echo "  Active compose profiles: ${COMPOSE_PROFILES:-none} (VITE=$VITE_VAL REDIS=${REDIS_VAL:-false} CRON=${CRON_VAL:-true} TOOLS=${TOOLS_VAL:-true})"
if [ "$RUNTIME_VAL" = "octane" ]; then
    echo "  DIXLASE_RUNTIME=octane: FrankenPHP worker mode runs beside php-fpm. Development only."
fi

# Warn when the default database credentials are still in place AND something
# is published past this machine. Either alone is a normal state: the defaults
# are a convenience on a loopback-only stack, and a reachable bind address is
# a deliberate choice. Together they are an open database.
EXPOSED_SERVICES=""
for bind_var in DB_BIND_ADDRESS ADMINER_BIND_ADDRESS MAILPIT_BIND_ADDRESS VITE_BIND_ADDRESS; do
    bind_val=$(grep "^${bind_var}=" .env | cut -d'=' -f2 | tr -d '[:space:]"')
    case "$bind_val" in
        "" | 127.0.0.1 | localhost | ::1) ;;
        *) EXPOSED_SERVICES="${EXPOSED_SERVICES} ${bind_var}=${bind_val}" ;;
    esac
done
DEFAULT_CREDENTIALS=""
for cred_var in DB_PASSWORD DB_ROOT_PASSWORD; do
    cred_val=$(grep "^${cred_var}=" .env | cut -d'=' -f2 | tr -d '[:space:]"')
    cred_example=$(grep "^${cred_var}=" .env.example | cut -d'=' -f2 | tr -d '[:space:]"')
    if [ -n "$cred_example" ] && [ "$cred_val" = "$cred_example" ]; then
        DEFAULT_CREDENTIALS="${DEFAULT_CREDENTIALS} ${cred_var}"
    fi
done
if [ -n "$EXPOSED_SERVICES" ] && [ -n "$DEFAULT_CREDENTIALS" ]; then
    echo ""
    echo "  --- WARNING: default credentials on a reachable address ---"
    echo "    Still at the .env.example defaults:$DEFAULT_CREDENTIALS"
    echo "    Published beyond this machine:$EXPOSED_SERVICES"
    echo "    Anyone who can reach those ports can sign in to the database."
    echo "    Either set every *_BIND_ADDRESS back to 127.0.0.1, or change the"
    echo "    passwords in .env and start over with ./reset.sh (MariaDB reads"
    echo "    them only when its data directory is created)."
    echo "  -----------------------------------------------------------"
    echo ""
fi

# Sync DEV_MODE with the effective VITE flag so step [6/6] and other
# downstream logic reflect what actually runs.
if [ "$VITE_VAL" = "true" ] || [ "$VITE_VAL" = "1" ]; then
    DEV_MODE=true
fi

# -------------------------------------------------
# 3. Generate SSL certificate
# -------------------------------------------------
echo ""
echo "[3/6] Generating SSL certificate..."

if [ -f "certs/localhost.crt" ] && [ -f "certs/localhost.key" ]; then
    echo "  Certificate already exists (skipped)."
else
    mkdir -p certs
    openssl genrsa -out certs/localhost.key 2048 2>/dev/null
    openssl req -new -key certs/localhost.key -out certs/localhost.csr \
        -subj "/C=JP/ST=Tokyo/L=Tokyo/O=Dixlase/OU=Local/CN=localhost" 2>/dev/null
    openssl x509 -req -days 365 -in certs/localhost.csr \
        -signkey certs/localhost.key -out certs/localhost.crt \
        -extfile <(printf "subjectAltName=DNS:localhost,DNS:*.localhost,IP:127.0.0.1") 2>/dev/null
    rm -f certs/localhost.csr
    chmod 600 certs/localhost.key
    chmod 644 certs/localhost.crt
    echo "  Certificate generated."
fi

# -------------------------------------------------
# 4. Build and start Docker containers
# -------------------------------------------------
echo ""
echo "[4/6] Building and starting Docker containers..."
# If containers from a previous run exist, offer to recreate them.
# Recreation guarantees a clean state and avoids Docker Desktop bind-mount
# caching where freshly built host files are not visible to running containers.
KEPT_CONTAINERS=false
EXISTING_CONTAINERS=$(docker compose ps -aq 2>/dev/null | wc -l | tr -d ' ')
if [ "$EXISTING_CONTAINERS" -gt 0 ]; then
    echo "  Existing containers detected ($EXISTING_CONTAINERS)."
    ask "  Recreate them for a clean start? (y/N): " n
    if [ "$ANSWER" = "y" ] || [ "$ANSWER" = "Y" ]; then
        echo "  Removing existing containers..."
        docker compose down
    else
        echo "  Keeping existing containers (in-place restart)."
        KEPT_CONTAINERS=true
    fi
fi

# A data directory that MariaDB has upgraded is readable only by that server
# line or a newer one, so this step stops rather than move the database as a
# side effect of starting the stack.
if [ -f mysql/mariadb_upgrade_info ]; then
    DB_IMAGE_VAL=$(db_image_setting)
    DATA_LINE=$(db_image_line "$(tr -d '\r\n' < mysql/mariadb_upgrade_info)")
    IMAGE_LINE=$(db_image_line "$DB_IMAGE_VAL")
    if [ -n "$DATA_LINE" ] && [ -n "$IMAGE_LINE" ] && [ "$DATA_LINE" != "$IMAGE_LINE" ]; then
        echo ""
        echo "  mysql/ was last upgraded by MariaDB $DATA_LINE, and this run would start"
        echo "  $DB_IMAGE_VAL. MariaDB upgrades the data directory in place, and no older"
        echo "  server will open it afterwards, so the move cannot be undone."
        echo ""
        echo "  To keep the database on the line it is on, set this in .env:"
        echo "    DB_IMAGE=mariadb:$DATA_LINE"
        echo ""
        echo "  To move it on purpose, dump the database on its current line first, then"
        echo "  set DB_IMAGE to the line you want and run this again."
        exit 1
    fi
fi

# Active profiles are picked up from COMPOSE_PROFILES exported above.
#
# In development mode the vite container installs node_modules itself when
# it finds none, while step [5/6] runs npm install in the app container on
# the same html/ tree. Run at the same time, the two installs delete each
# other's directories and leave node_modules broken (ENOTEMPTY, then
# "vite: not found"). So vite is held back here and started once step
# [5/6] has finished; its entrypoint then finds node_modules and skips its
# own install.
#
# The octane container is held back for a different reason: its command
# refuses to start when html/ has no vendor/laravel/octane, and composer
# install is step [5/6]. On a fresh install the refusal is therefore
# certain, and `restart: "no"` makes it final — the worker stayed dead
# while setup.sh reported the octane profile as active, and the message it
# left in the log ("html/ has no laravel/octane") was no longer true by
# the time anyone read it (#98). The image is still built here; only the
# container waits.
#
# It is started at the very end of this script, not after composer install:
# that is what the comment there is about.
VITE_ENABLED=false
case ",${COMPOSE_PROFILES}," in *,dev,*) VITE_ENABLED=true ;; esac
OCTANE_ENABLED=false
case ",${COMPOSE_PROFILES}," in *,octane,*) OCTANE_ENABLED=true ;; esac
#
# web (nginx) is held back as well, until the end of this script (#114).
# Started here, it published the site minutes before step [6/6] had built
# the assets, and anyone who opened the URL early got Laravel's
# "Vite manifest not found" exception page instead of the install wizard.
# On a re-run with the containers kept this stops a running web, which is
# what a site being set up again should do; it comes back at the end.
UP_SCALE=(--scale web=0)
[ "$VITE_ENABLED" = true ] && UP_SCALE+=(--scale vite=0)
[ "$OCTANE_ENABLED" = true ] && UP_SCALE+=(--scale octane=0)
docker compose build
docker compose up -d "${UP_SCALE[@]}"

# `up -d` leaves an already-running container untouched, so the
# entrypoint's self-heal would not run against the html/ tree the steps
# above just rewrote — and the ownership handed back to the host user
# for the theme clone would stay that way. Restart the app container to
# make the promised in-place restart real.
if [ "$KEPT_CONTAINERS" = true ]; then
    echo "  Restarting the app container to re-apply container-side ownership..."
    docker compose restart dixlase.test
fi

# `up -d` starts what the active profiles name; it does not stop a container
# whose flag was just turned off. Switching VITE / REDIS / CRON / TOOLS off and
# re-running setup.sh therefore left the old container running, so the stack no
# longer matched .env — a Vite dev server outliving the switch back to
# built-assets mode being the one that matters. The only documented answer used
# to be ./reset.sh, which deletes the database to stop a container.
#
# Every command here names all profiles, because a service in an inactive
# profile cannot be addressed otherwise. `rm -sf` stops and removes the
# container; named volumes (Redis) are untouched.
DISABLED_SERVICES=""
case ",${COMPOSE_PROFILES}," in *,dev,*) ;; *) DISABLED_SERVICES="$DISABLED_SERVICES vite" ;; esac
case ",${COMPOSE_PROFILES}," in *,redis,*) ;; *) DISABLED_SERVICES="$DISABLED_SERVICES redis" ;; esac
case ",${COMPOSE_PROFILES}," in *,cron,*) ;; *) DISABLED_SERVICES="$DISABLED_SERVICES cron" ;; esac
case ",${COMPOSE_PROFILES}," in *,tools,*) ;; *) DISABLED_SERVICES="$DISABLED_SERVICES adminer mailpit" ;; esac
case ",${COMPOSE_PROFILES}," in *,octane,*) ;; *) DISABLED_SERVICES="$DISABLED_SERVICES octane" ;; esac
for disabled_service in $DISABLED_SERVICES; do
    if [ -n "$(COMPOSE_PROFILES=cron,dev,octane,redis,tools docker compose ps -aq "$disabled_service" 2>/dev/null)" ]; then
        echo "  Removing the $disabled_service container (turned off in .env)..."
        COMPOSE_PROFILES=cron,dev,octane,redis,tools docker compose rm -sf "$disabled_service" >/dev/null 2>&1 || true
    fi
done

# Wait for containers to start
echo "  Waiting for containers to start..."
sleep 5

# -------------------------------------------------
# 5. Install Laravel dependencies
# -------------------------------------------------
# composer/npm install are the only things setup.sh has to do before
# the wizard runs — everything else (.env, key:generate, migrate,
# storage:link, cache:clear, dls:tailwind:regenerate-plugin-sources)
# is handled by core's CheckInstallationReady middleware and
# InstallConfirmController during the wizard flow.
echo ""
echo "[5/6] Installing Laravel dependencies..."

# Core's release ZIP carries a vendor built with --no-dev, and a core update
# from the admin panel swaps vendor/ for it. Installing require-dev here made
# the first update silently delete PHPUnit, Pint, Faker and the rest, and a
# rollback did not bring them back (#109). So install what a release carries,
# and keep require-dev only for a stack that is development-shaped: the Vite
# dev server, or the octane runtime, which needs laravel/octane from core's
# require-dev to start at all.
COMPOSER_DEV_REASON=""
if [ "$VITE_VAL" = "true" ] || [ "$VITE_VAL" = "1" ]; then
    COMPOSER_DEV_REASON="VITE=true"
fi
if [ "$RUNTIME_VAL" = "octane" ]; then
    COMPOSER_DEV_REASON="${COMPOSER_DEV_REASON:+$COMPOSER_DEV_REASON, }DIXLASE_RUNTIME=octane"
fi
# Empty or "--no-dev", left unquoted below on purpose so empty adds nothing.
if [ -n "$COMPOSER_DEV_REASON" ]; then
    COMPOSER_NO_DEV=""
    echo "  Running composer install, development packages included ($COMPOSER_DEV_REASON)..."
else
    COMPOSER_NO_DEV="--no-dev"
    echo "  Running composer install without development packages, as a release ships..."
fi

# Reinstall because vendor/node_modules are missing on the host due to the volume mount
docker compose exec -T dixlase.test composer install $COMPOSER_NO_DEV --no-interaction

# Dump the autoload again. composer.local.json — which is what registers the
# PSR-4 roots of the bundled theme and of every installed plugin — is generated,
# so a release ZIP does not carry it: the install above dumps the autoload with
# nothing to merge, and core's post-autoload-dump script writes the file only
# afterwards. Without this second dump the site boots unable to load the theme's
# ServiceProvider, and the front page 500s on the theme's own helper.
#
# Core tries to repair this itself after the wizard installs the theme, but that
# call runs `PHP_BINARY composer …`, and under php-fpm PHP_BINARY is php-fpm:
# it prints its usage, exits 64, and the failure is only a warning in the log.
# Until that is fixed in core, this one line is what keeps a ZIP install working
# (it is a no-op when the maps are already correct).
echo "  Refreshing the composer autoload (picks up composer.local.json)..."
docker compose exec -T dixlase.test composer dump-autoload --optimize $COMPOSER_NO_DEV --no-interaction
echo "  Running npm install..."
docker compose exec -T dixlase.test npm install

# Held back in step [4/6] until node_modules was complete.
if [ "$VITE_ENABLED" = true ]; then
    echo "  Starting the Vite dev server..."
    docker compose up -d vite
fi

# The bundled theme is published two ways, and which one is on disk decides
# what this script does with it. From theme v0.5.3 on, the release carries its
# built resources/assets/ and the theme's signature covers those files, so
# building them here would rewrite signed files and the site would report the
# theme as signature_invalid. Core's dls:theme:build has no "skip when already
# built" mode: it always runs npm and Vite (#84).
#
# The signature's own file list is what tells the two apart. A theme that was
# built on the site has resources/assets/manifest.json as well, but its
# theme.json does not name it, because naming it would need a new signature.
THEME_SHIPS_ASSETS=false
if [ -f html/themes/DixlaseOnePage/resources/assets/manifest.json ] &&
    grep -q '"resources/assets/manifest.json"' html/themes/DixlaseOnePage/theme.json 2>/dev/null; then
    THEME_SHIPS_ASSETS=true
fi

# Seed the Tailwind plugin-sources stub the theme build @imports.
# Core's dls:tailwind:regenerate-plugin-sources normally writes it.
# On a fresh clone neither has happened yet, so seed an empty stub
# in the exact format core emits when no plugin contributes sources
# — the wizard / lifecycle commands overwrite it later with the
# real aggregator output. Keep PLUGIN_SOURCES in sync with core's
# PluginSourceAggregator::OUTPUT_PATH.
#
# This runs after composer install, which is what places the theme, and
# writes through the container: the running containers already own
# resources/src/common/css as www-data, so a host-side write there fails
# with "Permission denied" on hosts that do not virtualize bind-mount
# ownership (Linux).
#
# Only the build needs it, so a theme that ships its own build gets no stub.
if [ -f html/themes/DixlaseOnePage/package.json ] && [ "$THEME_SHIPS_ASSETS" = false ]; then
    PLUGIN_SOURCES=html/resources/src/common/css/dixlase-tailwind-plugin-sources.css
    if [ ! -f "$PLUGIN_SOURCES" ]; then
        IN_CONTAINER="${PLUGIN_SOURCES#html/}"
        docker compose exec -T dixlase.test sh -c \
            "mkdir -p \"\$(dirname '$IN_CONTAINER')\" && cat > '$IN_CONTAINER' && chown www-data:www-data '$IN_CONTAINER'" <<'EOF'
/*
 * AUTO-GENERATED placeholder seeded by dixlase-docker-installer.
 * The Dixlase install wizard and plugin lifecycle commands overwrite
 * this file via php artisan dls:tailwind:regenerate-plugin-sources.
 */

/* No enabled plugin currently declares Tailwind content sources. */
EOF
        echo "  Seeded $PLUGIN_SOURCES placeholder for theme build."
    fi
fi

# -------------------------------------------------
# 6. Build assets (production mode only)
# -------------------------------------------------
# Read the actual ports from .env and build the CMS URL. Omit the port
# when it is the standard 80 / 443 for the chosen scheme.
APP_PORT_VAL=$(grep '^APP_PORT=' .env | cut -d'=' -f2)
APP_SSL_PORT_VAL=$(grep '^APP_SSL_PORT=' .env | cut -d'=' -f2)
FORWARD_ADMINER_PORT_VAL=$(grep '^FORWARD_ADMINER_PORT=' .env | cut -d'=' -f2)
FORWARD_MAILPIT_PORT_VAL=$(grep '^FORWARD_MAILPIT_PORT=' .env | cut -d'=' -f2)
FORWARD_OCTANE_PORT_VAL=$(grep '^FORWARD_OCTANE_PORT=' .env | cut -d'=' -f2)

if [ "$NGINX_VARIANT" = "https" ]; then
    [ "$APP_SSL_PORT_VAL" = "443" ] && APP_URL="https://localhost" || APP_URL="https://localhost:$APP_SSL_PORT_VAL"
else
    [ "$APP_PORT_VAL" = "80" ] && APP_URL="http://localhost" || APP_URL="http://localhost:$APP_PORT_VAL"
fi

echo ""
if [ "$DEV_MODE" = true ]; then
    echo "[6/6] Development mode: Vite dev server is running in the vite container..."
    echo "      Build skipped (hot-reload enabled)."
else
    echo "[6/6] Building frontend assets..."
    # Remove the hot file so the built assets are used
    docker compose exec -T dixlase.test rm -f public/hot
    docker compose exec -T dixlase.test npm run build

    # A theme that ships its own build only has to be published: the symlink
    # command points public/assets/themes/<name> at the theme's
    # resources/assets/, which is what every /assets/themes/<name>/... request
    # is served from. It is idempotent, and it exists in every core release
    # this installer can set up.
    #
    # A theme that ships sources only is built via core's dls:theme:build
    # artisan: it runs npm install + npm run build inside themes/<name>/ and
    # creates the same symlink. The theme's tailwind.css @imports
    # resources/src/common/css/dixlase-tailwind-plugin-sources.css, which
    # core's dls:tailwind:regenerate-plugin-sources rewrites every time
    # plugins change (and the install wizard calls it after migrate). The stub
    # it needs on a fresh clone was seeded in step [5/6].
    if [ "$THEME_SHIPS_ASSETS" = true ]; then
        echo "  Publishing the theme's own build (themes/DixlaseOnePage)..."
        docker compose exec -T dixlase.test php artisan dls:theme:symlink create DixlaseOnePage
    elif [ -f html/themes/DixlaseOnePage/package.json ]; then
        echo "  Building theme assets (themes/DixlaseOnePage)..."
        docker compose exec -T dixlase.test php artisan dls:theme:build DixlaseOnePage
    fi
fi

# Hand the whole html/ tree to www-data (the container app user). The clone
# (host user) and the root-run `docker compose exec` build steps above leave
# files owned by the host user and root; on Linux (no Docker Desktop UID
# virtualization) the www-data php-fpm workers then cannot write .env,
# public/ (storage:link + theme asset symlinks) or storage/logs, so the
# install wizard fails its permission checks and 500s. Chown once here, after
# every file-creating step, so a fresh install works out of the box (no-op on
# macOS). Best-effort so one odd file cannot abort the install.
# The install wizard writes APP_URL into html/.env from the URL the operator
# used, so flipping HTTPS afterwards leaves it on the other scheme and port.
# Laravel then builds asset URLs like https://localhost:40080 — the TLS scheme
# with the plain-HTTP port — and every stylesheet and script fails in the
# browser while the page itself still answers 200. Say so instead; the value is
# not ours to overwrite, because a site behind a reverse proxy legitimately
# names an external URL here.
if [ -f "html/.env" ]; then
    APP_URL_IN_HTML=$(grep '^APP_URL=' html/.env | cut -d'=' -f2- | tr -d '"' | tr -d "'" | tr -d '[:space:]')
    case "$APP_URL_IN_HTML" in
        "") ;;
        http://*) [ "$NGINX_VARIANT" = "https" ] && APP_URL_MISMATCH=yes ;;
        https://*) [ "$NGINX_VARIANT" = "http" ] && APP_URL_MISMATCH=yes ;;
    esac
    if [ "${APP_URL_MISMATCH:-no}" = "yes" ]; then
        echo ""
        echo "  --- APP_URL in html/.env does not match the mode you just selected ---"
        echo "    html/.env has: $APP_URL_IN_HTML"
        echo "    this stack now serves: $APP_URL"
        echo "    Laravel builds asset URLs from APP_URL, so pages will load but"
        echo "    their CSS and JS will not. Set APP_URL in html/.env to the line"
        echo "    above (and FORCE_SSL=true when serving over TLS), then run:"
        echo "      docker compose exec -u www-data dixlase.test php artisan config:clear"
        echo "    Leave it as it is if a reverse proxy in front owns that URL."
        echo "  ----------------------------------------------------------------"
    fi
fi

echo ""
echo "  Setting html/ ownership to www-data (container app user)..."
# .git is excluded on purpose: update.sh runs git fetch / checkout / pull
# in html/ as the host user, and git has to write objects and refs under
# .git. update.sh passes its own safe.directory exception so git tolerates
# the www-data-owned worktree root.
docker compose exec -T dixlase.test \
    sh -c 'find /var/www/html -name .git -prune -o -exec chown -h www-data:www-data {} +' || true

# Held back in step [4/6] (#114): the site answers only from here on, once
# the assets are built and html/ belongs to www-data. Starting web after the
# build also does what the restart that used to stand here was for: Docker
# Desktop bind mounts on macOS can hide files that appeared after a container
# started, and this container starts after all of them.
echo ""
echo "  Starting the web server..."
docker compose up -d web

# Held back in step [4/6] and started here, last of all, because a worker
# can only boot an application that is ready to be booted. On a fresh
# install html/.env does not exist yet: the install wizard writes it on its
# first request, which happens in a browser after this script ends. Started
# before that, the worker script fails, FrankenPHP retries it about a dozen
# times and then exits ("worker public/frankenphp-worker.php has not
# reached frankenphp_handle_request()"), and setup.sh reported success over
# a container that was already dead (#98).
#
# html/.env is what decides it, not the ownership of html/ and not the
# composer install: with that file in place and no request ever made
# through php-fpm, the same worker boots in about two seconds and answers.
# So a fresh install does not start it, and says what to run once the
# wizard has been through.
#
# The guard inside the service's command stays for the case this cannot
# see: an html/ placed from a core that does not carry laravel/octane.
OCTANE_STARTED=false
if [ "$OCTANE_ENABLED" = true ] && [ -f html/.env ]; then
    echo ""
    echo "  Starting the FrankenPHP worker..."
    docker compose up -d octane
    OCTANE_STARTED=true
    # The worker is not listening the moment `up -d` returns, and Octane's
    # "Server running" line is not the signal either: it is printed before
    # FrankenPHP loads its config, and a run that then failed to bring its
    # workers up printed it just the same. So probe the port, from the app
    # container over the compose network, and bound the wait so a worker
    # that cannot boot at all does not hold this script.
    OCTANE_WAIT=0
    while [ "$OCTANE_WAIT" -lt 40 ]; do
        if docker compose exec -T dixlase.test \
            php -r 'exit(@fsockopen("octane", 8000, $e, $s, 2) ? 0 : 1);' >/dev/null 2>&1; then
            break
        fi
        OCTANE_WAIT=$((OCTANE_WAIT + 1))
        sleep 1
    done
    if [ "$OCTANE_WAIT" -ge 40 ]; then
        echo "  The worker has not reported itself ready. Read its log with:"
        echo "    COMPOSE_PROFILES=octane docker compose logs octane"
    fi
fi

# -------------------------------------------------
# Done
# -------------------------------------------------
# APP_URL / port values were already computed at the top of step [6/6];
# reuse them here for the final summary.

echo ""
echo "========================================"
echo "  Setup complete!"
echo "========================================"
echo ""
# Name the core release that just landed next to the installer's own
# version, so a report right after a first install can give both. Read from
# the host file rather than through the container, so the summary still
# prints when a container is not running.
CORE_VERSION=$( (tr -d '\r\n' < "$SCRIPT_DIR/html/VERSION") 2>/dev/null || true )
INSTALLER_VERSION=$( (tr -d '\r\n' < "$SCRIPT_DIR/VERSION") 2>/dev/null || true )
echo "  Core version:      ${CORE_VERSION:-unknown}"
echo "  Installer version: ${INSTALLER_VERSION:-unknown}"
echo ""
echo "  Access URLs:"
echo "    CMS:        $APP_URL"
echo "    Adminer:    http://localhost:$FORWARD_ADMINER_PORT_VAL"
echo "    Mailpit:    http://localhost:$FORWARD_MAILPIT_PORT_VAL"
echo ""
if [ "$OCTANE_STARTED" = true ]; then
    echo "    FrankenPHP: http://localhost:${FORWARD_OCTANE_PORT_VAL:-40090}  (worker mode, development only)"
    echo ""
fi
echo "  Next steps:"
echo "    1. Open $APP_URL in your browser."
echo "    2. The install wizard will appear."
echo "    3. After install, start operations in the admin panel."
# The worker could not be started because the application was not
# installed yet, so the step that starts it belongs in this list rather
# than in a note the reader has already scrolled past.
if [ "$OCTANE_ENABLED" = true ] && [ "$OCTANE_STARTED" = false ]; then
    echo "    4. Then start the FrankenPHP worker, which needs an installed site:"
    echo "         COMPOSE_PROFILES=octane docker compose up -d octane"
fi
echo ""
# A worker boots the application once and keeps it, so an edited PHP file
# reaches the php-fpm port immediately and the worker not at all. ./update.sh
# restarts it for the same reason, once the new release is on disk.
if [ "$OCTANE_STARTED" = true ]; then
    echo "  The FrankenPHP worker holds the application in memory, so an edited PHP"
    echo "  file takes effect there only after a restart:"
    echo "    COMPOSE_PROFILES=octane docker compose restart octane"
    echo ""
fi
echo "  Useful commands:"
echo "    docker compose logs -f                  # View logs"
echo "    docker compose exec dixlase.test bash   # Open a shell in the container"
echo "    ./reset.sh                              # Full reset of the environment"
echo "    ./update.sh                             # Pull latest from GitHub"
echo ""
