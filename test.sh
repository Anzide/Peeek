#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p build
swiftc -module-cache-path build/Modules Sources/{Hold,Recognition,Speech}.swift Tests/main.swift -o build/tests
build/tests "$@"
python3 Tests/strings.py
