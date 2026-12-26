# Draft restoration

Run `flutter test` from the package directory. The test enters a multilingual draft, switches from German to English, rotates the view, simulates a background and resume cycle, then rebuilds the widget tree from restoration data. The background transitions include the hidden state. Language and draft survive the first restoration. A discarded draft must stay deleted.

This sample does not use real accounts. An actual process loss on Android and the recovery of app-specific providers require their own tests.
