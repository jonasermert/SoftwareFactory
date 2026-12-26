---
name: flutter-architecture
description: Use before changing app boundaries, layers or state ownership.
---
# flutter-architecture

## Preparation

Track an existing data flow from the widget to the logic to the data source. Document the files involved in the specification.

## Implementation

Extend the existing layer. Disconnect IO behind the interface already in use and avoid new architecture packages.

## Evidence

Test the same function with a replacement data source. Reports which dependencies the UI still knows directly.
