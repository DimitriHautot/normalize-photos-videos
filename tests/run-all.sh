#!/usr/bin/env bash
# Lance toutes les suites de tests. Les copies de travail sont dans target/tests/.
cd "$(dirname "$0")" || exit 2
status=0
for suite in test-*.sh; do
  bash "$suite" || status=1
done
exit $status
