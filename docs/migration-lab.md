# Check SQLite migrations

Under test conditions → Data storage and migration open the desired phase. Use synthetic input only. The database tests run with SQLite in memory.

- 271–274 Capture adapters, compare DDL lists and check transitions. In chain, 0 indicates a missing transition and 2 a duplicate. A fixed seed reproduces the parent and child IDs.
- 275 Compare the direct change 1 → 3 with 1 → 2 → 3 based on the SQL structure and all notes. For count are 0 until 500 Entries provided for.
- 276 Interrupt before committing. The output contains the reset version, number of unique IDs and the result of the SQLite integrity check.
- 277 hides deliberately removed keys in approved. 278 Checks version, columns and content of the backup before and after upgrading the checkout.
- 279 adopts renamed values at identical type and otherwise retains the standard. 280 evaluates only explicitly positive tests for the same scheme and the same fixture.

The tests check the included notebook. For a specific app, their own migration scripts remain to be tested separately.
