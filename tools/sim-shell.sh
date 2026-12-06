#!/usr/bin/env bash
# Stand-in for the SDK's shell.exe, used by run.sh.
# The SDK loader runs under Linux Java and passes Linux file paths, which the
# Windows shell.exe cannot open. Translate any argument that is an existing
# Linux path into its Windows form, then hand over to the real shell.exe.
# The loader also wraps paths in literal quote characters; strip those first.
set -euo pipefail
: "${CIQ_REAL_SHELL:?must be set to the path of the SDK shell.exe}"

args=()
for a in "$@"; do
    a="${a#\"}"
    a="${a%\"}"
    if [[ "$a" == /* && -e "$a" ]]; then
        a="$(wslpath -w "$a")"
    fi
    args+=("$a")
done
exec "$CIQ_REAL_SHELL" "${args[@]}"
