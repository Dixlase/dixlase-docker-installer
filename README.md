# Dixlase Docker Installer

Dockerized installer for [Dixlase](https://github.com/Dixlase/dixlase-core).  
One command brings up the full stack (PHP-FPM / Nginx / MariaDB / Redis / Mailpit / Adminer), clones core and the default theme, generates a self-signed TLS cert, and installs PHP / JS dependencies inside the containers.

For Japanese, see [README.ja.md](./README.ja.md).

## Prerequisites

- **Docker Desktop** (macOS / Windows) or **Docker Engine + Docker Compose v2** (Linux)
- **Git**
- **OpenSSL** (used to generate a self-signed certificate for `localhost`)
- **A Bash shell.** `setup.sh` is a POSIX Bash script: macOS and Linux have one already,
  Windows needs WSL2 or Git Bash (see [On Windows](#on-windows)).

## What comes with the stack

The list above is what the host has to provide. The services the site runs against are part of the stack, so these need nothing of your own:

- **A database.** A MySQL-compatible server — MariaDB, pinned to an LTS line — runs in its own container. There is no database server to install, and no connection details to type into the install wizard: they come from the `DB_*` values in `.env`, and the wizard opens with MySQL already chosen because the containers tell the core it was installed with Docker (see [What the containers tell the core](#what-the-containers-tell-the-core)).
- **Somewhere for the mail the site sends.** Mailpit, a development mail catcher, accepts every message and shows it in the browser at `http://localhost:40025` (`FORWARD_MAILPIT_PORT` changes the port). It **delivers nothing**: mail is the one thing this stack does not finish, and a site with real recipients needs a mail server of its own (see [Using this on a server](#using-this-on-a-server)).
- **Cache and sessions.** A Redis container is included. It is off by default and starts when `REDIS=true`.

## Quick Start

```bash
git clone https://github.com/Dixlase/dixlase-docker-installer.git dixlase
cd dixlase
./setup.sh
```

This clones `main`, which is always the newest release of the installer: `main` moves only when a release is tagged, and development happens on `next`. To pin a fixed release instead, add `--branch` with a version from [Releases](https://github.com/Dixlase/dixlase-docker-installer/releases), e.g. `git clone --branch v0.1.1 …`. The installed version is in `VERSION` and is printed at the end of `setup.sh` and `update.sh`; what changed in each version, and what to do after updating, is in [CHANGELOG.md](./CHANGELOG.md).

**`setup.sh` installs core's newest release.** It reads the newest `vX.Y.Z` tag straight from
the core repository and clones that, so a fresh install is a version someone chose to release
rather than whatever `main` happened to hold. An explicit ref always wins: `./setup.sh main`
installs core's development branch (between releases its version carries a `-dev` suffix, for
example `0.1.13-dev`, so the admin panel never shows it as a release), and `./setup.sh v0.1.11`
installs that older release. When no tag can be read — a fork with no releases, or no network —
the run says so and falls back to `main` instead of stopping.

A release install leaves `html/` on a detached `HEAD` at that tag, which is what a tag checkout
is in git. `./update.sh` moves such an install to the next release; see [Updating](#updating).

Prefer a download over `git`? Grab the repository ZIP from GitHub ("Code" -> "Download
ZIP"), unpack it, and run `./setup.sh` in the unpacked directory — the scripts keep their
executable bit, and `.env` is generated from `.env.example` on first run. `setup.sh` still
clones core into `html/`, so `./update.sh` updates core exactly as it does for a cloned
installer. What the unpacked directory cannot do is update the installer itself, because it
has no `.git`. To move to a newer installer, unpack its ZIP over the directory — the archive
carries no `.env`, `html/` or `mysql/`, so the install keeps them — or switch to `git clone`.

The first run takes several minutes (it clones core, installs PHP and JS dependencies and
builds the theme). Wait until `setup.sh` prints the site URL: the site answers before the
assets are built, so opening it earlier shows a Laravel error page.

## On Windows

`setup.sh` is a Bash script, so **PowerShell and CMD cannot run it**. Two ways that work:

- **WSL2 (recommended).** In Docker Desktop, enable *Use the WSL 2 based engine* and turn
  on the integration for your distro under *Resources -> WSL Integration*. Then, inside the
  distro, `sudo apt install -y git openssl`, clone into the Linux home (**not** `/mnt/c`,
  where the bind mount is slow and ownership does not map) and run `./setup.sh`. Open
  `http://localhost:40080` in Windows as usual.
- **Git Bash.** Works, but clone with `--config core.autocrlf=input` if your git predates
  the `.gitattributes` in this repository, and prefix `reset.sh` with `MSYS_NO_PATHCONV=1`
  if a host path is mangled.

After setup completes, open `http://localhost:40080` in your browser.  
The first visit shows the Dixlase install wizard.  
(Set `HTTPS=true` in `.env` and re-run `./setup.sh` to switch to HTTPS with a bundled
self-signed certificate. On a site that was already installed over HTTP, also change
`APP_URL` in `html/.env` to the HTTPS URL and set `FORCE_SSL=true`, then
`docker compose exec -u www-data dixlase.test php artisan config:clear` — Laravel builds asset URLs
from `APP_URL`, so pages would load without their CSS and JS otherwise. `setup.sh` warns
when the two disagree.)

## Default URLs

| Service | URL |
| --- | --- |
| Dixlase | `http://localhost:40080` (`https://localhost:40443` when `HTTPS=true`) |
| Adminer (DB GUI) | `http://localhost:40081` |
| Mailpit (mail catcher) | `http://localhost:40025` |

Mailpit is a development mail catcher: it accepts every mail the site sends and shows it in the browser, and **delivers none of it**. Nothing reaches a real recipient until the site is pointed at a mail server of its own — see [Using this on a server](#using-this-on-a-server).

Only the CMS is published on all interfaces. Adminer, Mailpit, MariaDB and the
Vite dev server are bound to `127.0.0.1`, so they answer from this machine only —
neither Adminer nor Mailpit has a password of its own. Adminer and Mailpit are
also behind the `TOOLS` flag in `.env` (on by default); set `TOOLS=false` and
re-run `./setup.sh` to not start them at all.

## Modes

### Built-assets mode (default)

```bash
./setup.sh
```

Builds frontend assets with `npm run build`. The Vite dev server is **not** started.
(This used to be called "production mode", which read as a promise the stack does
not make — see "Using this on a server" below.)

### Development mode (Vite hot-reload)

```bash
./setup.sh --dev
```

Brings up an extra `vite` container under the `dev` Compose profile. Frontend changes are reflected via hot-reload at `http://localhost:40080` (`https://localhost:40443` when `HTTPS=true`).

To switch an existing setup between modes, run `./reset.sh --dev` or `./reset.sh`.

Composer's development packages (`require-dev`: PHPUnit, Pint, Faker and so on) are installed
only in development mode, or when `DIXLASE_RUNTIME=octane`, which needs `laravel/octane` from
them. Otherwise `setup.sh` and `update.sh` install what a core release ships, with `--no-dev`,
so a core update from the admin panel does not change what is in `html/vendor/`. A core update
always leaves `vendor/` without them, whatever the mode; to get them back, run
`docker compose exec -u www-data dixlase.test composer install`.

## Configuration

All host-side ports and DB credentials can be overridden via `.env` (root). Edit it after `setup.sh` has run, then restart with `docker compose up -d`.

```env
HTTPS=false                  # set to true to use TLS with a self-signed cert
VITE=false                   # set to true to start the Vite dev server (= --dev)
REDIS=false                  # set to true to start the Redis container
CRON=true                    # run Laravel's scheduler every minute, once installed
TOOLS=true                   # start Adminer and Mailpit (127.0.0.1 only)
CONTAINER_PREFIX=dixlase     # name containers <prefix>-app, <prefix>-mysql, ...
COMPOSE_PROJECT_NAME=dixlase # group label in Docker Desktop / `docker compose ls`
APP_PORT=40080         # "4" = D = Dixlase, alphabetically the 4th letter
APP_SSL_PORT=40443
FORWARD_DB_PORT=40306
FORWARD_ADMINER_PORT=40081
FORWARD_MAILPIT_PORT=40025
FORWARD_VITE_PORT=40173      # Redis has no host-side port on purpose

APP_BIND_ADDRESS=0.0.0.0     # the site is published on purpose; set it to
                             # 127.0.0.1 for an install nobody else should reach
DB_BIND_ADDRESS=127.0.0.1    # the tools answer from this machine only;
ADMINER_BIND_ADDRESS=127.0.0.1
MAILPIT_BIND_ADDRESS=127.0.0.1
VITE_BIND_ADDRESS=127.0.0.1

DB_DATABASE=dixlase
DB_USERNAME=dixlase
DB_PASSWORD=dixlase
DB_ROOT_PASSWORD=root
```

After flipping `HTTPS`, `VITE`, or `REDIS`, re-run `./setup.sh` so the derived `NGINX_VARIANT` / `COMPOSE_PROFILES` take effect.  
`.env` stays user-owned — those derived values are exported by `setup.sh` and never written back. The same applies after `docker compose down`: prefer `./setup.sh` (idempotent) over raw `docker compose up -d` so profiled services (Vite / Redis) come back up.

### What the containers tell the core

The app and cron containers carry two variables that describe this install to Dixlase itself. They are set in `docker-compose.yml`, not in `.env`, so the install wizard rewriting `html/.env` cannot drop them, and an existing install picks them up on its next `docker compose up -d`:

| Variable | Value | Why |
| --- | --- | --- |
| `DIXLASE_INSTALL_METHOD` | `docker` | The wizard chooses its defaults (a database in another container, Mailpit for mail) and its guidance by install method, rather than working it out by resolving the `mysql` host name. |
| `DIXLASE_MAILPIT_URL` | `http://localhost:${FORWARD_MAILPIT_PORT}` | Only this installer knows the host port Mailpit is published on, so the wizard links to the right one instead of assuming 8025. |

A core release that does not read them ignores them. Neither is needed with `TOOLS=false`, where Mailpit does not run and the link is not offered.

When you enable `REDIS`, also point Laravel's `CACHE_STORE` and `SESSION_DRIVER` at `redis`. The `4xxxx` port namespace ("4" = D = Dixlase, alphabetically the 4th letter) avoids common host-port conflicts; if you prefer `80` / `443`, set `APP_PORT=80` / `APP_SSL_PORT=443` in `.env` before running `setup.sh`.

### Serving the site with FrankenPHP (Laravel Octane)

`DIXLASE_RUNTIME` is `fpm` by default — nginx and php-fpm, exactly as before.
Setting it to `octane` starts a **second** container, running the same `html/`
under Laravel Octane in FrankenPHP worker mode, on `FORWARD_OCTANE_PORT`
(`40090`, loopback only). php-fpm keeps serving `APP_PORT`, so the same site
answers on both runtimes and can be compared request for request.

```
DIXLASE_RUNTIME=octane
```

Then `./setup.sh`. The site stays on <http://localhost:40080>; the worker-mode
copy answers on <http://localhost:40090>. On a site that is already installed,
`setup.sh` starts the worker itself — last of all, and only once it can
actually boot.

What it is worth, measured: of a ~220 ms front page, the whole nginx +
php-fpm + container layer is 4–6 ms, and booting the application's service
providers is 54.3 ms. Worker mode removes that boot from every request after
the first, so the ceiling is about 25% — the remaining ~160 ms is request work
that no runtime changes. FrankenPHP without worker mode would buy nothing at
all.

**This is a development setting.** Worker mode keeps the application in memory
between requests, which is where php-fpm's one guarantee goes: that every
request starts in a fresh process and every bit of state dies with it. State
that survives a request can reach the **next user's** request, and in an admin
panel that is a disclosure bug rather than a slow page. Keep `fpm` on anything
you expose. `OCTANE_MAX_REQUESTS` (250) replaces each worker regularly, which
bounds how long leaked state or a leaking allocation can live, but it does not
make a leak safe.

Three practical notes:

- **On a fresh install, run the install wizard first.** A worker can only boot
  an application that is installed, and `html/.env` — which the wizard writes
  on its own first request, in the browser, after `setup.sh` has ended — is
  what decides that. Started any earlier the worker fails, FrankenPHP retries
  it about a dozen times and gives up, and the container is dead. So
  `setup.sh` does not start it on a fresh install: it says so and prints the
  line to run once the wizard has been through.

  ```
  COMPOSE_PROFILES=octane docker compose up -d octane
  ```

  With `html/.env` in place the worker boots in about two seconds. It really is
  that file: a worker started against it answers without php-fpm ever having
  served a request.
- **An edited PHP file does not take effect until the worker restarts.** That
  is what worker mode means. Restart it after a change, or use the php-fpm port
  while you are editing:

  ```
  COMPOSE_PROFILES=octane docker compose restart octane
  ```

  `./update.sh` does it for you, at the end, once the new core, its
  dependencies and the rebuilt assets are all on disk.
- **It needs a core that ships `laravel/octane`** — Dixlase Core 0.2.10 or
  later. Without it the container stops immediately and says so, rather than
  restarting in a loop.

### Profiling a slow request

`PROFILER` is off by default, and off means the image installs nothing — the
stack behaves exactly as it does without this feature. Turn it on only on a
machine you develop on.

1. Set `PROFILER=true` in `.env` and run `./setup.sh`. The app image is rebuilt
   with the [php-spx](https://github.com/NoiseByNorthwest/php-spx) sampling
   profiler, which adds a few minutes to that one build.
2. `setup.sh` writes a random `PROFILER_KEY` into `.env` when it is empty. Both
   values matter: with `PROFILER=true` but no key, the extension is left
   unloaded rather than reachable.
3. Open `http://localhost:40080/?SPX_KEY=<your key>&SPX_UI_URI=/` (the site's
   own port, from the Default URLs table). Enable profiling in the control panel,
   load the page you want to measure, then open its report from the list.
4. Or profile one request from the command line:
   `curl --cookie "SPX_ENABLED=1; SPX_KEY=<your key>" http://localhost:40080/`

Reports are written inside the app container (`/tmp/spx`), so recreating the
container discards them. To turn the profiler off, set `PROFILER=false` and run
`docker compose up -d`: the entrypoint removes the ini that loads it, no rebuild
needed. The extension itself stays in the image until the next build.

It samples rather than instruments, which is why this is php-spx and not Xdebug:
Xdebug's profiler times every function call and inflates the numbers you are
trying to read.

**The key is the only thing guarding it.** Every request reaches PHP from the web
container, so PHP sees nginx's address and not the visitor's, which makes an
address whitelist useless here — the stack sets it to `*` and relies on the key.
The profiler answers on the site's own port, which is published on all
interfaces.

## Using this on a server

The defaults are built for a local trial: the database password is `dixlase`, the
MariaDB root password is `root`, and the tools that accept them have no password
of their own. That is fine while everything but the site listens on `127.0.0.1`,
and an open door as soon as it does not. Before you expose this host:

- **Change `DB_PASSWORD` and `DB_ROOT_PASSWORD` in `.env`.** MariaDB reads them
  only when its data directory is created, so do it before the first
  `./setup.sh`, or change them inside MariaDB afterwards (or start over with
  `./reset.sh`, which deletes the database).
- **Leave every tool's `*_BIND_ADDRESS` at `127.0.0.1`.** `setup.sh` warns when a
  default password is still in place and something is bound wider than
  loopback. Reach the tools through an SSH tunnel instead:
  `ssh -L 40081:127.0.0.1:40081 you@host`.
- **If the install is not meant to be public, set `APP_BIND_ADDRESS=127.0.0.1`.**
  It defaults to `0.0.0.0` because serving the site is the point, so a staging
  copy or a test rig on a VPS is published unless you say otherwise. A host
  firewall is not enough: `ufw` does not stop a port Docker published.
- **Do not run `--dev` (`VITE=true`) on a reachable host.** The Vite dev server
  can read files under `html/` through its `/@fs/` paths.
- **Consider `TOOLS=false`** so Adminer and Mailpit are not started at all.
- **Point mail at a real destination if the site has to send any.** Mailpit
  delivers nothing, and `TOOLS=false` does not start it at all, so set the
  `MAIL_*` values in `html/.env` — or the mail settings in the admin panel — to
  an SMTP server or a mail service. Core supports SMTP and Sendmail as well as
  services such as Mailgun, Amazon SES and Postmark.
- **Leave `DIXLASE_RUNTIME` at `fpm`.** Worker mode is for measuring, not for
  serving: it keeps the application resident between requests, so state that
  one request leaves behind can reach the next user's.
- **Leave `PROFILER` at `false`.** It builds a profiler into the app image and
  serves it on the site's own port to anyone holding the key, and what it serves
  is the structure and timing of your code. It is a development tool.
- The host's SSH keys are **not** mounted into the container. If you deploy from
  inside it, opt in through `docker-compose.deploy.yml` — anything running in the
  container can read those keys, install scripts included.

`SECURITY.md` has the full list of what this stack does and does not protect.

### Repository URL override

Set these to install from a fork or mirror:

```bash
export DIXLASE_REPO_URL=https://github.com/your-org/dixlase-core.git
./setup.sh
```

The bundled theme is not cloned by this installer — core pulls it in as a Composer
dependency — so a fork of the theme is selected in that fork of core, not here.

## Localization

Installer comments and messages default to English. Switch them with the bundled converter:

```bash
./convert-comments.sh ja              # all files: English -> Japanese
./convert-comments.sh ja setup.sh     # one file
./convert-comments.sh ja --reverse    # all files: Japanese -> English (revert)
```

Translation dictionaries live at `lang/<locale>/<source-path>.tsv` (tab-separated `<english-text>\t<locale-text>` pairs).  
See [CLAUDE.md](./CLAUDE.md) for the format and how to add a new locale.

## Useful commands

```bash
docker compose logs -f                  # tail all container logs
docker compose exec -u www-data dixlase.test bash   # open a shell as the site's user
./update.sh                             # update the core checkout and refresh the stack
./reset.sh                              # destroy DB / source / volumes and re-run setup
```

Run `artisan` and `composer` in the app container as `www-data`, as every command in this
README does. The container's default user is root, while php-fpm, the scheduler and an update
started from the admin panel all run as `www-data`: a root run leaves root-owned files behind
(the day's log files, caches, an updated core), and the next `www-data` process that has to write
them fails — a core update from the admin panel among them. Docker Desktop on macOS does not
enforce ownership on the bind mount, so this shows only on Linux. Keep a root shell
(`docker compose exec dixlase.test bash`) for work on the container itself, not on the site.

## Updating

```bash
./update.sh                 # move html/ to core's newest release, then refresh the stack
./update.sh <ref>           # the same, against a branch or an older release tag
./update.sh --dev           # skip the asset build (the Vite dev server serves them)
./update.sh --rebuild       # build the images again first, taking the current php:8.3-fpm
```

`update.sh` advances the **git checkout** in `html/`. An install made from a release tag moves
to core's newest release; one that tracks a branch is fast-forwarded along it, `main` unless an
argument names another. It then re-runs
`composer install` (every package core requires is public, so no credential takes part),
realigns the migration bookkeeping with
`dls:migration:resync` (required while core still renumbers its baseline migrations),
runs the migrations, rebuilds the frontend assets and reconciles the core version ledger.
It never guesses: a worktree with local changes to tracked files, or a branch history that no
longer fast-forwards, stops the run and names the command that resolves it.

`update.sh` takes no backup, holds no maintenance window and cannot roll back. A site with
data worth keeping should update with `php artisan dls:core:update` instead, which does all
three.

```bash
./reset.sh                  # destroy DB / source / volumes, then re-run setup
./reset.sh --dev            # the same, re-setup in development mode
./reset.sh --images         # also remove the images built for this stack
./reset.sh -y               # skip the confirmation prompt
```

`reset.sh` keeps `.env` and `certs/`; everything it deletes is listed before it asks.

### Moving the install to a newer PHP

`update.sh` works inside the containers that are already running, so on its own it never
changes PHP. The image is built from the floating `php:8.3-fpm` tag once, when the install is
made, and an install keeps that PHP however often the script runs afterwards: a PHP security
release does not reach the site by itself.

```bash
./update.sh --rebuild              # build the images again from the current php:8.3-fpm
./update.sh --rebuild --no-cache   # the same, rebuilding every layer instead of reusing the cache
```

`--rebuild` pulls the base image, builds the app image — and `cron`'s, which runs PHP of its
own — again, replaces those containers with the result and restarts `web`, so nginx reaches
the new app container at once rather than answering `502` until its resolver cache expires.
Nothing outside the images is touched: `html/`, `mysql/`, `.env` and `certs/` are bind mounts,
and the database container is left alone.

Run it when PHP publishes a security release. Once the base image moves, every layer below it
is rebuilt anyway — the Debian packages and the PHP extensions included — so `--no-cache` is
for rebuilding them when it has **not** moved. Every `update.sh` run prints the PHP the site
is on at the end, so a run without `--rebuild` still says what is there.

The octane profile's image is the exception: `Dockerfile.frankenphp` pins a FrankenPHP
release, so `--rebuild` rebuilds it from the same PHP. That pin moves in a release of this
installer; update the installer first, then run `--rebuild`.

### Moving the database to a newer MariaDB

The database image is pinned to a MariaDB LTS line, `mariadb:12.3` by default. Patch releases
inside that line still arrive when the image is pulled, and the line is never crossed by a
pull — which matters because MariaDB upgrades the data directory in place when it starts, and
no older server will open it afterwards. Set `DB_IMAGE` in `.env` to pin a single version, or
to stay on the line an existing database is already on:

```bash
DB_IMAGE=mariadb:12.3.3   # pin one server version
DB_IMAGE=mariadb:12.2     # stay on an older line
```

`mysql/mariadb_upgrade_info` names the server that last upgraded the data directory, and
`setup.sh` stops rather than start a different line against it. To move the database on
purpose: shut the stack down cleanly (`docker compose down`), take a dump with the line it is
on now, set `DB_IMAGE` to the line you want, and start it again. The move cannot be undone,
which is what the dump is for.

## Troubleshooting

### Windows: a container exits at once, or the entrypoint is reported missing

Symptom: `exec /usr/local/bin/app-entrypoint.sh: no such file or directory` — even though the
file is plainly there.

Cause: the repository was checked out with CRLF line endings. The scripts run inside Linux
containers, where a trailing `\r` breaks the `#!/bin/bash` shebang, so the kernel reports the
interpreter as missing. The `.gitattributes` in this repository keeps new clones on LF, but a
clone made before it, or an archive unpacked by a tool that converts newlines, still carries
CRLF.

Fix:

```bash
file entrypoint.sh app-entrypoint.sh      # "with CRLF line terminators" confirms it
git clone --config core.autocrlf=input https://github.com/Dixlase/dixlase-docker-installer.git dixlase
```

For an existing clone, `git config core.autocrlf input` and then check the files out again
(`git rm --cached -r . && git reset --hard`). Inside WSL2 this does not happen, because git
there does not convert line endings.

### Wizard does not start; front page shows `No hint path defined for [themes]`

Cause: `html/` was wiped but the **MariaDB data (`mysql/` directory or named volume) was kept**. Core's `CheckInstallationReady` middleware sees the leftover migrations, decides the install is complete, and **self-heals `.env` by setting `INSTALLED=true`** — which skips the wizard. The warning is logged to `storage/logs/laravel.log`:

```
CheckInstallationReady: database shows an installed application
but the INSTALLED env flag was false. .env has been auto-restored
to INSTALLED=true...
```

Fix: wipe DB and `html/` together with `./reset.sh` (drops containers, named volumes, `html/`, and `mysql/`, then re-runs setup). After that, opening `/` redirects to `/install` and the wizard runs against an empty DB.

### File integrity reports a warning right after a core update

Symptom: after updating the core, Security -> File integrity reports a warning and lists the
files the new release changed. The update log carries this line:

```
WARNING: core files did not match the integrity baseline before this operation,
so the baseline was left unchanged.
```

Cause: the updater refreshes the baseline only when the tree matched it **beforehand** — a
deliberate guard, so a tampered tree is never blessed as the new baseline. Up to core v0.1.1 the
baseline included a generated file, `resources/src/common/css/dixlase-tailwind-plugin-sources.css`,
which is rewritten as soon as a plugin is enabled. That single difference blocked the refresh, and
once the baseline is stale every file the release changed is reported as modified. Core v0.1.2
leaves that generated file out of the comparison.

Fix: check that the listed files are the ones the release changed, then regenerate the baseline
once — in the admin screen (Security -> File integrity) or on the command line:

```bash
docker compose exec -u www-data dixlase.test php artisan dls:integrity:generate-baseline --force --reason="Refresh after the core update"
```

On core v0.2.17 and earlier, leave out `--reason`: those versions take `--force` alone and do
not know the option. From v0.2.18 the reason is required and is recorded in the audit log.

A site updated to v0.1.2 needs this **once**; later updates refresh the baseline on their own. A
site that skips it keeps reporting the warning after every update, because the stale baseline keeps
failing the pre-update comparison.

## License

This installer (Dockerfiles, shell scripts, configuration templates) is released under the [MIT License](./LICENSE) so it can be freely forked, modified, and adapted.

The Dixlase application itself is licensed separately under AGPL v3 — see [Dixlase Core](https://github.com/Dixlase/dixlase-core).
