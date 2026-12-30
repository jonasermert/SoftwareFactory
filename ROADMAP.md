# Roadmap

This page shows what is planned after [2.0.0](docs/releases/2.0.0.md). The steps are listed in order. Version numbers are targets, and there are no dates. Finished work is in the [change log](CHANGELOG.md).

| Step | Goal | Done when |
|---|---|---|
| 2.0.1 · Reliable base | The Knowledge page always shows guides, the status page uses green, yellow and red, and the container check no longer fails at random. | The changes are released and the container check can no longer fail because of the image name it generates. |
| 2.1 · Search in your own projects | Administrators turn on the source search for each connected project in the dashboard. The index is rebuilt after new commits. | A test in the Docker image covers cloning, searching and a new commit, and shows that nobody sees results from projects they cannot access. The command line is no longer needed. |
| 2.2 · Agent runs with the real API | Test [agent runs](docs/agent-runs.md) with the real Anthropic API and fix what breaks. Then add a guided setup for your own GitHub App with write access, a choice of model and a queue for several orders. | A real issue leads to a draft pull request, and the reported cost matches the bill from Anthropic. |
| 2.3 · Remove the old version | Remove the Python and React version and decide which experiments stay. | The checks in the [migration plan](docs/pure-dart-migration.md) have passed and the repository no longer needs the old code. |

## Not planned for now

These topics wait until someone needs them:

- a Windows installer
- a test on a physical Raspberry Pi
- a test of n8n Cloud with a real account
- agent runs for projects that do not use Flutter

If you need one of them, [open an issue](https://github.com/jonasermert/SoftwareFactory/issues).

## Earlier plan

The earlier roadmap listed phases up to 1000. Work on it stopped on 20 December 2026. Of the 796 items still open at that time, 18 were completed and 778 were dropped. The [closeout report](docs/closeout/README.md) lists them all, and the [old roadmap](https://github.com/jonasermert/SoftwareFactory/blob/66b32a3/ROADMAP.md) remains in the Git history.
