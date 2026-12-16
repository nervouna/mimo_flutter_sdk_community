# MiMo community Dart SDK

Use the full orchestrate skill for major milestones and other development outside routine monthly maintenance.

## Monthly upstream maintenance

Each scheduled run starts in a new cloud chat. Follow these steps directly. No local skill, milestone, parallel workers or usage metrics are required. The maintainer authorizes the scheduled orchestrator to carry out the following steps for useful, backward-compatible upstream updates.

1. Check main, the latest release and open issues and PRs. Compare `dart pub outdated`, dependency changelogs, Dart compatibility and official MiMo API and model announcements, including deprecations and `latest` aliases. If existing constraints cover the update and users gain nothing, explain why and stop without repository changes or a release.
2. For a justified change, create or reuse an issue and push an isolated branch from origin/main using the worktree rules below. Add tests, update both READMEs and examples as applicable, and document changes in CHANGELOG.md. Choose a semantic version for a package release.
3. Open a PR with evidence. Merge only after independent review accepts the current head and CI passes. Repeat review and CI after changes.
4. For a release, run all checks below on the exact merged commit. Confirm the version is unpublished and the tag is unused. After successful checks, push the matching version tag on that commit, monitor pub.dev publishing and create the GitHub Release. Download the published package and any release assets, verify checksums and contents against the release, and report links and results.

Stop and report any missing permission, failed check or uncertain release state. Ask the maintainer before breaking changes or unresolved product decisions.

## Shared project rules and prior grants

For v0.2.0 through v0.4.0 the maintainer authorized the orchestrator to create milestones, issues and comments, dispatch without individual spec approval, push branches, open and merge accepted PRs, tag and publish GitHub and pub.dev releases. Workers may commit and push only their assigned branch and open its PR. Use workspace-write with automatic review of scoped escalations. Only the orchestrator merges or releases. Never force-push or rebase.

Use one isolated worktree per issue from origin/main. Follow the PR template, include Closes #N and acceptance evidence. Keep secrets and local paths out of public artifacts. Tag pushes trigger pub.dev publishing.

Pure Dart 3, no Flutter required. Use stable Dart on PATH. Run dart pub get, dart test, dart analyze, dart tool/check_imports.dart and dart pub publish --dry-run for release checks. Live tests must be opt-in and use environment configuration. Never log keys or commit credentials.

Keep public exports in lib/mimo_flutter_sdk_community.dart. The client delegates to protocol services. Keep wire types under models, SSE under transport and exception mapping under errors. Preserve string model IDs. Keep README.md, README_ZH.md and example in sync.

For the post-0.4.0 maintenance of #27 and the ASR investigation, the same orchestration grants apply through reviewed merge only. No tag or package release.

For the community presentation and contribution setup, the maintainer authorizes issue tracking, direct dispatch, branches, comments, PRs, reviewed merges, GitHub description, homepage, topics and private vulnerability reporting. No release or license change.

For v0.5.0 through v1.0.0 the maintainer authorizes the orchestrator to create milestones, issues and comments, dispatch directly without individual spec approval, push branches, open and merge reviewed PRs, tag and publish GitHub and pub.dev releases. Workers may commit and push only their assigned branch and open its PR. Use workspace-write with automatic review of scoped escalations.
