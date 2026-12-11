#!/bin/sh
set -eu

if [ "$#" -gt 1 ] || { [ "$#" -eq 1 ] && [ "$1" != "--no-open" ]; }; then
    printf '%s\n' 'Usage: sh generate-animation-previews.sh [--no-open]' >&2
    exit 2
fi

project_root=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
gallery_log=$(mktemp "${TMPDIR:-/tmp}/xianxia-gallery.XXXXXX")
sh "$project_root/launch.sh" --audio-driver Dummy --log-file "$gallery_log" --script res://tools/generate_animation_preview.gd
