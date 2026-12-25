#!/bin/bash
# Copyright 2026 The vertebra contributors
# SPDX-License-Identifier: Apache-2.0

# Runs vertebra on the W3C's XML Conformance Test Suite of 2013-09-23, and times it on documents that make work grow.
#
#   conformance/run.sh             fails if a case gives another result than expected.txt says, or a time grows too fast
#   conformance/run.sh --results   writes expected.txt anew: read what changed before you commit it
#
# The suite's files may not be passed on one by one, so its archive is fetched from the W3C and checked against its SHA-256. DATA
# names the folder for it. By default that is conformance/data, which git leaves alone.

set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
[ $# = 0 ] || [ "$*" = --results ] || { echo "usage: $0 [--results]" >&2; exit 2; }
sha256=9b61db9f5dbffa545f4b8d78422167083a8568c59bd1129f94138f936cf6fc1f
data=${DATA:-$PWD/data}
mkdir -p "$data"
if [ ! -f "$data/xmlts20130923.tar.gz" ]; then
  curl --fail --silent --show-error --location --output "$data/part" https://www.w3.org/XML/Test/xmlts20130923.tar.gz
  echo "$sha256  $data/part" | sha256sum --check --quiet
  mv "$data/part" "$data/xmlts20130923.tar.gz"
fi
echo "$sha256  $data/xmlts20130923.tar.gz" | sha256sum --check --quiet
unpacked=$(mktemp -d)
trap 'rm -r "$unpacked"' EXIT
tar -xzf "$data/xmlts20130923.tar.gz" -C "$unpacked"
../tools/bazel.sh build //:conformance
if [ "$*" = --results ]; then
  bazel-bin/conformance results "$unpacked/xmlconf" > "$unpacked/expected.txt"
  cp "$unpacked/expected.txt" expected.txt
  exit 0
fi
bazel-bin/conformance cases "$unpacked/xmlconf" expected.txt
bazel-bin/conformance times
