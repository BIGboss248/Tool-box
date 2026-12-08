# Checkmk

Deploy [Checkmk Community](https://checkmk.com/product/checkmk-community) on a
Docker host, either standalone or behind the existing [Traefik](../traefik)
stack. Everything Checkmk needs lives in this directory: one container, one
data volume, no database and no separate agent container. The image creates
and starts the site named `cmk` on first boot.

## Quick start

```bash
cp .env.example .env
make setup-all          # password, site ID, time zone, Traefik or direct access
make install-checkmk    # starts the container
make logs               # first start creates the site, takes a few minutes
```

Then open `make url` (for example `http://127.0.0.1:8080/cmk/`) and log in as
`cmkadmin` with the password from `make setup-password`.

Requirements on the Docker host:

- Docker Engine with the Compose v2 plugin (`docker compose`).
- `make`, `openssl` (or `/dev/urandom`) for password generation.
- The Traefik stack already deployed *if* you choose Traefik access. Checkmk
  then joins the external `my_network` created by Traefik. Checkmk must not
  create that network itself, or the Traefik stack would refuse to attach to
  it later.
- Port 8000 reachable from monitored hosts for agent TLS registration.

## Resource requirements

Official sizing from
[checkmk.com/product/checkmk-system-requirements](https://checkmk.com/product/checkmk-system-requirements),
**per site**, for a typical agent/SNMP mix:

| Monitored hosts | Monitored services | CPU | RAM | Disk |
|---|---|---|---|---|
| 100 | 3,000 | 2 cores, 2.0 GHz | 8 GB | 120 GB SSD |
| 500 | 15,000 | 4 cores, 2.0 GHz | 16 GB | 240 GB SSD |
| 1,000 | 30,000 | 4 cores, 2.4 GHz | 24 GB | 240 GB SSD |
| 2,500 | 50,000 - 75,000 | 8 cores, 2.4 GHz | 32 GB | 480 GB SSD |
| 5,000 | 100,000 - 150,000 | 8 cores, 3.0 GHz | 48 GB | 480 GB SSD |
| 10,000 | 300,000 - 400,000 | 12 cores, 3.0 GHz | 128 GB+ | 960 GB SSD |

`make requirements` prints the same table.

Two caveats from Checkmk:

- **The table is for the commercial editions.** Community runs the Nagios core
  and uses more CPU/RAM for the same number of services, or may not reach the
  largest sizes at all. A home lab with a few hundred services fits well below
  the first row, but the first row (2 cores, 8 GB, 120 GB SSD) is the smallest
  officially documented configuration.
- **Scaling out beats scaling up** at some point: distributed monitoring
  (several sites) is preferred over one very large site.

### Small installations (a handful of hosts)

The table is sized for 100 hosts and up. Six hosts with the default Linux or
Windows agent checks produce roughly 100-250 services, which is far below the
first row. In practice, for six hosts:

- **2 vCPU and 4 GB RAM** is comfortable for Community, including the GUI and
  a few active checks.
- **2 GB RAM** is a realistic floor. Community users report running 20 hosts /
  1,000 services on it after limiting concurrent Nagios forks; 4 GB avoids that
  tuning entirely.
- **40-60 GB of disk** is plenty. The official 120 GB is for 100 hosts and long
  RRD retention; disk usage grows with the number of services and history.

Stick to 8 GB only if you also run other services on the same host, add many
SNMP devices or active checks, or want a lot of headroom for dashboards.

The Docker container adds very little overhead, but the site's tmp directory is
a RAM-backed tmpfs (`/opt/omd/sites/cmk/tmp`), which is already accounted for in
the RAM figures. The named volume grows with RRD metric history and is the part
to back up and monitor for disk usage.

## How it runs

| Item | Value |
|---|---|
| Image | `checkmk/check-mk-community:2.5.0p22` (`CHECKMK_IMAGE`) |
| Container | `checkmk` |
| Site | `cmk`, served at `/cmk/` |
| Web UI inside the container | `5000` (site Apache) |
| Web UI on the host | `127.0.0.1:8080` by default (`CHECKMK_WEB_BIND`, `CHECKMK_WEB_PORT`) |
| Agent Receiver | `0.0.0.0:8000` (`CHECKMK_AGENT_RECEIVER_PORT`) |
| Data | named volume `checkmk_checkmk-sites` mounted at `/omd/sites` |
| Healthcheck | TCP connect to the site Apache on port 5000 |

Checkmk is not reachable from the network on the web port by default; either
use Traefik or set `CHECKMK_WEB_BIND=0.0.0.0` and open the port yourself.

## Two access modes

### Traefik (HTTPS)

`make setup-domain` asks for a domain and a certificate resolver, sets
`CHECKMK_TRAEFIK_ENABLE=true`, and the Makefile then adds
`docker-compose.traefik.yml`. That overlay attaches the container to
`my_network` and adds the router, TLS, redirect and header middlewares.

- URL: `https://checkmk.example.com/cmk/` (the middleware redirects `/` to the
  site path).
- The `checkmk-proto` middleware pins `X-Forwarded-Proto` to `https`. Checkmk
  only accepts exactly `http` or `https`; behind Cloudflare, Traefik can
  otherwise forward a combined value such as `https,wss`, which the Checkmk GUI
  rejects with HTTP 400.
- Port 8000 stays published directly. Agent registration does not pass through
  Traefik, and the TLS registration discovers port 8000 through the web UI.

### Direct

If no domain is configured, no labels and no external network are used. The
web UI is published on `CHECKMK_WEB_BIND:CHECKMK_WEB_PORT`. The default
`127.0.0.1` keeps it off the internet; reach it over SSH:

```bash
ssh -L 8080:127.0.0.1:8080 user@server
```

then open `http://localhost:8080/cmk/`. To expose it directly, set
`CHECKMK_WEB_BIND=0.0.0.0` and run `make setup-firewall` to open the port.

## Makefile commands

| Target | Description |
|---|---|
| `make setup-all` | Runs the interactive setup: password, site, access mode, mail, firewall, report. |
| `make setup-password` | Set the `cmkadmin` password, or generate a random one. |
| `make setup-site` | Set the site ID and time zone. |
| `make setup-domain` | Choose Traefik HTTPS or direct host access. |
| `make setup-mail` | Set the SMTP relay used for notifications (`none` disables). |
| `make setup-firewall` | Open 8000 (and the web port if not bound to loopback) in iptables. |
| `make setup-network` | Verify the external Traefik network exists. |
| `make install-checkmk` | Run `setup-all`, verify the network, and start the container. |
| `make report` | Colored status box with image, site, URL, ports and container health. |
| `make url` | Print the web UI URL. |
| `make status` | `docker compose ps` plus health status. |
| `make logs` | Follow the container's stdout/stderr. |
| `make shell` | Shell as the site user (`cmk`). |
| `make root-shell` | Root shell in the container. |
| `make password` | `cmk-passwd cmkadmin` inside the site. |
| `make backup` | Write `omd backup` output to `./backups`. |
| `make update` | Pull the image and recreate the container; the site is updated in place. |
| `make restart` | Recreate the container without changing the image. |
| `make stop` / `make down` | Stop / remove the container, keeping the data volume. |
| `make uninstall` | Remove the container and the data volume (asks for `DELETE`). |
| `make requirements` | Print the official hardware sizing table. |

If the current user is not in the `docker` group:

```bash
make install-checkmk DOCKER="sudo docker"
```

## Backups and updates

`make backup` runs `omd backup` as the site user and copies the archive to
`./backups/checkmk-YYYYmmdd-HHMMSS.tar.gz`. Keep a copy off the host; restores
are done with `omd restore` inside the site (see the
[Checkmk backup documentation](https://docs.checkmk.com/latest/en/backup.html)).

Updates are done by starting a new image with the same volume. `make update`
(either with the current tag or with a new one, e.g.
`make update IMAGE=checkmk/check-mk-community:2.5.0p23`) prompts for a backup,
pulls the image, and recreates the container. On start the image updates the
existing site automatically. Never remove the volume before an update.

## Configuration

All settings are in `.env` (created from `.env.example`):

| Variable | Purpose |
|---|---|
| `CHECKMK_IMAGE` | Image tag. Pin a version for deliberate upgrades. |
| `CHECKMK_SITE_ID` | Site name, part of every URL. Do not change after first start. |
| `CHECKMK_ADMIN_PASSWORD` | Initial `cmkadmin` password. Only used when the site is created. |
| `TZ` | Time zone of the container and the site. |
| `CHECKMK_LIVESTATUS_TCP` | `on` exposes Livestatus over TCP. Only read when the site is first created. |
| `CHECKMK_MAIL_RELAY_HOST` | SMTP relay for notifications. |
| `CHECKMK_WEB_BIND` / `CHECKMK_WEB_PORT` | Host binding of the web UI. |
| `CHECKMK_AGENT_RECEIVER_PORT` | Host port for agent TLS registration. |
| `CHECKMK_TRAEFIK_ENABLE` | Use the Traefik overlay. |
| `CHECKMK_DOMAIN` | Public hostname served by Traefik. |
| `CHECKMK_CERTRESOLVER` | `myresolver` (HTTP-01) or `cloudflare_resolver` (DNS-01). |
| `DOCKER_NETWORK` | External Traefik network name. |
| `DOCKER_LOG_*` | Docker log rotation caps (30 MB worst case with defaults). |

## Monitoring the host itself

To monitor the Docker host, install the Checkmk agent on the host and add it in
Checkmk. From inside the container, `localhost` is the container, not the host.
Add an `extra_hosts` entry or use the host's LAN address. The host must expose
the agent port (`6556/tcp`) to the Checkmk container.

## Troubleshooting

- **HTTP 400 from the GUI behind Traefik**: the `X-Forwarded-Proto` header
  contains more than `http`/`https`. Keep the `checkmk-proto` middleware from
  `docker-compose.traefik.yml`.
- **Redirects to `http://` behind the proxy**: Checkmk builds absolute URLs
  from the request. Traefik must send `X-Forwarded-Proto: https`; verify with
  `docker compose logs` and the Traefik access log.
- **Site not reachable after start**: first start creates the site. Watch
  `make logs` until `CONTAINER STARTED`, then check `make status`.
- **`network my_network not found`**: start the Traefik stack first, or switch
  to direct access with `make setup-domain`.
- **Wrong time zone / graph times**: set `TZ` and recreate the container
  (`make restart`). `TZ` is applied at container start.
- **Agents cannot register**: port 8000 must be reachable from the host, and
  the URL used to open Checkmk must be reachable from the monitored host.
