---
name: dart-cli
description: Use for command parsers, output formats and process execution.
---
# dart-cli

## Preparation

Define arguments, help, exit codes and separation of stdout and stderr.

## Implementation

Give out argument lists without shell interpolation. Direct error to stderr and respect abort signals.

## Evidence

Test help, invalid arguments, paths with spaces and the child process exit code.
