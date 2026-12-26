#!/bin/sh
set -eu
exec dart "$(dirname "$0")/../tools/check_quality.dart" "$@"
