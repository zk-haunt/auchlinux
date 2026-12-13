#!/usr/bin/env bash
# =============================================================================
#  System hardening: firewall (ufw), kernel settings, coredumps off, removable
#  media options, unused modules blocked, auditd (and a journal copy), ClamAV's
#  daily update, time sync, /boot root-only, fwupd metadata, informant check.
#  Installs assets/etc/ to /etc (apply-config only handles ~/.config).
#
#     ./scripts/install/harden-system.sh    as yourself; asks for sudo; safe to re-run
# =============================================================================
set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/../.." && pwd)"
ETC="$REPO_DIR/assets/etc"

BLUE='\033[0;34m'; YELLOW='\033[1;33m'; NC='\033[0m'
info() { echo -e "${BLUE}[+] $*${NC}"; }
warn() { echo -e "${YELLOW}[!] $*${NC}"; }

# as you: the informant check needs your user
if [[ $EUID -eq 0 ]]; then
    echo "Run this as yourself, not root: it asks for sudo where needed." >&2
    exit 1
fi

info "Applying system hardening (firewall, sysctl, coredumps, removable media, auditd, ClamAV updates)..."

# ── sysctl ────────────────────────────────────────────────────────────────
# kernel and network settings (linux-hardened would break v4l2loopback, cost FPS)
if [[ -f "$ETC/sysctl.d/99-hardening.conf" ]]; then
    sudo install -Dm644 "$ETC/sysctl.d/99-hardening.conf" /etc/sysctl.d/99-hardening.conf
    sudo sysctl --system >/dev/null 2>&1 \
        && info "  sysctl: 99-hardening.conf applied" \
        || warn "  sysctl --system reported errors"
fi

# ── coredumps ─────────────────────────────────────────────────────────────
# a core dump holds whatever was in memory (an unlocked KeePassXC database):
# keep the crash record, drop the core
if [[ -f "$ETC/systemd/coredump.conf.d/disable.conf" ]]; then
    sudo install -Dm644 "$ETC/systemd/coredump.conf.d/disable.conf" \
        /etc/systemd/coredump.conf.d/disable.conf
    sudo systemctl daemon-reload
    info "  coredumps: disabled (Storage=none)"
fi

# ── removable media ───────────────────────────────────────────────────────
# USB sticks and SD cards: nosuid,nodev,noexec (not /tmp: makepkg builds there)
if [[ -f "$ETC/udisks2/mount_options.conf" ]]; then
    sudo install -Dm644 "$ETC/udisks2/mount_options.conf" /etc/udisks2/mount_options.conf
    sudo systemctl restart udisks2 2>/dev/null || true
    info "  udisks2: removable media mounted nosuid,nodev,noexec"
fi

# ── kernel modules ────────────────────────────────────────────────────────
# rare network protocols any user could load, and FireWire (reasons in the file)
if [[ -f "$ETC/modprobe.d/50-auchlinux-blacklist.conf" ]]; then
    sudo install -Dm644 "$ETC/modprobe.d/50-auchlinux-blacklist.conf" \
        /etc/modprobe.d/50-auchlinux-blacklist.conf
    info "  modules: sctp, rds, tipc and firewire blocked from loading"
fi

# ── auditd ────────────────────────────────────────────────────────────────
# enabled and given rules (empty, it recorded nothing); a small set, see the file
if pacman -Qq audit &>/dev/null; then
    if [[ -f "$ETC/audit/rules.d/50-auchlinux.rules" ]]; then
        sudo install -Dm640 "$ETC/audit/rules.d/50-auchlinux.rules" \
            /etc/audit/rules.d/50-auchlinux.rules
        sudo mkdir -p /etc/pacman.d/hooks   # watched by the rules, so it must exist
    fi
    sudo systemctl enable --now auditd >/dev/null 2>&1 \
        && info "  auditd: enabled" \
        || warn "  auditd: could not enable"
    # apparmor after bpf in lsm= stops every audit rule loading
    _lsm="$(cat /sys/kernel/security/lsm 2>/dev/null || true)"
    if [[ ",$_lsm," == *",bpf,"*"apparmor,"* ]]; then
        warn "  auditd: the kernel lists bpf before apparmor ($_lsm); audit rules can't load."
        warn "          In the boot entry's lsm=, put apparmor before bpf, then reboot."
    fi
    # on failure, auditctl's own words
    if _out="$(sudo augenrules --load 2>&1)"; then
        info "  auditd: $(sudo auditctl -l 2>/dev/null | grep -vc '^No rules') rule(s) loaded"
    else
        warn "  auditd: loading rules reported an error:"
        printf '%s\n' "$_out" | tail -5 | sed 's/^/      /'
        echo "      Rules now loaded: $(sudo auditctl -l 2>/dev/null | grep -vc '^No rules') of $(grep -cE '^-[wa] ' "$ETC/audit/rules.d/50-auchlinux.rules")"
    fi
