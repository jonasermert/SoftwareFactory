# Phase 53 · Show worker steps and runtimes in a timeline

In **Operations → Timeline** Filter by Worker, Card or Run ID. UTC intervals also show overlapping steps, waiting times and gaps. **Open test report** Shows the stored results. The previous running history remains available separately.

Update will only read events received since the last confirmed offset. Event ID and step assignment prevent duplicates. The regression test checks for delayed events, parallel intervals and an interruption.
