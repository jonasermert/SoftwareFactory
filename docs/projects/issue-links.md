# Turn a GitHub issue into a card

[GitHub sign-in](github-login.md) · [Board backup](board-backups.md)

## Take over an issue

1. Open **GitHub**, choose a project and then **Issues**. You see the 20 most recently updated ones. Search or use **Open only**.
2. Choose **Taking on a task**. The preview shows repository, number, title and a link to GitHub.
3. Choose **Create task**. The card opens in the column **Open**. Titles over 140 characters are shortened. GitHub stays unchanged, and comments, labels and status are not copied.
4. If the issue already has a card, the button opens that card. An archived card stays archived.

The number next to **Source** belongs to GitHub, the card number to this board. The source link opens the issue.

## Who can do it

The server needs read access to GitHub and your account needs access to the project. Without GitHub sign-in, operators name the projects in `FACTORY_GITHUB`. On Windows, the connection is under **Projects → GitHub-Sync**.

| Role | Read issues, open cards | Create cards |
| --- | --- | --- |
| Administrator | Yes | Yes |
| Operator, developer | In own projects | In own projects |
| Viewer | In own projects | No |

Everyone with access to the project sees the title and source of the card. Existing cards stay when GitHub access is turned off.

## If the data is old

**Last call** shows when GitHub last returned the issue. After 60 seconds or a failed request, it is marked as old. The web server keeps answers for up to 60 seconds, errors included.

Existing cards work without a connection. New ones need an answer from GitHub. If the preview changed, choose **Refresh GitHub** and check it again.

## Renamed repositories

An issue gets one card per profile, even if two people confirm at the same time. The link uses the ID of the repository and survives a rename. Keep the project key, and update the name in [projects.yaml](../../config/projects.yaml) if the project is listed there. A new repository under the old name is refused.

Title, comments and status of a card are never overwritten by a later import. Old backups without links stay readable. Links are not guessed from titles.
