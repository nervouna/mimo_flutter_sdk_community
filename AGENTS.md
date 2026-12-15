# MiMo community Dart SDK

This project uses the orchestrate skill for development.

For v0.2.0 through v0.4.0 the maintainer authorized the orchestrator to create milestones, issues and comments, dispatch without individual spec approval, push branches, open and merge accepted PRs, tag and publish GitHub and pub.dev releases. Workers may commit and push only their assigned branch and open its PR. Use workspace-write with automatic review of scoped escalations. Only the orchestrator merges or releases. Never force-push or rebase.

Use one isolated worktree per issue from origin/main. Follow the PR template, include Closes #N and acceptance evidence. Keep secrets and local paths out of public artifacts. Tag pushes trigger pub.dev publishing.

Pure Dart 3, no Flutter required. Use stable Dart on PATH. Run dart pub get, dart test, dart analyze, dart tool/check_imports.dart and dart pub publish --dry-run for release checks. Live tests must be opt-in and use environment configuration. Never log keys or commit credentials.

Keep public exports in lib/mimo_flutter_sdk_community.dart. The client delegates to protocol services. Keep wire types under models, SSE under transport and exception mapping under errors. Preserve string model IDs. Keep README.md, README_ZH.md and example in sync.

For the post-0.4.0 maintenance of #27 and the ASR investigation, the same orchestration grants apply through reviewed merge only. No tag or package release.

For the community presentation and contribution setup, the maintainer authorizes issue tracking, direct dispatch, branches, comments, PRs, reviewed merges, GitHub description, homepage, topics and private vulnerability reporting. No release or license change.

For v0.5.0 through v1.0.0 the maintainer authorizes the orchestrator to create milestones, issues and comments, dispatch directly without individual spec approval, push branches, open and merge reviewed PRs, tag and publish GitHub and pub.dev releases. Workers may commit and push only their assigned branch and open its PR. Use workspace-write with automatic review of scoped escalations.