fi

# ── AppArmor's reports in the journal ────────────────────────────────────
# with auditd on, AppArmor's reports go only to the root-only audit.log; a
# journal copy keeps the AppArmor page working (journald takes it on restart)
if pacman -Qq audit &>/dev/null; then
    if ! systemctl is-active -q systemd-journald-audit.socket; then
        sudo systemctl enable --now systemd-journald-audit.socket >/dev/null 2>&1 \
            && sudo systemctl restart systemd-journald \
            && info "  journald: keeps a copy of the audit records (AppArmor's reports)" \
            || warn "  journald: could not turn on its audit socket"
    else
        info "  journald: keeps a copy of the audit records"
    fi
fi

# ── ClamAV's signatures ──────────────────────────────────────────────────
# the Virus scan tool's signatures, updated once a day by ClamAV's own timer (not
# if its freshclam daemon already runs). No real-time scanning (~1 GB in memory);
# extra signature sources (Sanesecurity, URLhaus) need the AUR: not added.
if pacman -Qq clamav &>/dev/null; then
    if systemctl is-enabled -q clamav-freshclam.service 2>/dev/null; then
        info "  clamav: signatures kept up to date by the freshclam daemon"
    else
        sudo systemctl enable --now clamav-freshclam-once.timer >/dev/null 2>&1 \
            && info "  clamav: signatures updated once a day (clamav-freshclam-once.timer)" \
            || warn "  clamav: could not enable the daily signature update"
        # a database older than a day (or none yet): update now, in the background
        if [[ -z $(find /var/lib/clamav -maxdepth 1 -name 'daily.c[lv]d' -mtime -1 2>/dev/null) ]]; then
            sudo systemctl start --no-block clamav-freshclam-once.service \
                && info "  clamav: updating the signatures now"
        fi
    fi
    info "  clamav: extra signatures (Sanesecurity, URLhaus via clamav-unofficial-sigs or fangfrisch, AUR) not added"
fi

# ── time sync ─────────────────────────────────────────────────────────────
# time sync (a wrong clock breaks TLS, DNSSEC and 2FA codes)
sudo timedatectl set-ntp true \
    && info "  time: NTP sync on (systemd-timesyncd)" \
    || warn "  time: could not enable NTP"

# ── /boot permissions ─────────────────────────────────────────────────────
# genfstab mounts the ESP with masks 0022, so anyone can read systemd-boot's
# random seed and the kernels: 0077 makes it root-only. vfat needs a remount; if
# /boot is busy (or another mount namespace holds it), the next boot applies it.
boot_masks_now() {
    if findmnt -no OPTIONS /boot 2>/dev/null | grep -q 'fmask=0077'; then
        info "  /boot: root-only (fmask/dmask 0077)"
    else
        info "  /boot: fstab is set to root-only; takes effect at the next reboot"
    fi
}
FSTAB_BOOT_RE='^[^#[:space:]]+[[:space:]]+/boot[[:space:]]+vfat[[:space:]]'
if grep -qE "${FSTAB_BOOT_RE}.*fmask=0022" /etc/fstab; then
    sudo cp -p /etc/fstab /etc/fstab.pre-auchlinux
    sudo sed -i -E "\%${FSTAB_BOOT_RE}% { s/fmask=0022/fmask=0077/; s/dmask=0022/dmask=0077/ }" /etc/fstab
    if ! sudo findmnt --verify --tab-file /etc/fstab >/dev/null 2>&1; then
        sudo cp -p /etc/fstab.pre-auchlinux /etc/fstab
        warn "  /boot: fstab failed verification after the edit; restored, nothing changed"
    else
        sudo systemctl daemon-reload
        if sudo umount /boot 2>/dev/null; then
            if sudo mount /boot; then
                boot_masks_now   # what the live mount has
            else
                # never leave /boot unmounted (a kernel update would land beside it)
                sudo cp -p /etc/fstab.pre-auchlinux /etc/fstab
                sudo systemctl daemon-reload
                sudo mount /boot
                warn "  /boot: remount failed; fstab restored and /boot remounted as before"
            fi
        else
            info "  /boot: fstab updated; /boot is busy, so root-only applies at the next boot"
        fi
    fi
