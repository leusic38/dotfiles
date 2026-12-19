#!/usr/bin/env bash
#
# Browser + profile chooser for externally opened links.
#
# Lists every profile of every installed browser in one dmenu: Firefox first,
# then Google Chrome, then the other Chromium-based browsers (Brave, Vivaldi,
# Chromium). A browser whose binary is missing is left out, even if its
# profile folder is still lying around.
#
# Firefox only shows its profile selector on a cold start: once an instance is
# running, `firefox <url>` hands the URL to that instance and the profile is
# never asked for. This wrapper asks every time, whatever is already running.
#
# Used as the http/https handler (see browser-profile-handler.desktop), as
# kitty's open_url_with, and as $BROWSER.
#
#   --list            print the menu entries (every browser and profile)
#   --list-profiles   print Firefox profile names only, as -P takes them
#                     (mdview relies on this)
#
# Overridable for testing:
#   PROFILES_INI     path to Firefox's profiles.ini
#   FIREFOX_CMD      command standing in for firefox
#   CHROMIUM_CONFIG  folder holding the Chromium-based browsers' configs
#   DMENU_CMD        command standing in for the picker

set -u

PROFILES_INI="${PROFILES_INI:-${HOME}/.mozilla/firefox/profiles.ini}"
FIREFOX_CMD="${FIREFOX_CMD:-firefox}"
CHROMIUM_CONFIG="${CHROMIUM_CONFIG:-${XDG_CONFIG_HOME:-${HOME}/.config}}"
DMENU_CMD="${DMENU_CMD:-dmenu -i -l 15 -p 'Navigateur:'}"

# Chromium-based browsers, in menu order: label|config folder|commands to try.
CHROMIUM_BROWSERS=(
    "Chrome|google-chrome|google-chrome-stable google-chrome"
    "Brave|BraveSoftware/Brave-Browser|brave brave-browser"
    "Vivaldi|vivaldi|vivaldi vivaldi-stable"
    "Chromium|chromium|chromium"
)

# Firefox profile names, in profiles.ini order. Only [ProfileN] sections carry
# a usable Name=; [General] and [Install...] must not leak into the list.
list_firefox_profiles() {
    [ -r "${PROFILES_INI}" ] || return 0
    awk '
        /^\[/                { in_profile = ($0 ~ /^\[Profile[0-9]+\]/); next }
        in_profile && /^Name=/ { sub(/^Name=/, ""); print }
    ' "${PROFILES_INI}"
}

# "<directory>\t<display name>" for each profile of a Chromium-based browser,
# in the order the browser shows them. The directory ("Default", "Profile 1")
# is what --profile-directory wants; the name is what the user recognises.
list_chromium_profiles() {
    local state="${CHROMIUM_CONFIG}/$1/Local State"
    [ -r "${state}" ] || return 0
    command -v jq >/dev/null 2>&1 || return 0
    jq -r '
        .profile.info_cache as $c
        | (.profile.profiles_order // ($c | keys))[]
        | select($c[.])
        | "\(.)\t\($c[.].name)"
    ' "${state}" 2>/dev/null
}

first_command() {
    local c
    for c in "$@"; do
        command -v "${c}" >/dev/null 2>&1 && { printf '%s\n' "${c}"; return 0; }
    done
    return 1
}

# Menu entries: label shown in dmenu -> command line to run (minus the URL).
declare -A launch=()
labels=()

add_entry() {
    labels+=("$1")
    launch["$1"]="$2"
}

build_menu() {
    local name entry label dir cmds cmd pdir pname
    if command -v "${FIREFOX_CMD%% *}" >/dev/null 2>&1; then
        while IFS= read -r name; do
            [ -n "${name}" ] && add_entry "Firefox · ${name}" \
                "${FIREFOX_CMD} -P $(printf '%q' "${name}")"
        done < <(list_firefox_profiles)
    fi
    for entry in "${CHROMIUM_BROWSERS[@]}"; do
        IFS='|' read -r label dir cmds <<<"${entry}"
        # shellcheck disable=SC2086 # cmds is a word list on purpose
        cmd="$(first_command ${cmds})" || continue
        while IFS=$'\t' read -r pdir pname; do
            [ -n "${pdir}" ] && add_entry "${label} · ${pname}" \
                "${cmd} --profile-directory=$(printf '%q' "${pdir}")"
        done < <(list_chromium_profiles "${dir}")
    done
}

if [ "${1:-}" = "--list-profiles" ]; then
    list_firefox_profiles
    exit 0
fi

build_menu

if [ "${1:-}" = "--list" ]; then
    [ "${#labels[@]}" -gt 0 ] && printf '%s\n' "${labels[@]}"
    exit 0
fi

url="${1:-}"

# Nothing to choose between: behave like plain firefox.
if [ "${#labels[@]}" -eq 0 ]; then
    exec ${FIREFOX_CMD} ${url:+"${url}"}
fi

# No picker installed: let Firefox ask instead. The classic profile manager
# may drop the URL, hence dmenu being the preferred path.
if ! command -v "${DMENU_CMD%% *}" >/dev/null 2>&1; then
    exec ${FIREFOX_CMD} --ProfileManager ${url:+"${url}"}
fi

choice="$(printf '%s\n' "${labels[@]}" | eval "${DMENU_CMD}")"

# Dismissed with Escape, or free text typed: opening nothing is the answer.
# Exit 1 so a caller (mdview) can tell the user nothing was opened.
[ -n "${choice}" ] && [ -n "${launch[${choice}]+x}" ] || exit 1

# No MOZ_NO_REMOTE / --new-instance for Firefox on purpose: Firefox 138+ runs
# profiles concurrently, so this attaches to the chosen profile's instance
# when it exists and starts it otherwise. Chromium-based browsers route the
# URL to the right profile window of a running instance the same way.
# Detached with setsid so callers get their prompt back at once, even when
# this starts the browser rather than handing the URL to a running one.
eval "setsid -f ${launch[${choice}]} ${url:+$(printf '%q' "${url}")}" \
    >/dev/null 2>&1
