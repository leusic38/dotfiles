#!/usr/bin/env bash
# Installe Arch Linux (UEFI, systemd-boot, LUKS2 + LVM) puis l'environnement dusk.
# À lancer en root depuis l'ISO Arch. EFFACE le disque choisi.
#
#   ./install.sh                   pose les questions
#   ./install.sh --answers FICHIER lit les réponses dans un fichier (tests en VM)
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
LOG=/tmp/arch-install.log
TARGET=/mnt
VG=vg
MAP=cryptarch
TZONE=Europe/Paris
SHARE=/usr/local/share/arch-installer

# Réponses : DISK HOSTNAME_ USERNAME_ USERPASS LUKSPASS OPT_APPS OPT_VIRT OPT_PRINT
#            (tests) SKIP_AUR CACHE_SERVER DOTFILES_URL EXTRA_CMDLINE
DISK='' HOSTNAME_='' USERNAME_='' USERPASS='' LUKSPASS=''
OPT_APPS='' OPT_VIRT='' OPT_PRINT='' SKIP_AUR='' AUR_NOW='' CACHE_SERVER='' DOTFILES_URL='' EXTRA_CMDLINE='' UNATTENDED=0

say()  { printf '\n\e[1;34m==> %s\e[0m\n' "$*"; }
warn() { printf '\e[1;33m  ! %s\e[0m\n' "$*"; }
die()  { printf '\e[1;31mERREUR : %s\e[0m\n' "$*" >&2; exit 1; }
list() { grep -hvE '^[[:space:]]*(#|$)' "$@"; }
# Tests en VM : CACHE_SERVER (fichier de réponses) pointe vers le cache pacman
# de la machine hôte. pacman l'essaie avant les miroirs, puis le retire à la fin.
cache_on()  { [ -z "$CACHE_SERVER" ] || sed -i "/^\[\(core\|extra\|multilib\)\]\$/a CacheServer = $CACHE_SERVER" "$1"; }
cache_off() { [ -z "$CACHE_SERVER" ] || sed -i "\#^CacheServer = $CACHE_SERVER\$#d" "$1"; }
trap 'printf "\n\e[1;31mÉchec ligne %s. Journal : %s\e[0m\n" "$LINENO" "$LOG" >&2' ERR

if [ "${1:-}" = --answers ]; then
    [ -r "${2:-}" ] || die "fichier de réponses illisible"
    # shellcheck disable=SC1090
    . "$2"
    UNATTENDED=1
fi

# --- vérifications ---------------------------------------------------------
[ "$(id -u)" -eq 0 ] || die "à lancer en root"
[ -d /sys/firmware/efi/efivars ] || die "démarrage UEFI requis (désactive le mode Legacy/CSM)"
command -v pacstrap >/dev/null || die "à lancer depuis l'ISO Arch"
! mountpoint -q "$TARGET" || die "$TARGET est déjà monté"
[ ! -e "/dev/mapper/$MAP" ] || die "/dev/mapper/$MAP est déjà ouvert (redémarre l'ISO)"