elif grep -qE "${FSTAB_BOOT_RE}.*fmask=0077" /etc/fstab; then
    boot_masks_now
fi

# ── fwupd: firmware metadata ─────────────────────────────────────────────
# only fetches LVFS's catalogue and matches it locally; flashing stays manual
# (fwupdmgr get-updates, fwupdmgr update)
if pacman -Qq fwupd &>/dev/null; then
    sudo systemctl enable --now fwupd-refresh.timer >/dev/null 2>&1 \
        && sudo systemctl start --no-block fwupd-refresh.service \
        && info "  fwupd: metadata refresh timer enabled" \
        || warn "  fwupd: could not enable fwupd-refresh.timer"
fi

# ── informant: stay OUT of its group ─────────────────────────────────────
# its group can write a pickle the pacman hook loads as root: being in it is a
# passwordless path to root
if pacman -Qq informant &>/dev/null; then
    if [[ " $(id -nG "$USER") " == *" informant "* ]]; then
        warn "  informant: $USER is in the 'informant' group: that is a"
        echo "      passwordless path to root (see the comment above this check)."
        echo "      Remove it: sudo gpasswd -d $USER informant"
    else
        info "  informant: news gate active; read news with: sudo informant read"
    fi
fi

# ── firewall: ufw ─────────────────────────────────────────────────────────
# ufw's own rules cover loopback, established, ICMP/ICMPv6 and DHCP; only these open:
UFW_ALLOW=(
    "53317/tcp"   # LocalSend: transfers
    "53317/udp"   # LocalSend: discovery (without it you never show up)
)
if pacman -Qq ufw &>/dev/null; then
    # one firewall manager only
    sudo systemctl disable --now nftables >/dev/null 2>&1 || true

    sudo ufw --force default deny incoming >/dev/null
    sudo ufw --force default allow outgoing >/dev/null
    for _port in "${UFW_ALLOW[@]}"; do
        info "  ufw: allow $_port"
        sudo ufw allow "$_port" >/dev/null
    done

    # IPv6 on, or neighbour discovery breaks (it looks like a dead network)
    sudo sed -i 's/^IPV6=.*/IPV6=yes/' /etc/default/ufw 2>/dev/null || true

    # ufw reapplies its own sysctl file at start (strict rp_filter), overriding
    # 99-hardening.conf (loose rp_filter for split-tunnel WireGuard): blank it
    sudo sed -i 's|^IPT_SYSCTL=.*|IPT_SYSCTL=|' /etc/default/ufw 2>/dev/null || true

    sudo systemctl enable --now ufw >/dev/null 2>&1
    sudo ufw --force enable >/dev/null
    # ours again over anything ufw applied
    sudo sysctl --system >/dev/null 2>&1 || true
    info "  ufw: default deny incoming, allow outgoing"
    sudo ufw status verbose 2>/dev/null | sed 's/^/      /'
fi

# Not automated, on purpose: AppArmor (a boot entry edit, then tuning), Secure
# Boot and TPM, firmware updates and Lynis audits (by hand). Lynis ideas not
# taken: separate partitions, USB storage off (the USB backup needs it),
# root-only compilers, password ageing, a login banner, remote logs, AIDE.
