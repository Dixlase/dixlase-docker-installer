# Security Policy

For Japanese, see [SECURITY.ja.md](./SECURITY.ja.md).

This repository is the Docker-based installer for Dixlase. It is a thin layer
of Dockerfiles, Compose definitions, nginx configuration and shell scripts — most
application-level security issues belong to [Dixlase Core](https://github.com/Dixlase/dixlase-core),
not here. See [Scope](#scope) below.

## Supported Versions

| Version | Supported |
|---------|-----------|
| Latest commit on `main` | ✅ |
| Older commits / tags | ❌ |

The installer is distributed from `main` rather than as versioned releases, so
fixes land on `main` and operators re-run `./setup.sh` (or `./update.sh`) to pick
them up.

## Reporting a Vulnerability

**Please do not report security vulnerabilities through public GitHub issues,
discussions, or pull requests.**

Use either private channel:

- **GitHub Private Vulnerability Reporting (preferred)** — [Open a security advisory](https://github.com/Dixlase/dixlase-docker-installer/security/advisories/new).
  Submissions are protected by HTTPS and visible only to maintainers.
- **Email:** security@dixlase.org

Please include as much of the following as possible:

- The commit hash of the installer you are running
- Step-by-step instructions to reproduce, and your host OS / Docker version
- Proof-of-concept commands, configuration, or screenshots
- The impact: what an attacker gains, and under what preconditions
- Any suggested mitigation

### Report Requirements

To be triaged, a report must identify the **specific commit** affected and
include a **working proof of concept or concrete reproduction steps** against the
installer as written. Reports describing theoretical weaknesses with no
reproduction path, or describing code paths that do not exist in this repository,
are closed as invalid.

### Use of AI Tools in Security Reports

- If AI tools were used to identify, analyze, or describe the issue, **disclose
  this in the report**. Disclosure does not lower the priority of a valid report.
- **You must be able to answer follow-up questions in your own words.** Reports
  whose authors cannot explain them when asked are closed as invalid.
- **Raw, unverified scanner or AI output is not accepted** as a vulnerability
  report. A human must have verified the finding against this repository first.

### No Bug Bounty

Dixlase does not operate a bug bounty program and offers no monetary reward.
Valid reports are credited in the advisory and release notes unless you prefer to
remain anonymous.

## What to Expect

1. **Acknowledgment** — we confirm receipt once we have seen the report
2. **Initial assessment** — we reproduce the issue and assess impact
3. **Remediation plan** — for confirmed issues, we develop a fix strategy
4. **Fix** — merged to `main` as promptly as severity and complexity allow
5. **Public disclosure** — coordinated with the reporter, after the fix is available

We aim to acknowledge reports promptly and to practise coordinated disclosure: we
ask that you give us a reasonable opportunity to respond before disclosing
publicly, and we credit you in the advisory unless you wish to remain anonymous.

## Scope

### In scope

- `Dockerfile`, `Dockerfile.vite`, `docker-compose.yml`
- `nginx/*.conf` (TLS settings, header handling, upstream routing)
- `setup.sh`, `reset.sh`, `update.sh`, `entrypoint.sh`, `app-entrypoint.sh`,
  `convert-comments.sh`
- `.env.example` defaults and the certificate generation in `setup.sh`
- `mysql-initdb/` bootstrap scripts

### Out of scope

- **Dixlase Core itself** — report at
  [Dixlase/dixlase-core](https://github.com/Dixlase/dixlase-core) and see its
  `SECURITY.md`
- Third-party plugins and themes not maintained by exc-D inc.
- Vulnerabilities in upstream images (`php`, `mariadb`, `nginx`, `adminer`,
  `mailpit`, `redis`) already disclosed and patched upstream — we will bump, but
  the finding belongs upstream
- Operator misconfiguration of a deployed instance (we may help mediate)
- Social engineering, physical security, and resource-exhaustion DoS without a
  novel vulnerability

## Security-relevant defaults of this installer

**This installer targets local development.** It is not hardened for exposure to
the public internet, and several defaults are convenience-oriented. Operators who
deploy it beyond a workstation must review the following.

### The bundled TLS certificate is self-signed

`setup.sh` generates a 2048-bit RSA key and a 365-day self-signed certificate for
`CN=localhost` (`certs/localhost.key`, mode `600`). It exists so the local HTTPS
variant works, and is **not suitable for any deployment reachable by others**.
Replace it with a real certificate, or terminate TLS at a proxy in front.

### HTTP is the default

`.env.example` ships `HTTPS=false`, which selects `nginx/nginx.http.conf` and
serves plain HTTP with no redirect. This is deliberate — browsers block
self-signed-certificate pages on first visit, which would hide the install
wizard. Set `HTTPS=true` and re-run `./setup.sh` to switch to the TLS variant.

### Published ports

Ports below are the values shipped in `.env.example` (Dixlase uses a `4xxxx`
namespace to avoid clashing with other local services). `docker-compose.yml`
carries different fallbacks for the case where a variable is unset.

| Service | Default binding | Variable |
|---|---|---|
| web (HTTP) | `40080` on all interfaces | `APP_BIND_ADDRESS` / `APP_PORT` — the site, published on purpose |
| web (HTTPS) | `40443` on all interfaces | `APP_BIND_ADDRESS` / `APP_SSL_PORT` |
| MySQL | **`127.0.0.1:40306`** | `DB_BIND_ADDRESS` / `FORWARD_DB_PORT` — host-only by default |
| Adminer | **`127.0.0.1:40081`** | `ADMINER_BIND_ADDRESS` / `FORWARD_ADMINER_PORT` — **database administration UI**, `tools` profile |
| Mailpit | **`127.0.0.1:40025`** | `MAILPIT_BIND_ADDRESS` / `FORWARD_MAILPIT_PORT` — a development mail catcher: captured outbound mail is readable, `tools` profile |
| Redis | not published | only reachable at `redis:6379` inside the compose network, `redis` profile |
| Vite | **`127.0.0.1:40173`** | `VITE_BIND_ADDRESS` / `FORWARD_VITE_PORT` — only with the `dev` profile |

Two things follow from this table:

- **Only the site is published on all interfaces, and only because that is the
  point.** Everything else answers from this machine only. Setting any tool's
  `*_BIND_ADDRESS` to `0.0.0.0` publishes a service
  that trusts whoever reaches it: MariaDB accepts the credentials in `.env`,
  Adminer hands them over for you, Mailpit shows every captured mail, and the Vite
  dev server can read files under `html/`. Automated bots scan for exactly this.
  If you need access from another machine, use an SSH tunnel
  (`ssh -L 40081:127.0.0.1:40081 you@host`) rather than a wider bind.
- **Redis has no host-side port at all.** It runs without a password, so a
  published `6379` would let anyone read and forge sessions when `SESSION_DRIVER`
  is `redis`. Containers reach it over the compose network.
- **Adminer and Mailpit are also behind a flag.** `TOOLS=false` in `.env` (then
  `./setup.sh`) does not start them at all.
- **An install that is not meant to be public sets `APP_BIND_ADDRESS=127.0.0.1`.**
  The default is `0.0.0.0` because serving the site is what the stack is for, but a
  staging copy, a measurement rig or a bug reproduction is not for anyone else to
  reach. Set the key before `./setup.sh` and open the site over a tunnel
  (`ssh -L 8080:127.0.0.1:40080 you@host`), the same way this file recommends
  reaching Adminer.
- **A host firewall is not a substitute for a bind address.** Docker writes its own
  iptables rules, so `ufw` does not stop a port Docker published: a host set to deny
  every incoming connection but SSH still serves the site on `APP_PORT` to the whole
  internet. Only the bind address, or a packet filter upstream of the host, keeps it
  off the network.

### Default credentials

`.env.example` ships development credentials (`DB_PASSWORD`, `DB_ROOT_PASSWORD`).
They are a convenience while everything but the site is on `127.0.0.1`, and an
open door as soon as it is not. Change them for anything other than a local,
unexposed workstation — before the first `./setup.sh`, because MariaDB reads them
only when its data directory is created. `setup.sh` warns when a default is still
in place and a service is bound wider than loopback.

### Host SSH keys are not mounted (opt-in)

Deployment tooling run inside the app container needs the host's SSH keys to
authenticate to remote hosts, but every process in the container could read
them — including the install scripts of any composer or npm dependency, which
`setup.sh` and `update.sh` run as root. The mount is therefore **not** in
`docker-compose.yml`. Opt in with `docker-compose.deploy.yml`, either per
command (`docker compose -f docker-compose.yml -f docker-compose.deploy.yml …`)
or by setting `COMPOSE_FILE` in `.env`. Prefer a key dedicated to deployment.

### php-fpm opcache reset endpoint

The app container receives `CORE_FPM_RESET_URL` and `CORE_FPM_RESET_TOKEN`
(generated by `setup.sh` into the root `.env`). Core uses them to refresh
php-fpm's opcache after a web-triggered update by POSTing to
`/system/fpm-cache-reset`. That route is served by the same nginx listener as the
site, so it is reachable by anything that can reach the site; the shared token is
what protects it. Treat the token as a secret, and consider restricting the
location to your Docker network if you expose the site publicly.

### Worker mode is off by default

`DIXLASE_RUNTIME=fpm` in `.env.example` means no worker-mode container is
built or started, so nothing here applies to a default install. With
`DIXLASE_RUNTIME=octane`, a FrankenPHP container serves the same `html/` under
Laravel Octane on `FORWARD_OCTANE_PORT`, published on `127.0.0.1` only.

The security property that changes is not about ports:

- **php-fpm discards everything after each request.** A worker does not: the
  application stays in memory, so a value left in a static property, a
  singleton or the view factory can be read by the **next** request — which
  may belong to a different user. On public pages, which carry no user state,
  such a leak barely shows; in the admin panel it is a disclosure.
- **`OCTANE_MAX_REQUESTS` limits the window, not the leak.** Replacing a
  worker every 250 requests bounds how long a leaked value or a leaking
  allocation lives. It does not make either safe.
- **The core has not been audited for this yet.** Until it has, treat worker
  mode as a measurement on a machine you develop on, and keep
  `DIXLASE_RUNTIME=fpm` on any host you expose.

### The request profiler is off by default

`PROFILER=false` in `.env.example` means the app image installs no profiler at
all, so nothing here applies to a default install. With `PROFILER=true` the
image carries [php-spx](https://github.com/NoiseByNorthwest/php-spx) and
`app-entrypoint.sh` loads it, but only when `PROFILER_KEY` is non-empty; an
empty key leaves the extension unloaded rather than open.

When it is on, two things are worth knowing:

- **It answers on the site's own port**, not on a loopback-only tool port like
  Adminer's, because the profiler is served by PHP itself. The site is the one
  service published on all interfaces.
- **The key is the only authentication.** Every request reaches PHP through the
  web container, so `REMOTE_ADDR` is nginx's address for a visitor and for you
  alike, and `spx.http_ip_whitelist` is therefore set to `*`. Treat
  `PROFILER_KEY` as a secret, and keep `PROFILER=false` on any host you expose.

Profile reports are written inside the app container under `/tmp/spx`. They
describe your code's structure and timings, and the container's filesystem is
readable by anything that can exec into it.

### File ownership inside the container

`app-entrypoint.sh` chowns `storage/`, `bootstrap/cache/`,
`resources/src/common/css/`, `plugins/`, `themes/` and the html root itself to
`www-data` on every container start, so php-fpm and the install wizard can write
where they must. On Linux hosts this is visible on the host side of the bind
mount. This is intended behaviour, not a defect — but it does mean the
application user can write to those paths.

### An upstream image update reaches an install only through a rebuild

The images are built from tags that move within their line (`php:8.3-fpm`,
`mariadb:12.3`, `nginx:alpine`): a rebuild takes the newest patch release of that
line, and `DB_IMAGE` in `.env` chooses another MariaDB line. A tag moves for an
install only when the image is built again. `./update.sh` on its own updates the core checkout inside the
containers that are already running, so a PHP security release does not reach the
site until the image is rebuilt:

```bash
./update.sh --rebuild
```

That is the step to run after an upstream PHP release; every `update.sh` run
prints the PHP the site is on at the end. The services that use an upstream image
directly (`mariadb`, `nginx`, `adminer`, `mailpit`, `redis`) move with
`docker compose pull && docker compose up -d`.

The octane profile's image does not follow a floating tag: `Dockerfile.frankenphp` pins a
FrankenPHP release, and `--rebuild` keeps the PHP that release carries. The pin is moved in
a release of this installer after each PHP security release, so update the installer before
rebuilding a stack that runs the octane profile.

## Safe Harbor for Security Research

We support good-faith security research and will not pursue legal action against
researchers who:

- Make a good-faith effort to avoid privacy violations, data destruction, and
  service disruption
- Only interact with systems they own or have explicit permission to access
- Do not exploit a vulnerability beyond what is necessary to confirm it
- Do not disclose publicly before we have had a reasonable opportunity to respond
- Comply with all applicable laws

## Contact

For general security questions that are not vulnerability reports:
security@dixlase.org

---

Thank you for helping keep Dixlase and its users safe.
