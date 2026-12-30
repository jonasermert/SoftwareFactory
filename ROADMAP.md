# Roadmap

This page shows what is planned after [2.0.0](docs/releases/2.0.0.md). The steps are listed in order. Version numbers are targets, and there are no dates. Finished work is in the [change log](CHANGELOG.md).

| Step | Goal | Done when |
|---|---|---|
| 2.1 · Remove the old version | Remove the Python and React version. | The repository no longer contains or needs the old code, and existing boards can still be [taken over](docs/pure-dart-migration.md#take-over-an-old-board). |
| 2.2 · Local model for the agent | Try the [local model](docs/agent-runs.md#use-a-local-model) in the Docker containers and with a graphics chip. The first report covers six runs without either. | A small order from a real project leads to a tested branch in the Docker installation. |

## Not planned for now

These topics wait until someone needs them:

- a test of agent runs with the real Anthropic API, and the steps that build on it: a guided setup for your own GitHub App with write access, a choice of model and a queue for several orders
- a Windows installer
- a test on a physical Raspberry Pi
- a test of n8n Cloud with a real account
- agent runs for projects that do not use Flutter

If you need one of them, [open an issue](https://github.com/jonasermert/SoftwareFactory/issues).

## Earlier plan

The earlier roadmap listed phases up to 1000. Work on it stopped on 20 December 2026. Of the 796 items still open at that time, 18 were completed and 778 were dropped. The [closeout report](docs/closeout/README.md) lists them all, and the [old roadmap](https://github.com/jonasermert/SoftwareFactory/blob/66b32a3/ROADMAP.md) remains in the Git history.
