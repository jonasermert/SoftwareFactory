# Phase 56 · Evaluate quality changes per pull request

In **Operations → PR quality** Read the local comparative measurement and export it as a markdown. The release center shows reports on the commission commit with PR-Link. The current status comes from the assigned checkout. After a push, update it or read in the new measurement. There is no automatic remote query.

The input contains the positive PR number `number` and each one of the objects `base` and `head` with `commit` (volle SHA), `environment` (Same profile identifier), `run` (Report ID), `findings` (list of findings identifiers; and `coverage` (Percentage). Missing measurements and deviating environments remain open. Tested with new, fixed and existing findings as well as changed head.
