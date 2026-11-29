#!/bin/bash
# One-shot installer for CLIProxyAPI + Oh My CPA on Unraid.
#
# Generates the keys, fills the two templates from this repository, saves them as
# Unraid user templates (my-*.xml) and creates the containers with dockerMan's own
# command builder, so both apps then behave exactly like apps added from the
# Docker tab (Edit, Update, Autostart, logs...).
#
# Usage (on the Unraid server, as root):
#   bash install.sh [--network NAME] [--tz ZONE] [--cpa-port N] [--omc-port N]
#                   [--templates DIR|URL] [--force]
set -euo pipefail

NETWORK="cpa-net"
TZ_VALUE="$(readlink /etc/localtime 2>/dev/null | sed 's#.*/zoneinfo/##')"
TZ_VALUE="${TZ_VALUE:-Etc/UTC}"
CPA_PORT=8317
OMC_PORT=8318
SRC="https://raw.githubusercontent.com/nguyentrunghieu98/unraid-cliproxyapi/main/templates"
FORCE=0

while [ $# -gt 0 ]; do
  case "$1" in
    --network) NETWORK="$2"; shift 2 ;;
    --tz) TZ_VALUE="$2"; shift 2 ;;
    --cpa-port) CPA_PORT="$2"; shift 2 ;;
    --omc-port) OMC_PORT="$2"; shift 2 ;;
    --templates) SRC="$2"; shift 2 ;;
    --force) FORCE=1; shift ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

[ "$(id -u)" = 0 ] || { echo "Run as root on the Unraid server." >&2; exit 1; }
DM=/usr/local/emhttp/plugins/dynamix.docker.manager
[ -x "$DM/scripts/rebuild_container" ] || { echo "dockerMan not found: is this Unraid?" >&2; exit 1; }

TPL_DIR=/boot/config/plugins/dockerMan/templates-user
CPA_TPL="$TPL_DIR/my-CLIProxyAPI.xml"
OMC_TPL="$TPL_DIR/my-Oh-My-CPA.xml"
CPA_DATA=/mnt/user/appdata/cli-proxy-api
OMC_DATA=/mnt/user/appdata/oh-my-cpa
KEYS_DIR=/boot/config/plugins/unraid-cliproxyapi
KEYS_FILE="$KEYS_DIR/keys.env"

if [ $FORCE = 0 ]; then
  for f in "$CPA_TPL" "$OMC_TPL"; do
    [ -e "$f" ] && { echo "$f already exists. Edit the apps from the Docker tab, or rerun with --force." >&2; exit 1; }
  done
  for c in CLIProxyAPI Oh-My-CPA; do
    docker inspect "$c" >/dev/null 2>&1 && { echo "Container $c already exists. Rerun with --force to recreate it." >&2; exit 1; }
  done
fi

for p in "$CPA_PORT" "$OMC_PORT"; do
  if ss -ltnH "sport = :$p" | grep -q . && ! docker port CLIProxyAPI 2>/dev/null | grep -q ":$p$" \
     && ! docker port Oh-My-CPA 2>/dev/null | grep -q ":$p$"; then
    echo "Host port $p is already in use. Pick another with --cpa-port / --omc-port." >&2; exit 1
  fi
done

work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
fetch() {
  if [ -d "$SRC" ]; then cp "$SRC/$1" "$work/$1"; else curl -fsSL "$SRC/$1" -o "$work/$1"; fi
}
fetch cliproxyapi.xml
fetch oh-my-cpa.xml

# Keys: reuse the saved ones so a --force reinstall never changes OMC's master key.
mkdir -p "$CPA_DATA" "$OMC_DATA" "$KEYS_DIR"
if [ -s "$KEYS_FILE" ]; then
  # shellcheck disable=SC1090
  . "$KEYS_FILE"
  echo "Reusing keys from $KEYS_FILE"
