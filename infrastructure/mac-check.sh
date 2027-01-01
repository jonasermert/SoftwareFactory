#!/bin/sh
set -eu
exec dart "$(dirname "$0")/../tools/checks/mac_check.dart" "$@"
