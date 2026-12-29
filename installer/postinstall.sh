#!/usr/bin/env bash
# Installe l'environnement dusk pour l'utilisateur courant. Peut être relancé :
# ce qui est déjà fait est conservé. Lancé par install.sh, ou plus tard avec
# la commande « arch-postinstall ».
set -uo pipefail

HERE=$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")
DOT=$HOME/dotfiles
REPOS=$HOME/Repo
GH=git@github.com:leusic38
FAILED=()
OPT_APPS=0 OPT_VIRT=0 OPT_PRINT=0 SKIP_AUR=0
# shellcheck disable=SC1091
[ ! -r "$HERE/options.conf" ] || . "$HERE/options.conf"
# --aur : installe aussi les paquets AUR reportés pendant l'installation.
[ "${1:-}" != --aur ] || SKIP_AUR=0

say()  { printf '\n\e[1;34m==> %s\e[0m\n' "$*"; }
warn() { printf '\e[1;33m  ! %s\e[0m\n' "$*"; }
list() { grep -hvE '^[[:space:]]*(#|$)' "$@"; }
# Une étape en échec est notée et n'empêche pas les suivantes.
step() { # nom, fonction
    say "$1"
    # Pas de « if ! (…) » : bash y ignorerait set -e et masquerait les échecs.
    (set -e; "$2")
    if [ $? -ne 0 ]; then
        warn "échec : $1"
        FAILED+=("$1")
    fi
}

[ "$(id -u)" -ne 0 ] || { echo "à lancer avec ton compte, pas en root" >&2; exit 1; }
# Un seul mot de passe pour toute la durée du script. On ne compte pas sur la
# mémoire de sudo : elle a expiré en pleine installation lors des tests, et les
# demandes restées sans réponse ont verrouillé le compte (pam_faillock).
# Droit sans mot de passe temporaire, retiré en quittant, même sur erreur.
# Sous install.sh, ce droit existe déjà : sudo ne demande donc rien.
TMPSUDO=/etc/sudoers.d/99-arch-postinstall
sudo true || exit 1
printf '%s ALL=(ALL:ALL) NOPASSWD: ALL\n' "$USER" | sudo install -m 440 /dev/stdin "$TMPSUDO" || exit 1
sudo visudo -cqf "$TMPSUDO" || { sudo rm -f "$TMPSUDO"; exit 1; }
trap 'sudo rm -f "$TMPSUDO"' EXIT
trap 'exit 130' INT TERM HUP

# Les dépôts gardent leur adresse SSH, mais le téléchargement passe en HTTPS :
# aucune clé SSH n'est nécessaire. Valable pour ce script et ses enfants.
export GIT_CONFIG_COUNT=1
export GIT_CONFIG_KEY_0=url.https://github.com/.insteadOf
export GIT_CONFIG_VALUE_0=git@github.com:
export GIT_TERMINAL_PROMPT=0
# Le .gitconfig des dotfiles fait l'inverse (HTTPS vers SSH) : on l'ignore ici,
# sinon les plugins neovim exigeraient les clés SSH.
export GIT_CONFIG_GLOBAL=/dev/null

# Réessaie une commande réseau : retry ESSAIS commande...
retry() {
    local n=$1 try; shift
    for ((try = 1; try <= n; try++)); do
        "$@" && return 0
        [ "$try" -lt "$n" ] || break
        echo "  nouvel essai ($try/$n) dans $((try * 15)) s : $*"; sleep $((try * 15))
    done
    return 1
}

# git clone qui repart de zéro après un échec (un clone interrompu laisse un
# dossier inutilisable).
gclone() {
    local dest=${*: -1}
    retry 4 sh -c 'rm -rf "$1"; shift; git clone "$@"' _ "$dest" "$@"
}

packages() {
    local files=("$HERE"/packages/{desktop,terminal,dev}.txt) pkgs
    [ "$OPT_APPS" != 1 ]  || files+=("$HERE/packages/opt-apps.txt")
    [ "$OPT_VIRT" != 1 ]  || files+=("$HERE/packages/opt-virt.txt")
    [ "$OPT_PRINT" != 1 ] || files+=("$HERE/packages/opt-print.txt")
    mapfile -t pkgs < <(list "${files[@]}")
    # Un miroir lent fait échouer pacman : on retente, il reprend où il en était.
    retry 5 sudo pacman -Syu --needed --noconfirm "${pkgs[@]}"
}

clone() { # adresse, dossier
    if [ -d "$2/.git" ]; then echo "  déjà là : $2"; else gclone "$1" "$2"; fi
}

dotfiles() {
    if [ ! -d "$DOT/.git" ]; then
        gclone "${DOTFILES_URL:-$GH/dotfiles.git}" "$DOT"
    fi
    retry 4 git -C "$DOT" submodule update --init --recursive
    # with-lazyvim est un worktree de nvim-config, pas un dossier du dépôt.
    local nvim=$DOT/nvim/.config/nvim wt=$DOT/with-lazyvim/.config/with-lazyvim
    git -C "$nvim" worktree prune
    if [ ! -e "$wt/.git" ]; then
        mkdir -p "$(dirname "$wt")"
        git -C "$nvim" worktree add "$wt" with-lazyvim
    fi
}

