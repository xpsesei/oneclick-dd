#!/usr/bin/env bash
# OneClick DD - official images only. Erases the whole target disk.
set -Eeuo pipefail
VERSION="1.0.0"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CATALOG="${DD_CATALOG:-$SCRIPT_DIR/catalog.tsv}"
OS_ID=""; DISK=""; DRY_RUN=0; YES=0; ALLOW_RUNNING=0; SSH_KEY=""; CUSTOM_URL=""; CUSTOM_FORMAT=""; OUT_DIR="${DD_OUT_DIR:-/var/tmp/oneclick-dd}"
# Only vendor domains are accepted, including for --custom-url.
ALLOWED_HOSTS="cloud.debian.org cloud-images.ubuntu.com dl.rockylinux.org download.rockylinux.org repo.almalinux.org go.microsoft.com download.microsoft.com software-static.download.prss.microsoft.com"
die(){ echo "ERROR: $*" >&2; exit 1; }
warn(){ echo "WARNING: $*" >&2; }
usage(){ cat <<'EOF'
OneClick DD (official images only)
Usage:
  sudo bash dd.sh                 Interactive menu
  sudo bash dd.sh --list
  sudo bash dd.sh --os debian13 --disk /dev/sda --ssh-key ~/.ssh/id_ed25519.pub
  sudo bash dd.sh --os win2025    Download official Microsoft evaluation ISO only
  sudo bash dd.sh --custom-url https://go.microsoft.com/... --format vhdx --disk /dev/sda

Options:
  --os ID              Catalog id (see --list)
  --disk DEV           Whole disk, e.g. /dev/sda /dev/vda /dev/nvme0n1 (never a partition)
  --ssh-key FILE       Public key injected for root (Linux)
  --custom-url URL     Official-vendor URL only (allowlisted domains)
  --format FMT         qcow2|vhdx|vhd|raw|iso (required with --custom-url)
  --dry-run            Print plan, download/write nothing
  --allow-running-disk Experimental: target contains the running root filesystem
  --yes                Skip prompts EXCEPT the typed ERASE confirmation
  -h, --help

Safety: run from rescue/live system when possible. The target disk is fully erased.
No third-party/modified Windows images, no default passwords, no activation bypass.
EOF
}
while [ $# -gt 0 ]; do case "$1" in
  --list) OS_ID="__list"; shift;; --os) OS_ID="${2:?}"; shift 2;; --disk) DISK="${2:?}"; shift 2;;
  --ssh-key) SSH_KEY="${2:?}"; shift 2;; --custom-url) CUSTOM_URL="${2:?}"; shift 2;;
  --format) CUSTOM_FORMAT="${2:?}"; shift 2;; --dry-run) DRY_RUN=1; shift;;
  --allow-running-disk) ALLOW_RUNNING=1; shift;; --yes) YES=1; shift;; -h|--help) usage; exit 0;;
  *) die "unknown option: $1";;
esac; done
[ -f "$CATALOG" ] || die "catalog not found: $CATALOG (keep dd.sh and catalog.tsv together)"
catalog_rows(){ grep -v '^#' "$CATALOG" | grep -v '^$'; }
if [ "$OS_ID" = "__list" ]; then printf '%-12s %-42s %-6s %s\n' ID NAME TYPE NOTES; catalog_rows | while IFS='|' read -r id name type url sum algo notes; do printf '%-12s %-42s %-6s %s\n' "$id" "$name" "$type" "$notes"; done; exit 0; fi
host_of(){ printf '%s' "$1" | sed -E 's#^[a-z]+://([^/@]+@)?([^/:]+).*#\2#'; }
check_host(){ local h; h="$(host_of "$1")"; case " $ALLOWED_HOSTS " in *" $h "*) ;; *) die "host not allowlisted (official images only): $h";; esac; }
if [ -n "$CUSTOM_URL" ]; then
  [ -n "$CUSTOM_FORMAT" ] || die "--format required with --custom-url"
  check_host "$CUSTOM_URL"; NAME="Custom official image"; TYPE="$CUSTOM_FORMAT"; URL="$CUSTOM_URL"; SUM_URL=""; ALGO="sha256"
else
  if [ -z "$OS_ID" ]; then
    echo "OneClick DD v$VERSION - official images only"; i=0
    catalog_rows | while IFS='|' read -r id name type _; do i=$((i+1)); printf '%2d) %-12s %s [%s]\n' "$i" "$id" "$name" "$type"; done
    read -rp "Select number or id: " sel
    if printf '%s' "$sel" | grep -Eq '^[0-9]+$'; then OS_ID="$(catalog_rows | sed -n "${sel}p" | cut -d'|' -f1)"; else OS_ID="$sel"; fi
    [ -n "$OS_ID" ] || die "no selection"
  fi
  row="$(catalog_rows | awk -F'|' -v id="$OS_ID" '$1==id{print;exit}')"
  [ -n "$row" ] || die "unknown --os $OS_ID (try --list)"
  IFS='|' read -r _id NAME TYPE URL SUM_URL ALGO _notes <<<"$row"; check_host "$URL"
