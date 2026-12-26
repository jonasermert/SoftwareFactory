#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
exec dart packages/factory_cli/bin/factory.dart setup-labels "$@"
