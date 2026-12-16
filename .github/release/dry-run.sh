#!/usr/bin/env bash
set -euo pipefail
status=0
output=$(dart pub publish --dry-run 2>&1) || status=$?
if (( status == 0 )); then
  echo "Package dry run passed."
  exit 0
fi

# Only accept pub's validation status and one exact duplicate warning.
# Strip routine progress and archive entries, keeping all diagnostics.
version=$(awk '$1 == "version:" {print $2}' pubspec.yaml)
diagnostics=$(sed -E '
  /^$/d
  /^Resolving dependencies\.\.\.$/d
  /^Downloading packages\.\.\.$/d
  /^Got dependencies!$/d
  /^Publishing mimo_flutter_sdk_community [^ ]+ to https:\/\/pub\.dev:$/d
  /^(│   |    )*(├──|└──) /d
  /^Total compressed archive size: [0-9.]+ [KM]?B\.$/d
  /^The server may enforce additional checks\.$/d
' <<< "$output")
expected="Package validation found the following potential issue:
* Version $version of package mimo_flutter_sdk_community already exists.
Package has 1 warning."
if [[ $status == 65 && -n $version && "$diagnostics" == "$expected" ]]; then
  echo "Only the current version was already published."
else
  echo "::error::Package dry run failed (exit $status). Run dart pub publish --dry-run locally for details."
  exit "$status"
fi
