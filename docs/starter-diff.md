# Compare files before the installation

Link your own checkout and save one [Draft](starter-options.md). **Compare files** checks the actual files in the package folder of the active project including changes that have not yet been checked in.

| Result | Significance |
|---|---|
| new | The file or a higher-level folder is missing. |
| identisch | Content and coding match byte-byte. |
| Conflict | Deviating content or deviating capital and small letters. |
| locked | Linked path, unreadable file or incompatible file type. |

Support template texts `{{package}}`, `{{organization}}`, `{{platforms}}` and `{{features}}`. The preview replaces these details in the text. Paths are fixed. JSON Export lists commit, paths, sizes and checksums of planned content. Existing source texts remain in the checkout. The preview does not write files.
