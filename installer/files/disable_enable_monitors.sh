#!/bin/bash
# Lancé par udev au branchement d'un écran. @USER@ est remplacé à l'installation :
# udev ne définit pas $USER.
export DISPLAY=:0
export XAUTHORITY=/home/@USER@/.Xauthority

# Un seul appel xrandr, pour éviter les états intermédiaires sans écran.
args=()
while read -r output state _; do
    case $state in
        connected)    args+=(--output "$output" --auto) ;;
        disconnected) args+=(--output "$output" --off) ;;
    esac
done < <(xrandr 2>/dev/null)
[ "${#args[@]}" -eq 0 ] || xrandr "${args[@]}"
