# GitHub branch rules as code

OpenTofu configuration for the branch protection of `SeatSnap/seat-snap`. The default branch stays `master` and is not managed here.

| | `dev` | `staging` | `master` |
|---|---|---|---|
| Approvals | 1, a code owner | 1 | 2 |
| Required checks | CI | CI + `validate-source` | CI + `validate-source` |
| Must be up to date | yes | no | no |
| Who can merge | anyone with write access | DevOps, PM | DevOps, PM |

On all three: pull requests only, no force push, no deletion, old approvals are dismissed, admins included.

## Use

You need [OpenTofu](https://opentofu.org/docs/intro/install/) 1.7 or newer and a token of a repo admin.

```bash
export GITHUB_TOKEN=...    # fine-grained token for seat-snap, with Administration: read and write
tofu init
tofu plan                  # read this before applying
tofu apply
```

The first plan **imports** the three rules that were made by hand, and shows how they differ from this file. It must not say that it
destroys anything.

- The author of a pull request cannot approve it. With 2 approvals on `master`, a release PR opened by DevOps needs two other people.
- The required check names are the **job** names in the app repo's workflows. Renaming a job there without changing it here blocks every
  pull request.
- State is a local file (`terraform.tfstate`, not in Git), so one person applies. If it is lost, the import blocks adopt the rules again.