fi
echo "Selected: $NAME [$TYPE]"; echo "Source:   $URL"
if [ "$TYPE" = "iso" ]; then
  echo "Windows ISO cannot be raw-DD'd to a hard disk and boot reliably."
  echo "This downloads the official Microsoft evaluation ISO; mount it via your provider's ISO/VNC console or write it to USB."
  echo "Evaluation licensing applies (Server: 180 days). No activation bypass is included."
  [ "$DRY_RUN" = 1 ] && { echo "[dry-run] would download to $OUT_DIR/"; exit 0; }
  mkdir -p "$OUT_DIR"; f="$OUT_DIR/${OS_ID:-windows}.iso"
  curl -fL --retry 3 -o "$f.part" "$URL" && mv "$f.part" "$f"
  sha256sum "$f"; echo "Saved: $f"; exit 0
fi
[ -n "$DISK" ] || { lsblk -d -o NAME,SIZE,MODEL,TYPE 2>/dev/null || true; read -rp "Target whole disk (e.g. /dev/vda): " DISK; }
case "$DISK" in /dev/*) ;; *) die "disk must be /dev/...";; esac
# Refuse partitions: nvme0n1p1, sda1, vda2 ...
if printf '%s' "$DISK" | grep -Eq '(/dev/(sd|vd|xvd|hd)[a-z]+[0-9]+|/dev/nvme[0-9]+n[0-9]+p[0-9]+|/dev/mmcblk[0-9]+p[0-9]+)$'; then die "$DISK looks like a partition; give the whole disk"; fi
if [ "$DRY_RUN" = 1 ]; then echo "[dry-run] would verify checksum, convert $TYPE->raw, ERASE $DISK, inject SSH key/root password, sync."; exit 0; fi
[ "$(id -u)" = 0 ] || die "run as root (sudo)"
[ "$(uname -m)" = "x86_64" ] || die "catalog images are x86_64; this machine is $(uname -m)"
[ -b "$DISK" ] || die "not a block device: $DISK"
for c in curl lsblk blockdev qemu-img sha256sum sha512sum partprobe mount umount; do command -v "$c" >/dev/null || die "missing dependency: $c (install curl qemu-utils util-linux)"; done
root_src="$(findmnt -no SOURCE / 2>/dev/null || true)"; root_disk=""
if [ -n "$root_src" ]; then pk="$(lsblk -no PKNAME "$root_src" 2>/dev/null | head -1 || true)"; [ -n "$pk" ] && root_disk="/dev/$pk"; fi
echo "--- Target disk ---"; lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINTS,MODEL "$DISK" || true
echo "Running root: ${root_src:-unknown} (disk: ${root_disk:-unknown})"
if [ "$DISK" = "$root_disk" ] && [ "$ALLOW_RUNNING" != 1 ]; then
  die "target contains the running system. Boot rescue/live mode, or re-run with --allow-running-disk (experimental, no credential injection)."
fi
if lsblk -no MOUNTPOINTS "$DISK" | grep -q '[^[:space:]]' && [ "$ALLOW_RUNNING" != 1 ]; then die "target has mounted filesystems; unmount or use rescue mode"; fi
mkdir -p "$OUT_DIR"; work="$(mktemp -d "$OUT_DIR/work.XXXXXX")"; trap 'rm -rf "$work"' EXIT
img="$work/image.$TYPE"
echo "Downloading..."; curl -fL --retry 3 -o "$img" "$URL"
if [ -n "${SUM_URL:-}" ]; then
  echo "Verifying $ALGO against official checksum file..."
  curl -fsSL -o "$work/SUMS" "$SUM_URL"
  base="$(basename "${URL%%\?*}")"
  expected="$(awk -v b="$base" '{n=$NF; gsub(/[()]/,"",n); if(n==b) print $1; if($0 ~ ("\\(" b "\\)")) {print $NF}}' "$work/SUMS" | grep -E '^[0-9a-fA-F]{64,128}$' | head -1 || true)"
  [ -n "$expected" ] || die "checksum entry for $base not found; refusing unverified image"
  actual="$("${ALGO}sum" "$img" | awk '{print $1}')"
  [ "$(printf '%s' "$expected" | tr A-F a-f)" = "$(printf '%s' "$actual" | tr A-F a-f)" ] || die "checksum mismatch; refusing to write"
  echo "Checksum OK."
else warn "no official checksum published for this image; computed: $(sha256sum "$img")"; fi
vsize="$(qemu-img info --output=json "$img" | sed -n 's/.*"virtual-size": *\([0-9]*\).*/\1/p' | head -1)"
dsize="$(blockdev --getsize64 "$DISK")"
[ -n "$vsize" ] && [ "$dsize" -ge "$vsize" ] || die "disk too small: disk=$dsize image_virtual=${vsize:-unknown}"
echo; echo "!!! ALL DATA ON $DISK WILL BE PERMANENTLY ERASED !!!"
echo "Install: $NAME  ->  $DISK ($dsize bytes)"
read -rp "Type exactly: ERASE $DISK : " confirm
[ "$confirm" = "ERASE $DISK" ] || die "confirmation mismatch; aborted, nothing written"
if [ "$YES" != 1 ]; then read -rp "Last chance. Type YES to write now: " c2; [ "$c2" = "YES" ] || die "aborted, nothing written"; fi
# Credentials for Linux (never a default password)
ROOT_PASS=""
if [ "$ALLOW_RUNNING" != 1 ]; then
  if [ -z "$SSH_KEY" ]; then read -rp "SSH public key file for root (blank = password only): " SSH_KEY || true; fi
  [ -z "$SSH_KEY" ] || [ -f "$SSH_KEY" ] || die "ssh key file not found: $SSH_KEY"
  while :; do read -rsp "Set root password for new system (min 10 chars, blank only if SSH key given): " ROOT_PASS; echo
    if [ -z "$ROOT_PASS" ] && [ -n "$SSH_KEY" ]; then break; fi
    [ "${#ROOT_PASS}" -ge 10 ] && break; echo "Too short."
  done
