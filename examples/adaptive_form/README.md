# Adaptive checkout and keyboard checks

Run `flutter pub get` and `flutter test --no-pub` here in a complete checkout. The golden uses the dashboard's bundled Geist font. Inspect [the reference](test/goldens/long-labels.png) before accepting changes.

- The same form receives a multilingual note, shows one or two columns at 600 logical pixels and submits the same 1,250 cents in English, German and an Arabic RTL fixture. The sample does not place real orders. Arabic is a test locale, separate from the dashboard's DE/EN switch.
- Resize from a 320-pixel phone through landscape, a split tablet and a full tablet. Move through every desktop width from 624 to 576. Focus, controller content and alignment are checked during the change.
- Enter opens a dialog. Tab and Shift+Tab move between actions. Escape must return focus to the trigger. A deliberately trapped modal exercises failure detection.
- At doubled text size, long pseudo labels wrap and the complete validation message stays reachable. A clipped negative control must report truncation. The system accessibility flag disables padding animation.

Linux Flutter tests simulate sizes and accessibility settings for the shared widget. Native window managers, physical rotation and spoken screen-reader output require separate verification.