links() {
    # Ces dossiers doivent exister : sinon stow les remplace par un lien, et les
    # programmes écriraient leurs fichiers dans le dépôt.
    mkdir -p "$HOME"/.config/{git,helix,i3,kitty,systemd/user} "$HOME/.cargo" \
        "$HOME"/.local/share/{applications,zsh} "$HOME/Images/screenshots" "$HOME/Projects"
    install -d -m 700 "$HOME/.ssh"
    cd "$DOT"
    local pkgs=(awesome bin cargo dunst dusk git gtk-3.0 gtk-4.0 helix i3 i3status-rust ideavim
        kitty mimeapps nvim ranger shell sql_formatter systemd with-lazyvim x11 zsh)
    local backup p f dest
    backup=$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)
    for p in "${pkgs[@]}"; do
        # stow refuse d'écraser un vrai fichier : on le met de côté.
        while IFS= read -r -d '' f; do
            dest=$HOME/${f#"$p"/}
            if [ -e "$dest" ] && [ ! -L "$dest" ] && [[ $(readlink -f "$dest") != "$DOT"/* ]]; then
                mkdir -p "$(dirname "$backup/${f#"$p"/}")"
                mv "$dest" "$backup/${f#"$p"/}"
                echo "  mis de côté : $dest"
            fi
        done < <(find "$p" -name .git -prune -o -type f -print0)
        stow -t "$HOME" "$p"
    done
    ln -sfn "$HOME/.config/x11/xinitrc"    "$HOME/.xinitrc"
    ln -sfn "$HOME/.config/x11/xprofile"   "$HOME/.xprofile"
    ln -sfn "$HOME/.config/x11/Xresources" "$HOME/.Xresources"
}

keyboard() {
    local repo=$REPOS/my_keyboard_layout xkb=/usr/share/X11/xkb
    clone "$GH/my_keyboard_layout.git" "$repo"
    sudo install -m 644 "$repo/frqw" "$xkb/symbols/frqw"
    if ! grep -q '<name>frqw</name>' "$xkb/rules/evdev.xml"; then
        sudo sed -i '0,/<\/layoutList>/s||    <layout><configItem><name>frqw</name><shortDescription>frqw</shortDescription><description>QWERTY avec les touches françaises</description></configItem></layout>\n  </layoutList>|' \
            "$xkb/rules/evdev.xml"
    fi
    sudo install -Dm 644 "$HERE/files/00-keyboard.conf" /etc/X11/xorg.conf.d/00-keyboard.conf
    # La disposition doit vraiment compiler, sinon X retombe en US.
    local out; out=$(mktemp)
    printf 'xkb_keymap { xkb_keycodes { include "evdev+aliases(qwerty)" }; xkb_types { include "complete" }; xkb_compat { include "complete" }; xkb_symbols { include "pc+frqw+inet(evdev)" }; };\n' \
        | xkbcomp -w0 -xkm - "$out"
    rm -f "$out"
}

suckless() {
    "$DOT/bin/.local/bin/suckless-build"
    local b
    for b in dusk duskc dmenu st slock; do
        [ -x "/usr/local/bin/$b" ] || { echo "  absent : $b"; return 1; }
    done
}

# Les plugins sont téléchargés maintenant, tant que git passe en HTTPS.
# Mason installe ensuite les LSP à la première ouverture de chaque neovim.
# Une coupure réseau pendant un clonage partiel peut laisser un plugin réduit à
# son .git : le gestionnaire le croit installé et ne le retélécharge jamais.
# « reset --hard » redemande au serveur les fichiers manquants.
repair_plugins() { # dossier contenant les plugins
    local d
    for d in "$1"/*/; do
        [ -d "$d/.git" ] || continue
        if ! git -C "$d" diff --quiet HEAD 2>/dev/null || [ -z "$(git -C "$d" ls-files -- . | head -n1)" ]; then
            echo "  réparation : $(basename "$d")"
            git -C "$d" reset -q --hard HEAD
        fi
    done
}

neovim_plugins() {
    local i lazy=$HOME/.local/share/with-lazyvim/lazy/lazy.nvim
    [ -d "$lazy" ] || gclone --filter=blob:none --branch=stable \
        https://github.com/folke/lazy.nvim.git "$lazy"
    # « restore » respecte lazy-lock.json.
    # codeium demande une connexion dès son installation : sans terminal, la
    # question bloquerait tout. On répond « annuler » à toute question.
    timeout 900 env NVIM_APPNAME=with-lazyvim nvim --headless \
        --cmd 'lua vim.ui.select=function(_,_,cb) cb(nil) end; vim.ui.input=function(_,cb) cb(nil) end; vim.fn.inputlist=function() return 0 end' \
        "+Lazy! restore" +qa </dev/null
    [ "$(find "$(dirname "$lazy")" -mindepth 1 -maxdepth 1 -type d | wc -l)" -gt 20 ]
    # nvim (vim.pack) installe au démarrage ; les passes suivantes reprennent ce
    # qu'une coupure réseau a interrompu. E5113 = init.lua n'est pas allé au bout.
    repair_plugins "$(dirname "$lazy")"
    for i in 1 2 3 4 5; do
        echo "  nvim, passe $i"
        repair_plugins "$HOME/.local/share/nvim/site/pack/core/opt"
        if timeout 600 nvim --headless +qa </dev/null 2>&1 \
            | tee /dev/stderr | grep -q E5113; then continue; fi
        return 0
    done
    return 1
}

# Celles de ta machine actuelle. phpactor (AUR) ne compile pas sans iconv.
php_extensions() {
    local ext
    for ext in iconv pdo_mysql pdo_pgsql pgsql sodium; do   # curl et zip : déjà actives
        echo "extension=$ext"
    done | sudo install -Dm 644 /dev/stdin /etc/php/conf.d/50-extensions.ini
    php -m | grep -qx iconv
}

# screen.sh tire ses fonds au hasard dans ces dossiers et échoue s'ils manquent.
# Image par défaut tirée des dotfiles ; tes propres images ne sont jamais touchées.
wallpapers() {
    local dir=$HOME/Images/wallpapers src=$DOT/x11/.config/x11/wallpaper.png spec name size
    for spec in horizontal:1920x1080 vertical:1080x1920 xps:1920x1200; do
        name=${spec%:*} size=${spec#*:}
        mkdir -p "$dir/$name"
        if [ -z "$(find "$dir/$name" -type f -print -quit)" ]; then
            magick "$src" -resize "$size^" -gravity center -extent "$size" -quality 92 "$dir/$name/defaut.jpg"
        fi
    done
}

system_files() {
    sudo install -Dm 644 "$HERE/files/90-backlight.rules" /etc/udev/rules.d/90-backlight.rules
    sudo install -Dm 644 "$HERE/files/99-monitor-hotplug.rules" /etc/udev/rules.d/99-monitor-hotplug.rules
    sed "s/@USER@/$USER/" "$HERE/files/disable_enable_monitors.sh" \
        | sudo install -Dm 755 /dev/stdin /usr/local/bin/disable_enable_monitors.sh
}

android() { sudo "$DOT/system/install-android-mtp.sh"; }

services() {
    sudo systemctl enable bluetooth.service docker.service
    sudo usermod -aG docker "$USER"
    if [ "$OPT_PRINT" = 1 ]; then sudo systemctl enable cups.socket; fi
    if [ "$OPT_VIRT" = 1 ]; then
        sudo systemctl enable libvirtd.socket
        sudo usermod -aG libvirt,kvm "$USER"
    fi
    # Équivalent de « systemctl --user enable », qui exige une session ouverte.
    mkdir -p "$HOME/.config/systemd/user/default.target.wants"
    ln -sfn ../ssh-agent.service "$HOME/.config/systemd/user/default.target.wants/ssh-agent.service"
    sudo chsh -s /usr/bin/zsh "$USER"
}

aur_helper() {
    command -v yay >/dev/null && return 0
    local tmp; tmp=$(mktemp -d)
    gclone https://aur.archlinux.org/yay-bin.git "$tmp/yay-bin"
    cd "$tmp/yay-bin"
    makepkg -si --noconfirm
    rm -rf "$tmp"
}

aur_packages() {
    local p bad=()
    while read -r p; do
        pacman -Qq "$p" >/dev/null 2>&1 && continue
        # --nocheck : les tests des paquets sont longs et échouent parfois (phpactor).
        retry 2 yay -S --needed --noconfirm --answerdiff None --answerclean None --mflags --nocheck "$p" </dev/null || bad+=("$p")
    done < <(list "$HERE/packages/aur.txt")
    [ "${#bad[@]}" -eq 0 ] || { warn "non installés : ${bad[*]}"; return 1; }
}

step "Paquets"                         packages
step "Dotfiles"                        dotfiles
step "Liens de configuration"          links
step "Clavier frqw"                    keyboard
step "dusk, dmenu, st, slock"          suckless
step "Plugins neovim"                  neovim_plugins
step "Extensions PHP"                  php_extensions
step "Fonds d'écran"                    wallpapers
step "Fichiers système"                system_files
step "Téléphone Android"               android
step "Services et shell"               services
if [ "$SKIP_AUR" != 1 ]; then
    step "Assistant AUR (yay)"         aur_helper
    step "Paquets AUR"                 aur_packages
else
    say "Paquets AUR reportés"
    echo "Sur un réseau sans quota : arch-postinstall --aur"
fi

if [ "${#FAILED[@]}" -gt 0 ]; then
    say "Étapes en échec"
    printf '  - %s\n' "${FAILED[@]}"
    echo "Corrige puis relance : arch-postinstall"
    exit 1
fi
say "Environnement installé"
echo "À restaurer à la main : clés SSH et GPG, scripts pro, ~/.config/theia/secrets.env."