else
  CPA_MANAGEMENT_KEY="$(openssl rand -hex 24)"
  CPA_API_KEY="sk-$(openssl rand -hex 24)"
  OMCPA_MASTER_KEY="$(openssl rand -hex 32)"
  umask 077
  printf 'CPA_MANAGEMENT_KEY=%s\nCPA_API_KEY=%s\nOMCPA_MASTER_KEY=%s\n' \
    "$CPA_MANAGEMENT_KEY" "$CPA_API_KEY" "$OMCPA_MASTER_KEY" > "$KEYS_FILE"
  umask 022
fi
chmod 600 "$KEYS_FILE"
chown -R 99:100 "$OMC_DATA"

if [ "$NETWORK" != bridge ] && ! docker network inspect "$NETWORK" >/dev/null 2>&1; then
  echo "Creating Docker network $NETWORK"
  docker network create "$NETWORK" >/dev/null
fi
if [ "$NETWORK" = bridge ]; then
  HOST_IP="$(ip -4 -o addr show br0 2>/dev/null | awk '{print $4}' | cut -d/ -f1)"
  HOST_IP="${HOST_IP:-$(hostname -I | awk '{print $1}')}"
  CPA_URL="http://$HOST_IP:$CPA_PORT"
else
  CPA_URL="http://CLIProxyAPI:8317"
fi

# Fill the templates. Targets identify each <Config>; the element text is its value.
fill() {
  php -r '
    [$_, $in, $out, $net] = $argv;
    $x = simplexml_load_file($in) or exit(1);
    $x->Network = $net;
    $x->DateInstalled = time();
    foreach (array_slice($argv, 4) as $pair) {
      [$target, $value] = explode("=", $pair, 2);
      foreach ($x->Config as $c) if ((string)$c["Target"] === $target) $c[0] = $value;
    }
    $d = new DOMDocument("1.0"); $d->preserveWhiteSpace = false; $d->formatOutput = true;
    $d->loadXML($x->asXML()); $d->save($out);
  ' -- "$@"
}
fill "$work/cliproxyapi.xml" "$CPA_TPL" "$NETWORK" \
  "8317=$CPA_PORT" "MANAGEMENT_PASSWORD=$CPA_MANAGEMENT_KEY" "CPA_API_KEY=$CPA_API_KEY" "TZ=$TZ_VALUE"
fill "$work/oh-my-cpa.xml" "$OMC_TPL" "$NETWORK" \
  "8080=$OMC_PORT" "OMCPA_CPA_BASE_URL=$CPA_URL" "OMCPA_CPA_MANAGEMENT_KEY=$CPA_MANAGEMENT_KEY" \
  "OMCPA_MASTER_KEY=$OMCPA_MASTER_KEY" "TZ=$TZ_VALUE"

# Autostart with the Docker service; rebuild_container stops containers that are not listed.
AUTOSTART=/var/lib/docker/unraid-autostart
touch "$AUTOSTART"
for c in CLIProxyAPI Oh-My-CPA; do
  grep -q "^$c\( \|$\)" "$AUTOSTART" || echo "$c" >> "$AUTOSTART"
done

for c in CLIProxyAPI Oh-My-CPA; do
  echo "Creating container $c"
  "$DM/scripts/rebuild_container" "$c"
done

echo -n "Waiting for CLIProxyAPI"
for _ in $(seq 1 30); do
  [ "$(docker inspect -f '{{.State.Health.Status}}' CLIProxyAPI 2>/dev/null)" = healthy ] && break
  echo -n .; sleep 2
done
echo

IP="$(ip -4 -o addr show br0 2>/dev/null | awk '{print $4}' | cut -d/ -f1)"
cat <<EOF

Done.
  Oh My CPA console : http://${IP:-UNRAID_IP}:$OMC_PORT/
  Sign-in password  : the CPA_MANAGEMENT_KEY below
  Client endpoint   : http://${IP:-UNRAID_IP}:$CPA_PORT/v1   (Bearer CPA_API_KEY)

Keys are saved in $KEYS_FILE (on the flash drive, included in flash backups).
Back it up together with
$CPA_DATA and $OMC_DATA. Losing OMCPA_MASTER_KEY makes OMC's stored secrets unreadable.
EOF
cat "$KEYS_FILE"
