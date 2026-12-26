# GitHub sign-in

Everyone signs in with their own GitHub account, on the web and in the Windows app. Software Factory then loads the Flutter projects of this account and its organizations. There is no username or password.

The device flow needs neither a client secret nor a callback URL. Each person enters a short code on GitHub.

Watch the video (2:36, no narration): [English](videos/github-login-en.mp4) · [Deutsch](videos/github-login-de.mp4)

## Provide the GitHub App once

The publisher of Software Factory creates one GitHub App for all users:

1. Open **Settings → Developer settings → GitHub Apps** and create an app. Allow installation on **any account**, enable **Device Flow** and disable the webhook.
2. Grant read-only repository permissions: **Metadata**, **Contents**, **Issues** and **Pull requests**.
3. Enter the public client ID as `publicGithubClient` in `packages/factory_server/lib/desktop_provider.dart`. It is not a secret and ships with every build.

`FACTORY_GITHUB_CLIENT_ID` overrides the built-in value, for example for a fork or a test app. Without either value, sign-in reports a missing client ID.

### Docker Compose

Save this as `github-client.yaml` next to the Compose file and insert your client ID:

```yaml
services:
  dashboard:
    environment:
      FACTORY_GITHUB_CLIENT_ID: YOUR_CLIENT_ID
```

Pass both files when starting the service:

```bash
docker compose -f compose.dart.yaml -f github-client.yaml up -d --wait
```

The Raspberry Pi bundle uses fixed templates. Set `publicGithubClient` before building it.

### Private repositories

People who want to see private repositories install the GitHub App on their account and select the repositories.

### Organizations

An owner of the organization installs the GitHub App there and selects the repositories. Members then see the Flutter projects they can write to. Projects they can only read stay out.

Members on the same installation share an organization project with its tasks and checks. When GitHub takes a person's access away, the project disappears from their list with their next scan. Reading issues or cloning fails right away. If your organization blocks third-party apps, an owner has to approve the GitHub App first.

## What each person gets

- **Own projects:** Flutter packages and apps in repositories the account owns, plus those of [organizations](#organizations). Forks are excluded. The first scan runs in the background and later sign-ins reuse its results. **Projects → GitHub-Sync** shows the progress and repeats the scan.
- **Own access:** issues, pull requests and commits are read with the access of the signed-in person.
- **Separate lists:** other users do not see personal projects or their tasks. Administrators of an installation can see all of them.
- **Roles:** the first person on an empty profile becomes administrator of that installation. Everyone after that joins as a developer. Administrators can change roles or deactivate accounts.

Accounts are tied to the immutable GitHub ID. A renamed login keeps its account, and a reused login gets a new one. Access tokens stay in memory, so a restart asks everyone to sign in again.

## Existing profiles

A profile with password accounts must be linked once in the terminal. Otherwise the first visitor could take it over.

```bash
dart run packages/factory_server/bin/factory_server.dart access link-github LOCAL_NAME GITHUB_USER
```

On Windows, close the app and run `engine\bin\factory_server.exe` with the same arguments. Set `FACTORY_ROOT` to the `engine` folder and `FACTORY_STATE` to the data folder. Linking replaces the password of that account. Take a [board backup](board-backups.md) first.

Earlier versions shipped a list of the publisher's projects. That list is gone. Projects you own come back with your next scan. Tasks stay attached to their project key.

## Current limits

- The server accepts connections from its own computer only. Each person runs their own installation. A shared public service additionally needs HTTPS, a domain, abuse protection and a separate security review.
- Publishing releases uses the GitHub CLI or token file on the server, because the GitHub App has read access only.
- The Python reference server started with `--reference` keeps its previous sign-in. Its GitHub sync works with any account.
- Automated checks set `FACTORY_LOCAL_SIGN_IN=1` to use disposable password profiles. Do not set it for normal use.
