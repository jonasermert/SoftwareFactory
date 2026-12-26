# Checking design changes

Open in the test operation "Design system and components". In Phase 241 color values are possible as six-digit hex values and references with dollar signs. Unknown or cyclic references lead to an input error. The phases 242 and 243 Create previews for material and CSS. In Phase 244 legitimate brand paths under exceptPaths angeben. In 245–248 Compare packet names, existing states, grid widths and end states.

Phase 249 tracks modified tokens via the dependencies of the widgets. In 250 under "Evaluate your own data" enter the apps as a list of used tokens or as an object with dependencies and local overwrites.

```json
{"changed":["accent"],"apps":{"notes":{"uses":{"button":["accent"],"dialog":["button"]},"overrides":["accent"]},"legacy":["accent"]}}
```

Notes need to check button and dialog. The local value for accent is in reviewOverrides. Before a takeover, compare the value with the target theme and visually check the affected widgets. The preview does not give release.
