# Changelog

All notable changes to the Dixlase Docker installer are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the installer follows Semantic Versioning. Its version is independent of Dixlase core: the installer clones whichever core release it is pointed at.

A release is cut when behaviour on your machine changes (`setup.sh`, `update.sh`, `reset.sh`, `docker-compose.yml`, nginx, Dockerfile). Changes to documentation or CI alone wait for the next release. Each release lists what to do after updating under **Upgrade notes**.

To update the installer itself, run `git pull` in its directory, then follow the upgrade notes of every release you skipped. `./update.sh` updates Dixlase core in `html/`, not the installer.

## [0.1.18] — 2026-12-21

### Added

- `APP_BIND_ADDRESS` selects which host interface the site is published on. Every other published port of the stack already had a variable — `DB_BIND_ADDRESS`, `ADMINER_BIND_ADDRESS`, `MAILPIT_BIND_ADDRESS`, `VITE_BIND_ADDRESS`, `OCTANE_BIND_ADDRESS` — and the site, which `docker-compose.yml` published with no bind address at all, did not. **The default is `0.0.0.0` and nothing moves for an install that does not set it**, including an `.env` written before the key existed: serving the site is the point of the stack. What the key adds is a supported way for an install that is deliberately not public — a staging copy, a measurement rig, a bug reproduction — to say so, instead of editing a tracked file that then conflicts with every `git pull` of the installer. SECURITY and the READMEs carry the variable, the SSH-tunnel pattern they already recommend for Adminer, and the note that a host firewall is not a substitute: `ufw` does not stop a port Docker published, so a host set to deny every incoming connection but SSH still serves the site on `APP_PORT` (#120).

### Changed (docs)

- Every `artisan` and `composer` command the READMEs and the scripts' own messages give the operator runs as `www-data` (`docker compose exec -u www-data dixlase.test …`). The container's default user is root, while php-fpm, the scheduler and a core update started from the admin panel all run as `www-data`: a root run leaves root-owned files behind — the day's log file, caches, an updated core — and the next `www-data` process that has to write them fails. Docker Desktop on macOS does not enforce ownership on the bind mount, so this showed only on Linux. The shell command keeps a `www-data` form for work on the site, and the READMEs say to keep a root shell for work on the container itself. The scripts' own `exec` calls are unchanged, because `setup.sh` and `update.sh` hand `html/` back to `www-data` at the end of every run (#118).

### Changed (CI)

- The lint job asserts that `APP_BIND_ADDRESS` selects the site's binding in all three cases: the shipped `.env.example` publishes it on `0.0.0.0`, `127.0.0.1` keeps it off every other interface, and an `.env` with no `APP_BIND_ADDRESS` at all behaves exactly as it did before the key existed. The third is the compatibility guarantee, and the one that would otherwise break silently (#120).
- The lint job fails on an `artisan` or `composer` command given to an operator without `-u www-data`, in the Markdown files and in the scripts' `echo` lines. The CHANGELOGs are excluded, because they record what was said at the time (#118).

### Upgrade notes

**Nothing to do.** `APP_BIND_ADDRESS` defaults to `0.0.0.0`, which is what `docker-compose.yml` did before it existed, so an `.env` carried over from 0.1.17 serves the site exactly as it did. Add `APP_BIND_ADDRESS=127.0.0.1` to `.env` and re-run `./setup.sh` only if this install is deliberately not public, and reach the site through a tunnel afterwards (`ssh -L 8080:127.0.0.1:40080 you@host`).

**If you keep your own notes of the commands to run in the container, add `-u www-data` to the `artisan` and `composer` ones.** On Linux a root run leaves files the site's own processes cannot write, and the failure surfaces later — most often as a core update from the admin panel that cannot finish.

## [0.1.17] — 2026-12-21

### Fixed

- `setup.sh` and `update.sh` install core's dependencies with `--no-dev`, the way core's release ZIP is built. A plain `composer install` added `require-dev`, and because a core update from the admin panel swaps `vendor/` for the release's own, the first update silently removed PHPUnit, Pint, Faker and the rest — and a rollback did not bring them back. A development-shaped stack still gets them: Vite mode (`--dev` or `VITE=true`), and `DIXLASE_RUNTIME=octane`, which needs `laravel/octane` from core's `require-dev` to start at all. Each script prints which it chose and why (#112).
- `setup.sh` starts nginx at the end of the run, after the frontend assets are built and `html/` has changed hands, instead of in step [4/6] with everything else. The site used to answer during the minutes before the Vite manifest existed, so anyone who opened it early got Laravel's exception page instead of the install wizard. Holding it back also replaces the restart that used to refresh the bind mount on macOS (#116).
- The `cron` container skips its tick until `html/.env` says `INSTALLED=true`. It ran `schedule:run` every minute from the moment the stack came up, and until the install finished the scheduler had no database, so every tick left an error in the log — first a refused connection, then a missing `dls_cache` table. The file is read on every tick, so the scheduler starts on its own within a minute of the install finishing, with no restart (#111).

### Changed (docs)

- The READMEs say that `./update.sh` updates core on an installation made from the repository ZIP as well. It works on `html/.git`, which `setup.sh` clones however the installer itself was obtained. What a ZIP install cannot do is update the installer, which moves by unpacking a newer ZIP over the directory — it carries no `.env`, `html/` or `mysql/` — or by switching to `git clone` (#113).
- The READMEs say when Composer's development packages are installed, and how to install them again; a core update leaves `vendor/` without them whatever the mode (#112).

### Changed (CI)

- A sixth end-to-end job takes the admin panel's core-update path on Linux, which is the only host that shows whether it works: Docker Desktop on macOS reports every bind-mounted path as `root:root` and runs PHP as root. It installs core's previous release, checks that `html/`, `storage/`, `bootstrap/cache` and `public/` belong to php-fpm's pool user, installs the site with `dls:install`, and updates to the newest release as `www-data`. It asserts that `VERSION` moved, that the integrity baseline is still owned by `www-data`, that `dls:integrity:scan` passes before and after, and that the site still answers (#117).
- The smoke jobs assert that a default install and an update carry no `vendor/phpunit/phpunit`, and that the octane job still carries `laravel/octane`; the anonymous job asserts that nginx started after the Vite manifest was written; the update job asserts that the scheduler has not run before `dls:install` and does run within 150 s after it (#112, #116, #111).

### Upgrade notes

**A default install no longer carries Composer's development packages.** Nothing to do if you only run the site. If you run PHPUnit, Pint or Faker against `html/`, install them again with `docker compose exec dixlase.test composer install`. Note that this is not a change in what survives an update: a core update from the admin panel replaces `vendor/` with the release's own either way, so they always have to be installed again afterwards.

**If you run FrankenPHP worker mode, set `DIXLASE_RUNTIME=octane` in `.env` before running `./setup.sh` or `./update.sh`.** `laravel/octane` lives in core's `require-dev`, so it arrives only when the script can see that the stack is development-shaped. A stack switched to `octane` after an install that ran with `--no-dev` has no worker to start — the octane container says so and exits. Set the key and run `./update.sh` again, and the dependency arrives with it. Worker mode remains development-only.

**Nothing to do for the other two fixes.** The scheduler starts itself within a minute of the install finishing, and nginx now waits for the assets on its own.
## [0.1.16] — 2026-12-18

### Fixed

- The octane profile's image is built on `dunglas/frankenphp:1.14.2-php8.3`, which carries PHP 8.3.38. It was pinned to `1.13.5-php8.3` (PHP 8.3.36), so a stack running the octane profile lacked the fixes of PHP's security releases of 2026-11-19 and 2026-12-17, and `./update.sh --rebuild` could not move it, because the pin is deliberate. A comment above the `FROM` line now says the pin moves after every PHP security release, and the README and SECURITY files say the octane image is the one a rebuild does not move. The default php-fpm stack is unaffected: it is built from `php:8.3-fpm`, which a rebuild moves (#106).

### Changed (docs)

- The SECURITY files name the database image the compose file actually uses, `mariadb:12.3` (chosen by `DB_IMAGE`), instead of `mariadb:latest`, and say that a rebuild takes the newest patch release of each image's line (#100).
- The troubleshooting command that replaces the integrity baseline passes `--reason` as well as `--force`, which core v0.2.18 and later require; core v0.2.17 and earlier take `--force` alone (#102).

### Changed (CI)

- A fifth end-to-end job installs from GitHub's ZIP of the commit under test, the way a user who downloads the repository does: it checks that the tree has no `.git` and no `.env`, that every script is executable and no file has CRLF line endings, then runs `./setup.sh` with no credentials and probes the site (#104).

### Upgrade notes

**Nothing to do for the default php-fpm stack** beyond what every PHP security release asks: `./update.sh --rebuild` builds the app and `cron` images again from the current `php:8.3-fpm`, which carries PHP 8.3.38 since 2026-12-17.

**If you run the octane profile**, `git pull` the installer first, then run `./update.sh --rebuild`; it rebuilds the octane image from the new pin. `./update.sh` prints the PHP the site is on at the end.

## [0.1.15] — 2026-11-09

### Added

- The stack can serve the site with FrankenPHP worker mode, as an opt-in development setting. `DIXLASE_RUNTIME` is `fpm` by default — nginx and php-fpm, exactly as before — and `octane` starts a **second** container that runs the same `html/` under Laravel Octane in FrankenPHP worker mode, on `FORWARD_OCTANE_PORT` (`40090`, loopback only). php-fpm keeps serving `APP_PORT`, so the same site answers on both runtimes and can be compared request for request. What it is worth, measured: of a ~220 ms front page, the whole nginx + php-fpm + container layer is 4–6 ms and booting the application's service providers is 54.3 ms. Worker mode removes that boot from every request after the first, so the ceiling is about 25% — the remaining ~160 ms is request work that no runtime changes. **This is a development setting, and this release is not the one that makes it a production runtime.** A worker keeps the application in memory between requests, which is where php-fpm's one guarantee goes: that every request starts in a fresh process and every bit of state dies with it. State that survives a request can reach the **next user's** request, and in an admin panel that is a disclosure bug rather than a slow page. `OCTANE_MAX_REQUESTS` (250) replaces each worker regularly, which bounds how long leaked state can live but does not make a leak safe. It also needs a core that ships `laravel/octane` — Dixlase Core 0.2.10 or later — and that core carries it as a **development** dependency, so it is present at all only because this installer's `composer install` does not pass `--no-dev`. Keep `fpm` on anything you expose; both READMEs and both SECURITY files say so and why (#97, #99).
- A worker is started only when it can boot, which means a fresh install does not start one. `html/.env` is what decides whether the application can be booted, and the install wizard writes that file on its own first request — in a browser, after `setup.sh` has ended. Started any earlier the worker script fails, FrankenPHP retries it about a dozen times and exits, and the container is dead while `setup.sh` reports success over it. So a fresh install starts nothing, advertises no URL it is not serving, and prints the one line to run once the wizard has been through; a site that is already installed gets the worker from `setup.sh` itself, last of all and already answering by the time the script returns — it waits for the worker's port rather than for Octane's `Server running` line, which is printed before FrankenPHP loads its config and appeared on every run that then failed to bring its workers up. `./update.sh` restarts a running worker at the end, once the new core, its dependencies, the rebuilt assets and the cleared caches are all on disk, because a worker holds the release it booted. Switching `DIXLASE_RUNTIME` back to `fpm` removes the worker container rather than leaving it running (#99).
- An opt-in sampling profiler in the app image, for taking a slow request apart. A request that takes ~220 ms cannot be broken down with what the image carried: Xdebug is not installed either. `PROFILER=true` builds the app image with [php-spx](https://github.com/NoiseByNorthwest/php-spx), pinned to 0.4.22; with `PROFILER` unset or `false` the Dockerfile block installs nothing and downloads nothing, so the image is the one an operator built before this existed. A built-in profiler is not a loaded one: the entrypoint writes the ini that loads it only when `PROFILER=true` **and** `PROFILER_KEY` is non-empty, and it removes that ini first, so `PROFILER=false` plus a restart turns the profiler off without a rebuild. `setup.sh` generates the key the first time `PROFILER` is true, the way it already generates the fpm reset token. It samples rather than instruments, which is why this is not Xdebug: Xdebug's profiler times every function call and inflates the very numbers being read. The cron service takes the same build argument so Compose builds one image rather than two, and is deliberately given no `PROFILER` environment, because it serves no requests (#96).

### Changed (docs)

- The SECURITY files no longer describe a BuildKit secret mount that reads `~/.composer/auth.json` during the build. That mechanism was removed in 0.1.2, but the one document a reader trusts most about this repository still described it, and two readings went wrong: an auditor looked for a secret that is not there, and an operator could read that a private dependency needs a Composer token and create an `auth.json` that nothing reads — the very file the current design was changed to stop needing. Nothing replaces the section: the build fetches no private dependency and needs no credentials, so there is no credential handling left to describe (#91).
- The 0.1.11 entry in this file said `html/` is bind-mounted into the running containers "with no opcache in front of it". OPcache is enabled — the base `php:8.3-fpm` image ships it, and php-fpm reports it on with `validate_timestamps` on and `revalidate_freq` 2 — and the installer assumes as much itself, since `setup.sh` generates an FPM reset token so the core can reset OPcache over HTTP. The conclusion that entry drew is unchanged (after the checkout the live site serves the new core), but the mechanism is revalidation every two seconds rather than the absence of a cache, and the reader who wants that detail is the one who cares about the two-second window (#95).

### Changed (CI)

- A fourth end-to-end job covers the octane runtime, which the other three never exercised, because not one of them sets `DIXLASE_RUNTIME`. It selects the runtime before the first container is created, installs the site for real with core's command-line installer, and then asserts the sequence an operator goes through: a fresh install starts no worker and advertises no URL, the line `setup.sh` printed starts one that answers 200, a later `setup.sh` starts it unprompted and has it answering before the script returns, `./update.sh` restarts it, and switching back to `fpm` removes it (#97, #99).

### Upgrade notes

**Nothing to do, and no image rebuild, unless you turn one of the two new features on.** `DIXLASE_RUNTIME` defaults to `fpm` and `PROFILER` to `false`, and an `.env` written before these keys existed behaves exactly as it did: `setup.sh` leaves an existing `.env` as the operator has it, a key that is not there is read as empty, and the scripts and `docker-compose.yml` both fall back to those defaults. `git pull` in the installer directory is enough, and an existing install picks the new compose services up on its next `docker compose up -d` — or `./setup.sh`, which is idempotent.

**Turning either one on does ask for a build.** `PROFILER=true` rebuilds the app image with the profiler, which adds a few minutes to that one build; `DIXLASE_RUNTIME=octane` builds a second image from `Dockerfile.frankenphp`. Both are reversible without a rebuild: `PROFILER=false` plus a restart unloads the profiler, and `DIXLASE_RUNTIME=fpm` with `./setup.sh` removes the worker container.

**Worker mode needs Dixlase Core 0.2.10 or later**, the release that carries `laravel/octane`. With an older core in `html/` the container stops immediately and says so, rather than restarting in a loop. On a fresh install, run the install wizard first and then the line `setup.sh` prints — a worker cannot boot an application that is not installed yet.

**Keep both off on anything you expose.** Worker mode gives up the fresh-process-per-request guarantee, and the profiler is guarded by `PROFILER_KEY` alone, because every request reaches PHP from the web container and an address whitelist therefore decides nothing. The server checklist in both READMEs has an item for each.

## [0.1.14] — 2026-11-06

### Changed (docs)

- README says what comes with the stack, as the counterpart to the prerequisites the host has to provide: a MySQL-compatible database (MariaDB, pinned to an LTS line) that needs no server of your own and no connection details typed into the install wizard — it opens with MySQL already chosen, because the containers name the install method — somewhere for the mail the site sends, and Redis for cache and sessions. Mailpit was listed among the services and given a row in the Default URLs table reading "mail catcher", which reads like an inbox that works out of the box: it accepts every mail the site sends and **delivers none of it**, and the only hint of that was in SECURITY, in the context of exposure rather than delivery. A paragraph under that table says so, the server checklist gained an item next to the `TOOLS=false` recommendation it depends on (point `MAIL_*` in `html/.env`, or the admin panel's mail settings, at an SMTP server or a mail service), and the SECURITY files now say what Mailpit is as well as what it exposes (#88).

### Upgrade notes

Nothing to do. This release changes documentation only: no script, no image and no compose service is different from 0.1.13, so an install needs neither an image rebuild nor a restart. `git pull` in the installer directory brings the new README.

## [0.1.13] — 2026-11-05

### Added

- The app and cron containers tell Dixlase how it was installed. `docker-compose.yml` sets `DIXLASE_INSTALL_METHOD=docker`, which the setup wizard reads to choose its defaults — a database in another container rather than a SQLite file, Mailpit rather than an empty mail host — and its guidance. It used to work that out by resolving the service host name `mysql`, which misfires on a host that resolves that name for something else. The same services carry `DIXLASE_MAILPIT_URL`, built from the port this installer publishes Mailpit on (`http://localhost:${FORWARD_MAILPIT_PORT:-8025}`): only the installer knows that port, so without it the wizard links to the current host on 8025 and is wrong wherever the port was changed. Real environment variables are used rather than lines in `html/.env`, because the wizard rewrites that file, and a core release that does not read them ignores them. The cron container carries them too: both containers run artisan against the same `html/`, `bootstrap/cache` included, so a config cache written by one must not be one the other disagrees with (#85).

### Changed (CI)

- The anonymous setup job asserts, through PHP in both containers, that the install method reads `docker` and that the Mailpit URL names the port `.env` publishes. Through PHP rather than the rendered compose file: the variables reach the fpm workers only because the image ships `clear_env=no` (#85).

### Changed (docs)

- README and README.ja describe both variables under Configuration: what they are set to, where they are set, and why (#85).

### Upgrade notes

**An existing install picks both variables up on its next `docker compose up -d`** — or `./setup.sh`, which is idempotent. Nothing else is needed, and this release does not ask for an image rebuild.

They matter from core 0.2.6 on, which is the release that reads them. An older core ignores them.

## [0.1.12] — 2026-11-05

### Fixed

- `setup.sh` and `update.sh` publish the bundled theme's own build instead of building it again. Both always ran `dls:theme:build` on the theme in production mode. From theme v0.5.3 on, the release carries its built `resources/assets/` and the theme's signature covers those files, so building them again rewrites signed files and the site can report the theme as `signature_invalid`; core's `dls:theme:build` has no "skip when already built" mode and always runs npm and Vite. Both scripts now decide per theme: a theme whose signature covers those files is only published — `dls:theme:symlink create` points `public/assets/themes/<name>` at the theme's `resources/assets/`, which is what every `/assets/themes/<name>/…` request is served from, and it exists in every core release this installer can set up — while a theme that ships sources only is built exactly as before. What tells the two apart is the signed file list in `theme.json`, not the presence of the built manifest: a theme that was built on the site has `resources/assets/manifest.json` too, so keying off that file alone would stop building a source-only theme after its first build. The Tailwind plugin-sources stub exists for the build, so a theme that ships its own build gets none (#84).

### Changed (CI)

- The anonymous setup job and the update job assert the path that matches the theme on disk: published and not rebuilt when the theme's assets are signed, built when they are not (#84).

### Upgrade notes

**A new install needs nothing, and this release does not ask for an image rebuild.** `git pull` in the installer directory is enough.

**Update the installer before the core release that moves the bundled theme to v0.5.3.** Until then the installer still builds the theme, because the theme it installs ships sources only and has to be built.

**An install that already rebuilt the theme's signed files keeps them rebuilt.** This release stops the rebuild from happening again; it does not restore what an earlier run overwrote. Updating or reinstalling the bundled theme puts the signed files back, and the theme then verifies as valid again.

## [0.1.11] — 2026-10-24

### Fixed

- `./update.sh` builds the images before it advances `html/`. The git section ran first and the build second, and `html/` is bind-mounted into the running app and web containers, where OPcache revalidates timestamps every two seconds, so a build that could not finish left the live site serving — within seconds of the checkout — a core release whose dependencies, migrations and built assets were still the ones from before. The `pecl.php.net` outage behind 0.1.9 (#74) is exactly that case, and a registry that does not answer is another; neither is anything the operator did. Measured on an install moved across a core release that carries a migration: every page kept answering 200, the admin panel included, while a query behind one of them failed with `SQLSTATE[42S22] Column not found` and a write raised — a failure no screen shows. The build needs nothing from the new checkout, so it goes first, and a run that cannot build now leaves the install exactly as it was. composer, the migrations and the asset build all stay after the checkout, so everything that has to run against the PHP that will serve the site still does. A failure the order cannot prevent — anything after the checkout — ends by naming the core release on disk and saying that running the script again picks the update up from the beginning (#80).

### Changed (CI)

- The update smoke job breaks the `Dockerfile` on purpose and asserts that the run leaves `html/`'s commit, `html/VERSION` and the app container untouched, and that it does not report a half-updated install (#80).
- `test.yml` and the end-to-end jobs run for pull requests against `next` and for pushes to it (#82).

### Changed (docs)

- The repository develops on `next` and keeps `main` at the latest release: `main` is the commit the newest tag points at and moves only when a release is cut, so a `git clone` with no `--branch` lands on a release. `CLAUDE.md`, `CONTRIBUTING.md` and their Japanese counterparts describe the flow, and the README pair says what `main` is instead of calling it "the latest installer from `main`" (#82).

### Upgrade notes

Nothing to do, and this release does not ask for an image rebuild. `git pull` in the installer directory is enough.

**This supersedes the last paragraph of 0.1.9's upgrade notes.** A build that cannot finish no longer advances `html/` first: the run stops before anything in the install has changed, and the site keeps serving the core release it already had. A failure after the checkout — composer, a migration, the asset build — is still possible, and the run now ends by saying which core release is on disk and that `./update.sh` can simply be run again, from the beginning.

## [0.1.10] — 2026-10-22

### Fixed

- The database service no longer tracks a floating tag. It ran `image: mariadb:latest`, so `./setup.sh`, `docker compose pull` or a plain `docker compose up -d` could start a different MariaDB server against an existing `mysql/`. MariaDB upgrades a data directory in place when it starts, and that is one-way: the directory records the server that last touched it (`mysql/mariadb_upgrade_info`) and no older server will open it afterwards, so a pull could change the database version with no way back short of a dump taken beforehand. The tag has already crossed 12.2 to 12.3, and data directories on the older line are still in use. The service now names `${DB_IMAGE:-mariadb:12.3}` — a MariaDB LTS line, so patch releases still arrive while a pull never crosses the line — and `DB_IMAGE` in `.env` either pins a single version (`mariadb:12.3.3`) or holds an install on the line its data directory records. `setup.sh` stops before it starts the stack when the two differ, and says how to keep the database where it is or move it on purpose; `update.sh` never starts the database container, so it says the same thing rather than stopping. A tag that cannot be read as a version (`latest`, a digest, no tag at all, a registry carrying a port) makes both scripts skip the comparison rather than guess (#78).

### Changed (CI)

- The install step of the update smoke job passes `--db-*` and no `DB_*` environment variables. They worked around a core defect that core fixed in 0.1.15, and while they were there the job installed with the environment already pointing at the right database — which is the condition that hid the bug. It now installs the way an operator does, so the one layout this installer always has, a database in another container, is covered from the command line (#71).
- `test.yml` fails if the database service goes back to a floating tag (#78).

### Upgrade notes

**A new install needs none of this.** `setup.sh` writes `DB_IMAGE` empty, the default names MariaDB 12.3, and a data directory created now is on that line from the start.

**An existing install whose database is not on MariaDB 12.3 has to say so in `.env` before any Docker command runs.** `cat mysql/mariadb_upgrade_info` names the server that last upgraded the data directory. 12.3.x means there is nothing to do — that is the new default. Anything older goes in `.env` first:

```bash
DB_IMAGE=mariadb:12.2   # the line the data directory is already on
```

`./setup.sh` stops rather than start a different line against an existing data directory, and `./update.sh` says so in its summary, but a bare `docker compose up -d` is not guarded and would upgrade the directory in place.

To move the database to a newer line on purpose: shut the stack down cleanly, take a dump with the line it is on now, set `DB_IMAGE` to the line you want, and start it again. The move cannot be undone, which is what the dump is for. README describes this under "Moving the database to a newer MariaDB".

Nothing else is needed for a working install, and this release does not ask for an image rebuild.

## [0.1.9] — 2026-10-22

### Fixed

- `./update.sh --rebuild` builds the images again and replaces the containers with them, which is what moves an install to a newer PHP. `update.sh` advanced the core checkout, ran composer, the migrations and the asset build and cleared the caches — all inside the containers that were already running — and built nothing at all. The `Dockerfile` stands on the floating `php:8.3-fpm` tag, and a floating tag moves for an install only when the image is built again, so an install kept the PHP it was first built with however often `update.sh` ran, with nothing in the output to say so. The PHP 8.3.36 security release made that urgent. The rebuild sits after the core update and before composer, so dependencies are resolved by the PHP that will serve them; it builds the app image, and `cron`'s as well when that container is running, replaces those containers and restarts `web` so nginx reaches the new app container at once. `mysql` stays out of it (`--no-deps`). `--no-cache` rebuilds every layer for the case where the base image did not move, and on its own it is refused rather than quietly ignored. Every run now prints the PHP the container runs, and a run without `--rebuild` says how to move it (#73).
- The image still builds while `pecl.php.net` cannot serve the redis extension. The extension had one source and no retry, so the build failed outright whenever that download did not answer — as it did for about an hour on 2026-10-22, right after the PHP 8.3.36 security release, the moment every PHP image is being rebuilt and a rebuild matters most. The version is pinned through a `REDIS_VERSION` build argument, PECL is tried three times, and the same version's tag on GitHub is the fallback, built with `docker-php-source` and `docker-php-ext-install`. When neither source answers, the build fails with a message naming both, and the step ends by asserting the extension is loaded, so a build that installed nothing cannot pass as one that did (#74).

### Changed (CI)

- The update smoke job runs `./update.sh --rebuild` and asserts that the PHP version the summary reports is the version the container runs, then checks that the site still answers (#73).

### Changed (docs)

- The documentation calls the product Dixlase rather than Dixlase CMS, which is the name the licence texts in core already use (#72).
- README and README.ja say when and how to move an install to a newer PHP. SECURITY and SECURITY.ja say that an update of an upstream image reaches an install only through a rebuild (#73).

### Upgrade notes

Run `./update.sh --rebuild` once after `git pull`. An install keeps the PHP its image was built with, so a PHP security release — 8.3.36, here — reaches it only through a rebuild. This supersedes the note in 0.1.8 that `./update.sh` does not rebuild images: it still does not, unless you ask for it with `--rebuild`.

The rebuild replaces the app container, and the cron container when it is running. `mysql` is left alone, and the rebuild itself writes nothing into `html/`, so the database and the site's files are not part of it. The site is served from the old container until the new image is built, and `web` is restarted at the end so nginx picks the new one up at once.

If the build cannot finish — `pecl.php.net` or Docker Hub not answering — the containers keep running on the image they have, but the run stops after `html/` has already been advanced and before composer and the migrations, so the site is then serving a core checkout whose dependencies and database have not caught up with it. Run `./update.sh --rebuild` again once the download answers; it picks the run up from the beginning and is safe to repeat.

The services that use an upstream image directly (`mariadb`, `nginx`, `adminer`, `mailpit`, `redis`) take an update through `docker compose pull && docker compose up -d`. They are not part of `--rebuild`, which builds the images this repository defines.

## [0.1.8] — 2026-10-20

### Fixed

- The app and cron containers no longer nest the `public/storage` symlink. Both build from the same image, mount the same `html/` and run the same entrypoint with nothing ordering one after the other, so both could reach the link step while the link did not exist yet. The first `ln` created it; the second ran against a path that was by then a symlink to a directory, which writes the link *inside* it and leaves `storage/app/public/public` pointing at nothing. On Linux that dangling path used to stop the ownership step of `setup.sh`, so part of `html/` kept the host user's ownership: the install wizard could not write `.env`, and an update could not rewrite the integrity baseline. The entrypoint uses `ln -sfn` now, so the container that loses the race writes the same link instead of a nested one, and it removes a nested link left by an earlier start. A `public/storage` left dangling is repaired as well (#46).
- `setup.sh` and `reset.sh` no longer end a run without a word when a question has no answer behind it. `read` returns non-zero at end of input and both scripts run under `set -e`, so a pipeline one answer short stopped at a step whose output said nothing. `setup.sh` uses a piped or typed answer when there is one and otherwise prints what it assumed, and what it assumes always keeps what is on disk — `html/`, `mysql/` and the containers all stay — even where the interactive default deletes. `reset.sh` exists to delete, so it has nothing safe to assume: it says it needs an answer or `-y`, and stops (#66).
- `setup.sh` names the core release in its completion summary, above the installer version, which is what the 0.1.1 changelog said both scripts would do. A fresh install never printed which core release it had just put on disk. `unknown` is printed when the file cannot be read, and `update.sh` pads its own line to match and falls back to `unknown` instead of printing an empty value (#45).

### Changed (CI)

- The smoke test asserts that `html/public/storage` resolves and that nothing is nested under it. That job runs with the `cron` profile on, so the window the entrypoint fix closes is open on every run (#46).

### Upgrade notes

The entrypoint lives in the app image, so the storage-link fix reaches a running stack when the image is rebuilt: `git pull`, then `./setup.sh` (which builds), or `docker compose build && docker compose up -d`. `./update.sh` does not rebuild images.

A `storage/app/public/public` left by an earlier run is removed by the new entrypoint the first time it starts. Nothing else is needed — `chown -h` has tolerated that link since 0.1.1, so an install that works today keeps working.

If you drive `./setup.sh` from a script, note that a question it cannot get an answer to is now answered with the option that keeps what is on disk, rather than ending the run. `./reset.sh` in a script needs `-y`, as before, and now says so instead of stopping silently.

## [0.1.7] — 2026-10-20

### Fixed

- `./setup.sh` offers to remove `mysql/` when it re-clones `html/`. It used to replace `html/` and leave the database files of the earlier install in place, and the fresh core then found a fully migrated database while `INSTALLED=false`, took it for an install waiting to be finalized, and sent every step of the install wizard straight to the completion screen — offering to finalize an install whose administrator account belonged to the previous one, and whose encrypted values the new `APP_KEY` cannot read. A `mysql/` that still holds data is now explained before the clone and removed when you press Enter: the database container is removed first, then the files through a throwaway container, the way `reset.sh` does it, and the run stops with instructions if they cannot be removed. Answering `n` keeps `mysql/` and warns that the wizard will skip ahead. Keeping the existing `html/` never touches `mysql/`, and an empty `mysql/` is cleared without asking (#64).

### Upgrade notes

Nothing to do for a working install.

If a re-run of `./setup.sh` has already left you with an install wizard that jumps to the completion screen, start over from an empty database: update the installer with `git pull` and run `./setup.sh` again — it now offers to remove `mysql/` for you — or use `./reset.sh`, which removes `html/` and `mysql/` together.

## [0.1.6] — 2026-10-19

### Fixed

- `./setup.sh --dev` (and so `./reset.sh --dev`) no longer leaves `html/node_modules` broken. Two `npm install` runs were writing it at once: `docker compose up -d` started the vite container, whose entrypoint installs node_modules when it finds none, while step `[5/6]` ran `npm install` in the app container on the same tree. The two deleted each other's directories, and Vite stopped with `npm error ENOTEMPTY` followed by `sh: 1: vite: not found`; restarting it failed with `Cannot find module` from inside the half-written tree. In development mode the stack now comes up with `--scale vite=0`, and vite is started right after step `[5/6]`, where its entrypoint finds node_modules complete and skips its own install. A vite container started on its own with no node_modules still installs them. It was a race, so it did not happen on every run (#62).

### Upgrade notes

Nothing to do unless a `--dev` setup already left you with a Vite container that will not start. In that case, update the installer with `git pull`, delete the half-written tree through the app container (it is owned by `www-data`, so the host user cannot) and run the setup again:

```bash
docker compose exec -T dixlase.test rm -rf /var/www/html/node_modules
./setup.sh --dev
```

Built-assets mode (`./setup.sh` with no `--dev`) was never affected, and no existing install is touched by updating the installer.

## [0.1.5] — 2026-10-17

### Changed (docs)

- The documentation, the comments in `docker-compose.yml` and `docker-compose.deploy.yml`, and `.env.example` no longer name a plugin that is not distributed publicly. Everything they say stays: the host's SSH keys are **not** mounted into the app container, and `docker-compose.deploy.yml` mounts them read-only for people who deploy from inside it — where every process in the container can then read those keys. What the mount is for is now described by what it does, deployment tooling run inside the container, rather than by the name of something a reader of this repository cannot obtain, open a link to or check. The `artisan` commands that only that plugin ships are gone with the name (#60).

### Upgrade notes

Nothing to do. This release changes text only. No script, compose file, environment variable, volume or service name changed, so `docker-compose.deploy.yml` and a `COMPOSE_FILE` line already set in your `.env` keep working exactly as before.

## [0.1.4] — 2026-10-15

### Fixed

- `./update.sh` can update `html/` on Linux again. `setup.sh` hands `html/` to `www-data` so php-fpm can write there, and Linux — unlike macOS — enforces that ownership on a bind mount, so the host user could no longer write inside `html/`. Every git command that moves the checkout failed, starting with the `html/.gitignore` restore, and the update stopped at step `[1/6]` with `Permission denied`. Those writes now go through the app container, which runs as root. `.git` is still handed back to you, so your own git commands in `html/` keep working. This had been the case since 0.1.0; macOS was never affected (#58).
- The commands `update.sh` prints when it stops — `git stash`, `git checkout -- .`, `git reset --hard` — name a form that works on Linux. The host-side ones it printed before would have been refused for the same reason (#58).

### Changed (CI)

- The smoke test runs the update path, which it never did: it installs the release before the newest one, installs Dixlase from the command line, updates to the newest release and then to `main`. `update.sh` is in the workflow's path filter now, so a change to it runs the end-to-end test instead of nothing (#56).

### Upgrade notes

If `./update.sh` stopped on Linux with `error: unable to unlink old '.gitignore': Permission denied`, this release clears it. Update the installer with `git pull`, then run `./update.sh` again. The run that failed stopped at `[1/6]`, before composer, the migrations and the assets, so there is nothing to undo.

Nothing to do otherwise.

## [0.1.3] — 2026-10-15

### Changed

- `setup.sh` installs core's **newest release** instead of the tip of core's development branch. It reads the newest `vX.Y.Z` tag from the core repository with `git ls-remote` — no GitHub API, so no rate limit and no new dependency — and clones that. An explicit ref still wins: `./setup.sh main` installs the development branch, `./setup.sh v0.1.11` installs that release. When no tag can be read (a fork with no releases, or no network), the run says so and falls back to `main` instead of failing (#54).
- `update.sh` moves an install made from a release tag to the newest release. It used to refuse, because a tag checkout is a detached `HEAD` and there was no branch to update. An install that tracks a branch is fast-forwarded exactly as before (#54).
- The banner of `setup.sh` reads `Core:` rather than `Branch:`, since the value can now be a tag, and the Japanese dictionaries cover that banner — it was the one part of the output that stayed English after `./convert-comments.sh ja` (#54).
- The README describes the release-based install and both update paths, in both languages (#53, #54).

### Fixed

- The ownership step at the end of `setup.sh` and `update.sh` no longer prints `cannot dereference` for a plugin or theme whose public asset link points at a missing directory. `chown -h` changes the link itself instead of following it, so a successful run no longer ends on what looked like a failure (#47).

### Changed (CI)

- The smoke test runs on pull requests, not only on pushes to `main` and the nightly schedule. A pull request that broke the end-to-end install used to go green and surface only after the merge (#51).
- The credential-free smoke job asserts that the install is core's newest release: `html/` checked out at that tag, and a `VERSION` that is not a `-dev` build (#54).

### Upgrade notes

Your existing install is not touched by updating the installer: `html/` stays on whatever it is on now, and nothing in this release moves it.

What changes is the next fresh install. `./setup.sh` with no argument now gives you core's newest release, not `main`. If you want the development branch, name it: `./setup.sh main`.

A release install leaves `html/` on a detached `HEAD` — that is simply what a tag checkout is in git — and `./update.sh` moves it to the next release. An install that came from `main` keeps following `main` when you run `./update.sh` with no argument.

## [0.1.2] — 2026-10-10

### Removed

- The `composer_auth` build secret, and with it the empty Composer `auth.json` that `setup.sh` created in the user's home directory to satisfy it. The secret existed only because the bundled theme used to live in a private repository; every package core requires is public now, so a build needs no credential and the installer no longer writes outside its own directory (#49).

### Changed

- `update.sh` no longer passes the host's Composer credentials into the container, and its `composer install` failure hint now names the causes that remain — the container's network, github.com, and the `repositories` entries in `html/composer.json` — instead of telling you a `dixlase/*` package is private and needs a token (#49).
- CI: the credential-free smoke test asserts that `setup.sh` writes no `auth.json`, the opposite of what it asserted before (#49).

### Upgrade notes

No action needed. `setup.sh` no longer creates `~/.composer/auth.json`, and a file an earlier run left behind is not touched: if it holds only `{}` you can delete it, and if you have since put a token in it, leave it — other tools may read it.

## [0.1.1] — 2026-10-03

### Fixed

- `setup.sh` creates an empty Composer `auth.json` when the host has none, so a first run on a machine without GitHub credentials no longer fails. All Dixlase repositories are public, so no token is needed (#38).

### Added

- `setup.sh` and `update.sh` print the installer version next to the core version (#43).
- `VERSION` and this changelog (#43).

### Changed

- The README explains the file-integrity warning that can follow a core update, and how to regenerate the baseline once.
- The README shows how to clone a fixed installer version.
- CI: the end-to-end smoke test also runs with no credentials at all (#39), no longer needs a repository token, and pull requests are checked for a linked issue (#42).

### Upgrade notes

No action needed. If your checkout predates 2026-09-27 (before 0.1.0) and the web container keeps restarting with `unknown "dixlase_https_port" variable`, recreate it once: `docker compose up -d --force-recreate web`.

## [0.1.0] — 2026-10-01

Initial public release, published with Dixlase 0.1.0 (Beta 1).

### Added

- `setup.sh` — one-command local install: clones Dixlase core into `html/`, builds the PHP, nginx, MariaDB, Mailpit and Adminer stack, installs dependencies, builds assets and opens the install wizard. HTTP or HTTPS (self-signed certificate for `localhost`), with configurable ports.
- `update.sh` — pulls the latest core into `html/` (fast-forward or a clear explanation of what to do), runs migrations, rebuilds assets and caches.
- `reset.sh` — returns the environment to a clean state.
- Windows support through WSL2 or Git Bash, with shell scripts kept LF, and a ZIP-download path for users without `git`.
- Security defaults: only the site is published on the host, the host's SSH keys are not mounted, PHP that is not a real file is refused, and apt signatures are verified.
- English and Japanese comments and messages through `./convert-comments.sh`.
