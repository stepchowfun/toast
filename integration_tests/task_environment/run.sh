#!/usr/bin/env bash
set -euxo pipefail

unset TOAST_TEST_ENVIRONMENT
"$TOAST" --read-local-cache false --write-local-cache false
