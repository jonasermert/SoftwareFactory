# DemoExpenses · Isolated Android pilot

Open an issue in DemoExpenses with these acceptance criteria.

> Reject amounts with more than two decimal places. A rejected entry must leave the ledger unchanged. After the user corrects `1,234` to `1,23`, the ledger must contain exactly one new entry worth 123 cents. Use a local test double for the ledger.

Use the abstraction in `lib/features/finance/ledger.dart`. Test validation separately from storage. If an existing test covers this behavior, cite it and avoid opening a duplicate PR.

| File | Evidence |
|---|---|
| `test/finance_totals_test.dart` | Totals and arithmetic in cents |
| `test/widget_test.dart` | Amount validation messages |
| `test/expensee_test.dart` | Form, history and error handling |

Run the full suite with coverage. Check live authentication, Firestore rules, signing and physical devices separately. Keep local Firebase configuration out of the factory.
