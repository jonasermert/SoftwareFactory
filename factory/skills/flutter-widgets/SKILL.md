---
name: flutter-widgets
description: Use when adding or refactoring a widget or render object.
---
# flutter-widgets

## Preparation

Check Constraints, Keys, State Lifetime and the Parent Component Public API.

## Implementation

Keep build free of IO. Dispose of own controllers and keep third-party controllers in the possession of the caller.

## Evidence

Pump the widget with new parameters and remove it again. Check Callback Number and Pending Exceptions.
