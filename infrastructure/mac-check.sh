#!/bin/sh
set -eu
exec dart "$(dirname "$0")/../tools/mac_check.dart" "$@"
