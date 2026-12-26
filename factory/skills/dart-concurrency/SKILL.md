---
name: dart-concurrency
description: Use for asynchronous code, streams and isolate work.
---
# dart-concurrency

## Preparation

Differentiate IO Wait Time from CPU Load. Document owners and lifetime of ongoing tasks.

## Implementation

Limit parallelism, cancel subscriptions and prevent outdated results. Use Isolates Only for Measurably Expensive Work.

## Evidence

Test reversed response order, error and cancellation with controlled completers.
