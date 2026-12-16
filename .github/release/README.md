# Monthly release requests

The repository owner can use a new, single-line comment on a same-repository PR into main.
Use full lowercase commit IDs. Editing comments never starts a job. Merging alone never publishes.

1. After independent review accepts the current PR head and CI passes, confirm the review with
   `/mimo-reviewed <head-sha>` before merging. Repeat for any new head.
2. After merging, wait for Architecture Check and Offline demo on the exact main commit.
   To rehearse without publishing, post `/mimo-check vX.Y.Z <merge-sha>`. This read-only job
   also works on documentation or workflow PRs without a review comment. It checks demo CI
   when demo paths changed and allows only the existing duplicate-version warning.
3. To release a new stable version, post `/mimo-release vX.Y.Z <merge-sha>`. Both main
   workflows and a clean package dry run must pass. A fresh runner rechecks the request,
   review and main tip, creates a new tag, then dispatches publish.yml on that tag.
   GitHub's workflow token does not trigger push handlers. Normal manually pushed version
   tags still run the original publishing path.
4. Watch both workflows. The dispatch creates a GitHub Release after pub.dev succeeds.
   Download and verify the archive checksum and contents against the reviewed commit.

If checks fail, inspect the job and confirm the current main tip before a new request.
If the tag exists, stop. Never move or replace it. Inspect the tag SHA, publish runs,
pub.dev and GitHub Releases. Retry a failed job only after confirming its operation
did not already succeed. If dispatch failed after tagging, ask the maintainer to recover
the exact tagged release. If only the GitHub Release failed, retry only that job.
