# Change web versions in the same test profile

For trusted local builds with base /probe/ and installed Playwright browsers `dart run packages/factory_browser/bin/journey.dart before after plan.json`. The page needs visible test selectors and data-testid for the keyboard sequence on the focusable elements.

The plan contains route (z). B. users/1), ready and updated as unique selectors of the respective version, keys as a list with tab, shift+tab, enter or escape as well as manifest as assignment of filename and SHA-256 The new version. For a build from `factory web-pair`, use `targets.js.files` for JavaScript. Optional submit and offlineNotice Set for the offline sample.

Each engine gets two fresh browser contexts. The second must not see the local memory entry of the first. The first page keeps the entry over the version change. Time refers to the first page call up to the observed selector. Missing Engines Remain Open. Service Workers are off for this sample.

Install the browser engines with `dart run playwright install chromium firefox webkit` in `packages/factory_browser`. For an installed executable set `FACTORY_PROBE_CHROMIUM`, `FACTORY_PROBE_FIREFOX` or `FACTORY_PROBE_WEBKIT` to its path. Missing engines, empty focus lists and unmatched test IDs return status 1. Browser or plan errors return 2. Run only trusted builds. All contexts block WebSockets and requests beyond the temporary server.
