#!/bin/sh
set -eu

project_root=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
game_directory="$project_root/game"

if [ ! -f "$game_directory/project.godot" ]; then
    printf 'Godot project not found at %s/project.godot.\n' "$game_directory" >&2
    exit 1
fi

if [ -n "${GODOT_PATH:-}" ]; then
    godot=${GODOT_PATH%/}
    case "$godot" in
        /*) ;;
        *) godot="./$godot" ;;
    esac
    case "$godot" in
        *.app) godot="$godot/Contents/MacOS/Godot" ;;
    esac
    if [ ! -f "$godot" ] || [ ! -x "$godot" ]; then
        printf 'GODOT_PATH does not point to an executable Godot installation: %s\n' "$GODOT_PATH" >&2
        exit 1
    fi
elif ! godot=$(command -v godot4 || command -v godot); then
    for candidate in "$HOME/Applications/Godot.app" "/Applications/Godot.app"; do
        if [ -x "$candidate/Contents/MacOS/Godot" ]; then
            godot="$candidate/Contents/MacOS/Godot"
            break
        fi
    done
    if [ -z "$godot" ]; then
        printf '%s\n' 'Godot 4.6 was not found. Install Godot.app or set GODOT_PATH to its location.' >&2
        exit 1
    fi
fi

exec "$godot" --path "$game_directory" "$@"
