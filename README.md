# CLIProxyAPI + Oh My CPA for Unraid

**English** · [Tiếng Việt](README.vi.md)

Unraid Docker templates and a one-shot installer for:

| App | Image | What it does |
| --- | --- | --- |
| **CLIProxyAPI** (CPA) | `eceasy/cli-proxy-api` | AI gateway: OpenAI / Claude / Gemini / Responses compatible API on top of your OAuth accounts (Codex, Claude Code, Gemini CLI, Antigravity, Copilot, Kimi...) and API keys |
| **Oh My CPA** (OMC) | `wiziscool/oh-my-cpa` | Web console for CPA v8+: providers, OAuth sign-in, routing, request records, cost analytics, config editor |

Both use the upstream images unchanged. This repository only adds what Unraid needs:
templates for the Docker tab, a first-start config seed for CPA, and safe defaults.

```
AI clients ──Bearer CPA_API_KEY──▶ CLIProxyAPI :8317 ──▶ OpenAI / Anthropic / Google ...
Browser ──────────────────────────▶ Oh-My-CPA  :8318 ──management key──▶ CLIProxyAPI
```

## Install

### Option A: one command (recommended)

On the Unraid server (Terminal or SSH, as root):

```bash
curl -fsSL https://raw.githubusercontent.com/nguyentrunghieu98/unraid-cliproxyapi/main/scripts/install.sh | bash -s -- --network cpa-net
```

The installer:

1. generates the CPA management key, a client API key and the OMC master key, saved in
   `/boot/config/plugins/unraid-cliproxyapi/keys.env` (on the flash drive, so flash backups keep it);
2. creates the Docker network (`cpa-net` here) if it does not exist, so OMC reaches CPA at `http://CLIProxyAPI:8317`;
3. writes both templates to `templates-user` and creates the containers with Unraid's own
   command builder: they appear in the Docker tab like any other app, with autostart on.

Options: `--network NAME` (an existing custom network such as `appnet` works too; `bridge`
uses the server IP instead), `--tz Asia/Ho_Chi_Minh` (default: the server time zone),
`--cpa-port 8317`, `--omc-port 8318`, `--force` (recreate, keeping keys and data).

### Option B: Docker tab

1. Docker → **Template repositories** → add `https://github.com/nguyentrunghieu98/unraid-cliproxyapi`, Save.
2. Add Container → template **CLIProxyAPI**: set *Management key* (`openssl rand -hex 24`), optionally a
   *Client API key*, Apply.
3. Add Container → template **Oh-My-CPA**: same management key, a *Master key* (`openssl rand -hex 32`),
   and the CPA URL (`http://CLIProxyAPI:8317` on a shared custom network, `http://UNRAID_IP:8317` on bridge).

## Use

- Console: `http://UNRAID_IP:8318/`, sign in with the **management key**.
- Clients: base URL `http://UNRAID_IP:8317/v1`, API key = the **client API key**
  (`keys.env`, or the line `[unraid] Created ... Generated client API key` in the CPA log).
- OAuth accounts: add them in OMC (OAuth page). When the provider redirects the browser to a
  `localhost:<port>/...callback` address that does not load, copy that full URL from the address bar
  and paste it back into the console.

```bash
curl http://UNRAID_IP:8317/v1/chat/completions \
  -H "Authorization: Bearer $CPA_API_KEY" -H "Content-Type: application/json" \
  -d '{"model":"gpt-5","messages":[{"role":"user","content":"hello"}]}'
```

## How the CPA template works

CPA refuses to start without a config file, and without `server.port` it listens on a random
port. On first start the template's *Post Arguments* write `/data/config.yaml` with:

```yaml
config-version: 8
server: {port: 8317}
management: {allow-remote: true, disable-control-panel: true}
access: {api-keys: ["<client key>"]}
oauth: {auth-dir: /data/auths}
observability: {usage: {usage-statistics-enabled: true, redis-usage-queue-retention-seconds: 60}}
```

Flow-style YAML is deliberate: Unraid collapses repeated spaces in the generated `docker run`
command, which would break indented YAML. The seed never runs again once the file exists; edit it
in OMC (Config) or directly in `/mnt/user/appdata/cli-proxy-api/config.yaml` (CPA hot-reloads it).

The health check uses `perl` against `/healthz` because Unraid strips `<` and `>` from template
fields that look like HTML, which rules out bash's `/dev/tcp` redirections.

## Vietnamese console

The template and installer use the official `wiziscool/oh-my-cpa:latest` image. Vietnamese was
merged upstream in [PR #791](https://github.com/WizisCool/oh-my-cpa/pull/791) after
[v0.4.17](https://github.com/WizisCool/oh-my-cpa/releases/tag/v0.4.17). Once the official image
includes that change, choose **Tiếng Việt** in the console or set *Default language* to `vi`.

Until then, the optional image `ghcr.io/nguyentrunghieu98/oh-my-cpa-vi:latest` provides Vietnamese.
To switch an existing Oh-My-CPA container to the official image, edit it in the Unraid Docker tab,
set *Repository* to `wiziscool/oh-my-cpa:latest`, and click **Apply**. Keep *AppData* and *Master key*
as they are. Use `en` or `auto` for *Default language* while running v0.4.17.

## Security notes

- **Never leave `access.api-keys` empty**: CPA then serves `/v1` to anyone without a key.
- `management.allow-remote: true` is needed for OMC in another container. Management calls still
  require the management key; do not publish port 8317 to the internet without a reverse proxy and TLS.
- OMC runs as `99:100` (nobody:users) with a read-only root filesystem and all capabilities dropped.
  Its in-app updater (which needs the Docker socket) is disabled: update from the Docker tab.
- Behind SWAG / NPM / Traefik set *Public URL* (`https://...`) and *Trusted proxy CIDRs* in the OMC template.

## Backup

| Path | Contents |
| --- | --- |
| `/boot/config/plugins/unraid-cliproxyapi/keys.env` | the three keys (losing `OMCPA_MASTER_KEY` makes OMC's stored secrets unreadable) |
| `/mnt/user/appdata/cli-proxy-api/` | `config.yaml`, `auths/` (OAuth tokens) |
| `/mnt/user/appdata/oh-my-cpa/` | `oh-my-cpa.db` (SQLite WAL: stop the container or use the appdata backup plugin) |

## Uninstall

```bash
docker rm -f Oh-My-CPA CLIProxyAPI
rm /boot/config/plugins/dockerMan/templates-user/my-{CLIProxyAPI,Oh-My-CPA}.xml
sed -i '/^\(CLIProxyAPI\|Oh-My-CPA\)\( \|$\)/d' /var/lib/docker/unraid-autostart
# data, only if you no longer need it:
# rm -rf /mnt/user/appdata/{cli-proxy-api,oh-my-cpa} /boot/config/plugins/unraid-cliproxyapi
```

## Credits

[CLIProxyAPI](https://github.com/router-for-me/CLIProxyAPI) by router-for-me (icon from its GitHub organization avatar) ·
[Oh My CPA](https://github.com/WizisCool/oh-my-cpa) by WizisCool (MIT, icon from its repository).
This repository is an unofficial Unraid packaging, MIT licensed.
