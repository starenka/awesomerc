# Test / lint targets for the awesome config. Run `just` to list them.

default:
    @just --list

# Run every test file (plain `lua`, no awesome needed); fails if any file fails.
test:
    #!/usr/bin/env bash
    set -u
    rc=0
    for f in tests/test_*.lua; do
        echo "== $f"
        lua "$f" || rc=1
    done
    exit $rc

# Run a single test file, e.g. `just test-one blinker`.
test-one name:
    lua tests/test_{{name}}.lua

# Static analysis with luacheck (config in .luacheckrc).
lint:
    luacheck *.lua tests themes

# Syntax-check every Lua file with luac, without running it (rc.lua included).
syntax:
    #!/usr/bin/env bash
    set -u
    rc=0
    for f in *.lua tests/*.lua themes/*/*.lua; do luac -p "$f" || rc=1; done
    exit $rc

# Symlink the GTK/Qt/tray look from look/home into $HOME (see themes/starenka/look/README.md).
look:
    themes/starenka/look/install.sh

# Everything: syntax, lint, tests.
check: syntax lint test
