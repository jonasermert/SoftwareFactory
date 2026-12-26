# Checking Flutter Industries together

All branches must be available locally. Starting at the base of the factory.

```sh
repo=~/IdeaProjects/meine_app
base=$(git -C "$repo" rev-parse main)
a=$(git -C "$repo" rev-parse feature-a)
b=$(git -C "$repo" rev-parse feature-b)
dart run packages/factory_cli/bin/factory.dart candidate-clones "$repo" "$base" "$a" "$b"
```

The standard run creates temporary clones and combines the commits in the specified order. The output contains the git tree of the combination. In case of conflict, the run ends with the affected paths. The current checkout is retained.

Only for own, trustworthy apps with pubspec.yaml in the trunk and installed Flutter the argument `--test` Complementary. This leads in every candidate copy as well as in the combined stand `flutter test` from. The clones are not a sandbox. The project code has the rights of the local account. Dependencies may require network access. For large projects, plan space for one full copy per candidate plus integration copy.
