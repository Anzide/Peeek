#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p build.noindex
swiftc -module-cache-path build.noindex/Modules Sources/{Hold,Recognition,Speech}.swift Tests/main.swift -o build.noindex/tests
build.noindex/tests "$@"
python3 Tests/strings.py