fi
echo "Writing raw image to $DISK (do not power off)..."
# Stream convert directly to disk; sync at end.
qemu-img convert -f "$TYPE" -O raw "$img" "$DISK"
sync; partprobe "$DISK" || true; sleep 2
if [ "$ALLOW_RUNNING" = 1 ]; then
  warn "running-disk mode: credential injection skipped; cloud image may have no login. Rebooting via SysRq in 5s (Ctrl-C to cancel)."
  sleep 5; sync; echo s > /proc/sysrq-trigger; echo u > /proc/sysrq-trigger; echo b > /proc/sysrq-trigger; exit 0
fi
# Inject credentials into the largest Linux root partition.
part="$(lsblk -lnpo NAME,SIZE,FSTYPE "$DISK" | awk '$3 ~ /ext[234]|xfs|btrfs/ {print}' | sort -k2 -h | tail -1 | awk '{print $1}')"
[ -n "$part" ] || die "written, but no Linux root partition found to inject credentials; use provider console/rescue to set password"
mnt="$work/mnt"; mkdir -p "$mnt"; mount "$part" "$mnt"
cleanup_mnt(){ umount "$mnt" 2>/dev/null || true; }; trap 'cleanup_mnt; rm -rf "$work"' EXIT
if [ -n "$ROOT_PASS" ]; then
  if chpasswd -R "$mnt" <<<"root:$ROOT_PASS" 2>/dev/null; then :; else
    hash="$(openssl passwd -6 "$ROOT_PASS")"; sed -i "s#^root:[^:]*:#root:$hash:#" "$mnt/etc/shadow"
  fi
fi
if [ -n "$SSH_KEY" ]; then mkdir -p "$mnt/root/.ssh"; cat "$SSH_KEY" >> "$mnt/root/.ssh/authorized_keys"; chmod 700 "$mnt/root/.ssh"; chmod 600 "$mnt/root/.ssh/authorized_keys"; fi
# Allow root SSH login with key (and password only if one was set); cloud-init must not lock it again.
mkdir -p "$mnt/etc/ssh/sshd_config.d" "$mnt/etc/cloud/cloud.cfg.d"
printf 'PermitRootLogin %s\nPasswordAuthentication %s\n' "$([ -n "$ROOT_PASS" ] && echo yes || echo prohibit-password)" "$([ -n "$ROOT_PASS" ] && echo yes || echo no)" > "$mnt/etc/ssh/sshd_config.d/99-oneclick-dd.conf"
printf 'disable_root: false\nssh_pwauth: %s\n' "$([ -n "$ROOT_PASS" ] && echo true || echo false)" > "$mnt/etc/cloud/cloud.cfg.d/99-oneclick-dd.cfg"
sync; cleanup_mnt; trap 'rm -rf "$work"' EXIT
echo "Done. $NAME written to $DISK. Reboot / detach rescue mode, then SSH as root."
echo "First boot may take a few minutes (cloud-init growpart/resize)."
