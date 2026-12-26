# Optional storage budget

First with `python -m scripts.backup_quota PROFIL 1073741824` Examine the effects for your own profile. The example sets a budget of a GiB for the detected backups including checksums.

Anyone who wants to activate the automatic, final removal of older checked daily copies according to this budget can use the factory process for the FACTORY_DAILY_BUDGET_BYTES set to the desired byte number. This replaces the standard storage of seven automatic copies. The latest intact daily copy remains protected. Manual backups, backstop copies before recovery and broken files are not selected as deletion candidates. If the budget is not enough for this, a warning remains visible.

To return to the previous rule, remove the variable before the next start. Already deleted files cannot be retrieved.
