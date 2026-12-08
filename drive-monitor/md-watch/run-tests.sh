#!/bin/sh
# Run the bats suite inside Alpine (same userland as the md-watch image).
cd "$(dirname "$0")" && exec docker run --rm -v "$PWD:/code" -w /code bats/bats:latest "${@:-tests/}"
