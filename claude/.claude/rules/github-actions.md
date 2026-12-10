---
paths:
  - ".github/**"
---

# GitHub Actions

* To use an action or reusable workflow from the same repository, write `uses: $/.github/actions/<name>` or `uses: $/.github/workflows/<file>.yml`. It runs the copy at the running commit, and it's [GitHub's recommended form](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#example-using-an-action-in-the-same-repository-as-the-workflow-at-the-running-commit-recommended). `$/` is not a typo: never change it to `./`.
* When touching a workflow, convert same-repository `./` references to `$/`. zizmor's `self-repository` audit flags `./` and asks for `$/`. In a review, treat `$/` as correct.
