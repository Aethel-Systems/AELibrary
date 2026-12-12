#!/usr/bin/env bash
# -----------------------------------------------------------------------------
# AELibrary test matrix.
#
#   tests/run_all.sh              macOS: build+run every Darwin test, and
#                                 build every Windows test for the PE target.
#   AEL_WIN_PASS=... tests/run_all.sh --windows
#                                 additionally run every Windows test on the
#                                 real Windows host through Aethelium's runner.
#
# The core library is resolved from <Aethelium>/Library, which setup.sh installs
# as an AELibrary checkout.
# -----------------------------------------------------------------------------
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
AETHELIUM="${AETHELIUM:-$ROOT/../Aethelium}"
AETHELC="${AETHELC:-$AETHELIUM/build/output/aethelc}"
OUT="$(mktemp -d "${TMPDIR:-/tmp}/aelibrary-tests.XXXXXX")"
trap 'rm -rf "$OUT"' EXIT

PASS=0
FAIL=0
ok()  { PASS=$((PASS + 1)); printf 'ok   %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }

[ -x "$AETHELC" ] || { echo "no compiler at $AETHELC" >&2; exit 2; }

run_darwin() {
    local src base exe out rc
    for src in "$ROOT"/Darwin/tests/*.ae; do
        [ -e "$src" ] || continue
        base="$(basename "$src" .ae)"
        exe="$OUT/$base"
        if ! "$AETHELC" "$src" --format macos -o "$exe" >"$OUT/$base.log" 2>&1; then
            bad "$base: compile: $(tail -2 "$OUT/$base.log" | tr '\n' ' ')"
            continue
        fi
        out="$("$exe" 2>&1)"; rc=$?
        if [ "$rc" -eq 0 ]; then
            ok "darwin/$base"
        else
            bad "darwin/$base: run rc=$rc out=$(printf '%s' "$out" | tr '\n' ' ' | head -c 160)"
        fi
    done
}

build_windows() {
    local src base exe
    for src in "$ROOT"/Windows/tests/*.ae; do
        [ -e "$src" ] || continue
        base="$(basename "$src" .ae)"
        exe="$OUT/$base.exe"
        if "$AETHELC" "$src" --format exe -o "$exe" >"$OUT/$base.win.log" 2>&1; then
            ok "pe/$base"
        else
            bad "pe/$base: compile: $(tail -2 "$OUT/$base.win.log" | tr '\n' ' ')"
        fi
    done
}

if [ "$(uname -s)" = "Darwin" ]; then
    run_darwin
else
    echo "skip: Darwin tests need a macOS host"
fi
build_windows

if [ "${1:-}" = "--windows" ]; then
    if [ -z "${AEL_WIN_PASS:-}" ]; then
        echo "AEL_WIN_PASS is not set; skipping the real-machine run" >&2
    else
        ( cd "$AETHELIUM" && AEL_WIN_PASS="$AEL_WIN_PASS" \
            bash tests/windows/run_windows_tests.sh "$ROOT"/Windows/tests/*.ae )
        rc=$?
        [ "$rc" -eq 0 ] && ok "windows: real-machine suite" || bad "windows: real-machine suite rc=$rc"
    fi
fi

echo "RESULT: PASS=$PASS FAIL=$FAIL"
[ "$FAIL" -eq 0 ]
