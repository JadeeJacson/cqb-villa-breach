#!/bin/sh
set -eu
cd -- "$(dirname -- "$0")"
exec ./VillaBreach.x86_64 --rendering-method gl_compatibility "$@" -- --mall