online() { curl -fsS --max-time 10 -o /dev/null https://archlinux.org/; }
connect() {
    online && return
    [ "$UNATTENDED" = 0 ] || die "pas de réseau"
    command -v iwctl >/dev/null || die "pas de réseau"
    local dev ssid
    rfkill unblock wifi 2>/dev/null || true
    dev=$(for d in /sys/class/net/*/wireless; do [ -e "$d" ] && basename "$(dirname "$d")"; done | head -n1)
    [ -n "$dev" ] || die "pas de réseau et aucune carte Wi-Fi détectée"
    until online; do
        iwctl station "$dev" scan || true
        sleep 3
        iwctl station "$dev" get-networks || true
        read -rp "Réseau Wi-Fi (vide pour abandonner) : " ssid
        [ -n "$ssid" ] || die "pas de réseau"
        iwctl station "$dev" connect "$ssid" || warn "connexion refusée"
        sleep 5
    done
}

# --- questions -------------------------------------------------------------
ask() { # variable, question, défaut
    local reply
    [ -z "${!1}" ] || return 0
    read -rp "$2${3:+ [$3]} : " reply
    printf -v "$1" '%s' "${reply:-${3:-}}"
}
ask_secret() { # variable, question
    local a b
    [ -z "${!1}" ] || return 0
    while :; do
        read -rsp "$2 : " a; echo
        read -rsp "Encore une fois : " b; echo
        if [ -z "$a" ]; then warn "ne peut pas être vide"
        elif [ "$a" != "$b" ]; then warn "les deux saisies diffèrent"
        else printf -v "$1" '%s' "$a"; return 0; fi
    done
}
ask_yes() { # variable, question
    local reply
    [ -z "${!1}" ] || return 0
    read -rp "$2 [o/N] : " reply
    case $reply in [oOyY]*) printf -v "$1" 1 ;; *) printf -v "$1" 0 ;; esac
}

say "Réseau"
connect
echo "  connecté"
timedatectl set-ntp true || true

say "Disque"
# Le support de l'ISO est exclu de la liste.
iso_part=$(findmnt -nro SOURCE /run/archiso/bootmnt 2>/dev/null || true)
iso_disk=''
[ -z "$iso_part" ] || iso_disk=$(lsblk -nro PKNAME "$iso_part" 2>/dev/null | head -n1)
mapfile -t disks < <(lsblk -dpnro NAME,TYPE,RO,SIZE | awk '$2=="disk" && $3==0 && $4!="0B" {print $1}' \
    | grep -vE '/(zram|loop|fd)[0-9]' | grep -vx "/dev/${iso_disk:-aucun}" || true)
[ "${#disks[@]}" -gt 0 ] || die "aucun disque disponible"
lsblk -dpo NAME,SIZE,TRAN,MODEL "${disks[@]}"
ask DISK "Disque à effacer (ex. /dev/nvme0n1)"
printf '%s\n' "${disks[@]}" | grep -qx -- "$DISK" || die "disque refusé : $DISK"
[ "$(blockdev --getsize64 "$DISK")" -ge $((30 * 1024**3)) ] || die "il faut au moins 30 Go"

say "Machine et compte"
ask HOSTNAME_ "Nom de la machine" arch
[[ $HOSTNAME_ =~ ^[a-zA-Z0-9]([a-zA-Z0-9-]{0,62})$ ]] || die "nom de machine invalide"
ask USERNAME_ "Utilisateur" manu
[[ $USERNAME_ =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || die "nom d'utilisateur invalide"
[ "$USERNAME_" = manu ] || warn "/home/manu est écrit en dur dans dusk et quelques scripts : ils seront à adapter"
ask_secret USERPASS "Mot de passe de $USERNAME_"
echo "La phrase de chiffrement se tape au démarrage en clavier QWERTY US."
ask_secret LUKSPASS "Phrase de chiffrement du disque"
LC_ALL=C bash -c '[[ $1 != *[!\ -~]* ]]' _ "$LUKSPASS" || die "phrase de chiffrement : caractères ASCII uniquement"

say "Options"
ask_yes OPT_APPS  "LibreOffice, Obsidian, GIMP, DBeaver ?"
ask_yes OPT_VIRT  "Machines virtuelles (QEMU, virt-manager) ?"
ask_yes OPT_PRINT "Impression (CUPS) ?"
# Chrome, Brave, Slack, Deezer, phpactor… : ~0,5 Go à télécharger. Sur un
# forfait mobile, on peut les installer plus tard avec « arch-postinstall --aur ».
if [ -z "$SKIP_AUR" ]; then
    ask_yes AUR_NOW "Paquets AUR maintenant (Chrome, Brave, Slack, Deezer… ~0,5 Go) ?"
    SKIP_AUR=$((1 - AUR_NOW))
fi

echo
lsblk -po NAME,SIZE,FSTYPE,LABEL,MOUNTPOINTS "$DISK"
printf '\n\e[1;31mTOUT le contenu de %s va être effacé.\e[0m\n' "$DISK"
if [ "$UNATTENDED" = 0 ]; then
    read -rp "Retape $DISK pour confirmer : " confirm
    [ "$confirm" = "$DISK" ] || die "annulé, rien n'a été modifié"
fi

exec > >(tee -a "$LOG") 2>&1

# --- disque ----------------------------------------------------------------
say "Partitionnement de $DISK"
wipefs -af "$DISK"
sfdisk --wipe always --wipe-partitions always "$DISK" <<EOF
label: gpt
size=1GiB, type=uefi, name=ESP
type=linux, name=cryptarch
EOF
udevadm settle
mapfile -t parts < <(lsblk -lnpo NAME,TYPE "$DISK" | awk '$2=="part"{print $1}')
[ "${#parts[@]}" -eq 2 ] || die "partitions introuvables"
ESP=${parts[0]} CRYPT=${parts[1]}

say "Chiffrement"
printf %s "$LUKSPASS" | cryptsetup luksFormat --type luks2 --batch-mode --key-file=- "$CRYPT"
printf %s "$LUKSPASS" | cryptsetup open --allow-discards --persistent --key-file=- "$CRYPT" "$MAP"
LUKS_UUID=$(cryptsetup luksUUID "$CRYPT")

say "Volumes"
pvcreate -ff -y "/dev/mapper/$MAP"
vgcreate "$VG" "/dev/mapper/$MAP"
ram_g=$(awk '/MemTotal/{print int(($2+1048575)/1048576)}' /proc/meminfo)
disk_g=$(($(blockdev --getsize64 "/dev/mapper/$MAP") / 1024**3))
swap_g=$((ram_g < 16 ? ram_g : 16))
[ "$swap_g" -le $((disk_g / 10)) ] || swap_g=$((disk_g / 10))
[ "$swap_g" -ge 1 ] || swap_g=1
lvcreate -y -W y -L "${swap_g}G" -n swap "$VG"
if [ "$disk_g" -ge 150 ]; then
    root_g=$((disk_g / 4)); [ "$root_g" -le 100 ] || root_g=100
    lvcreate -y -W y -L "${root_g}G" -n root "$VG"
    lvcreate -y -W y -l 100%FREE -n home "$VG"
else
    lvcreate -y -W y -l 100%FREE -n root "$VG"   # petit disque : pas de /home séparé
fi
mkfs.fat -F32 -n ESP "$ESP"
mkfs.ext4 -qF "/dev/$VG/root"
mkswap "/dev/$VG/swap"
mount "/dev/$VG/root" "$TARGET"
mount --mkdir -o fmask=0077,dmask=0077 "$ESP" "$TARGET/boot"
if [ -e "/dev/$VG/home" ]; then
    mkfs.ext4 -qF "/dev/$VG/home"
    mount --mkdir "/dev/$VG/home" "$TARGET/home"
fi
swapon "/dev/$VG/swap"

# --- système ---------------------------------------------------------------
say "Matériel"
hw=()
case $(awk -F': ' '/vendor_id/{print $2; exit}' /proc/cpuinfo) in
    GenuineIntel) hw+=(intel-ucode) ;;
    AuthenticAMD) hw+=(amd-ucode) ;;
esac
gpu=$(lspci -nn | grep -E '\[03[0-9a-f]{2}\]' || true)
hw+=(mesa)
case $gpu in *\[8086:*) hw+=(vulkan-intel intel-media-driver) ;; esac
case $gpu in *\[1002:*) hw+=(vulkan-radeon) ;; esac
case $gpu in *\[10de:*)
    hw+=(nvidia-open-dkms nvidia-utils)
    warn "NVIDIA : pilote ouvert installé, il exige une carte GTX 16xx ou plus récente" ;;
esac
printf '  %s\n' "${hw[@]}"

say "Miroirs"
# Ceux de l'ISO sont pris au hasard et parfois très lents. pacstrap copie cette
# liste dans le système installé.
if timeout 90 reflector --country France --country Germany --country Italy --age 12 \
        --protocol https --sort rate --latest 10 --save /etc/pacman.d/mirrorlist.new 2>/dev/null \
        && grep -q '^Server' /etc/pacman.d/mirrorlist.new; then
    echo 'Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch' >> /etc/pacman.d/mirrorlist.new
    mv /etc/pacman.d/mirrorlist.new /etc/pacman.d/mirrorlist
    echo "  $(grep -c '^Server' /etc/pacman.d/mirrorlist) miroirs classés par débit"
else
    rm -f /etc/pacman.d/mirrorlist.new
    warn "reflector a échoué, liste de l'ISO conservée"
fi

say "Système de base"
# linux et le microcode sont installés ici ; l'initramfs est refait plus bas.
mapfile -t base < <(list "$HERE/packages/base.txt")
mkdir -p "$TARGET/etc"
cache_on /etc/pacman.conf
echo 'KEYMAP=us' > "$TARGET/etc/vconsole.conf"   # lu dès le premier initramfs
# Un miroir lent fait échouer pacstrap : on retente (les paquets déjà
# téléchargés restent en cache).
for try in 1 2 3 4 5; do
    pacstrap -K "$TARGET" "${base[@]}" "${hw[@]}" && break
    [ "$try" -lt 5 ] || die "téléchargement impossible, vérifie le réseau"
    warn "nouvel essai ($try/5) dans $((try * 15)) s"; sleep $((try * 15))
done
genfstab -U "$TARGET" >> "$TARGET/etc/fstab"

say "Configuration"
ln -sf "/usr/share/zoneinfo/$TZONE" "$TARGET/etc/localtime"
sed -i 's/^#\(fr_FR.UTF-8 UTF-8\)/\1/; s/^#\(en_US.UTF-8 UTF-8\)/\1/' "$TARGET/etc/locale.gen"
printf 'LANG=fr_FR.UTF-8\nLANGUAGE=fr_FR:en_US\nLC_COLLATE=C\n' > "$TARGET/etc/locale.conf"
echo "$HOSTNAME_" > "$TARGET/etc/hostname"
printf '127.0.0.1 localhost\n::1 localhost\n127.0.1.1 %s\n' "$HOSTNAME_" > "$TARGET/etc/hosts"
sed -i 's/^#Color/Color/' "$TARGET/etc/pacman.conf"
sed -i '/^#\[multilib\]/,/^#Include/ s/^#//' "$TARGET/etc/pacman.conf"
cache_on "$TARGET/etc/pacman.conf"
sed -i 's/^HOOKS=.*/HOOKS=(base systemd autodetect microcode modconf kms keyboard sd-vconsole block sd-encrypt lvm2 filesystems fsck)/' \
    "$TARGET/etc/mkinitcpio.conf"
arch-chroot "$TARGET" hwclock --systohc || warn "horloge matérielle non réglée"
arch-chroot "$TARGET" locale-gen
arch-chroot "$TARGET" mkinitcpio -P

say "Démarrage (systemd-boot)"
arch-chroot "$TARGET" bootctl install
mkdir -p "$TARGET/boot/loader/entries"
printf 'default arch.conf\ntimeout 3\neditor no\n' > "$TARGET/boot/loader/loader.conf"
cat > "$TARGET/boot/loader/entries/arch.conf" <<EOF
title   Arch Linux
linux   /vmlinuz-linux
initrd  /initramfs-linux.img
options rd.luks.name=$LUKS_UUID=$MAP root=/dev/$VG/root rw quiet loglevel=3 $EXTRA_CMDLINE
EOF
[ -s "$TARGET/boot/initramfs-linux.img" ] || die "initramfs absent"

say "Compte $USERNAME_"
arch-chroot "$TARGET" useradd -m -G wheel,video -s /bin/bash "$USERNAME_"
printf '%s:%s\n' "$USERNAME_" "$USERPASS" | arch-chroot "$TARGET" chpasswd
arch-chroot "$TARGET" passwd -l root
echo '%wheel ALL=(ALL:ALL) ALL' > "$TARGET/etc/sudoers.d/10-wheel"
chmod 440 "$TARGET/etc/sudoers.d/10-wheel"
arch-chroot "$TARGET" systemctl enable NetworkManager systemd-timesyncd fstrim.timer
unset USERPASS LUKSPASS

# --- environnement ---------------------------------------------------------
say "Environnement de $USERNAME_"
mkdir -p "$TARGET$SHARE"
cp -r "$HERE/packages" "$HERE/files" "$HERE/postinstall.sh" "$TARGET$SHARE/"
chmod 755 "$TARGET$SHARE/postinstall.sh"
printf 'OPT_APPS=%s\nOPT_VIRT=%s\nOPT_PRINT=%s\nSKIP_AUR=%s\nDOTFILES_URL=%q\n' \
    "${OPT_APPS:-0}" "${OPT_VIRT:-0}" "${OPT_PRINT:-0}" "${SKIP_AUR:-0}" "$DOTFILES_URL" > "$TARGET$SHARE/options.conf"
ln -sf "$SHARE/postinstall.sh" "$TARGET/usr/local/bin/arch-postinstall"

# sudo sans mot de passe le temps de la post-installation seulement.
TMPSUDO=$TARGET/etc/sudoers.d/99-installer
trap 'rm -f "$TMPSUDO"' EXIT
echo "$USERNAME_ ALL=(ALL:ALL) NOPASSWD: ALL" > "$TMPSUDO"
chmod 440 "$TMPSUDO"
post=0
arch-chroot "$TARGET" runuser -l "$USERNAME_" -c "$SHARE/postinstall.sh" || post=$?
rm -f "$TMPSUDO"
cache_off "$TARGET/etc/pacman.conf"

if [ "$post" -eq 0 ]; then
    say "Installation terminée"
    echo "Au premier login sur tty1, réponds « dusk »."
else
    say "Système installé, mais l'environnement est incomplet"
    echo "Le système démarre. Connecte-toi, puis relance : arch-postinstall"
fi
echo "Journal : /var/log/arch-install.log"
sleep 1
install -m 600 "$LOG" "$TARGET/var/log/arch-install.log"
if [ "$UNATTENDED" = 0 ]; then
    read -rp "Retire la clé, puis Entrée pour redémarrer (Ctrl+C pour rester ici) : " _
    umount -R "$TARGET"; swapoff "/dev/$VG/swap"; vgchange -an "$VG"; cryptsetup close "$MAP"
    reboot
fi
exit "$post"
