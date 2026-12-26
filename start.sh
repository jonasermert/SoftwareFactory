#!/bin/sh
set -eu
umask 077
exec dart "$(dirname "$0")/tools/start.dart" "$@"
