#!/usr/bin/env bash
#
# build-bear-offline.sh — one-step offline build of Bear from the
# self-contained source tarball (bear-3.1.6-offline.tar.gz).
#
# Every dependency (gRPC + submodules, protobuf, abseil, boringssl, fmt,
# spdlog, nlohmann/json, googletest) is vendored inside the tarball, so this
# runs with NO network access.
#
# Usage:
#   ./build-bear-offline.sh <install-prefix> [tarball] [jobs]
#
#   <install-prefix>   Where to install Bear (e.g. /opt/bear or $HOME/.local)
#   [tarball]          Path to the source tarball
#                      (default: ./bear-3.1.6-offline.tar.gz next to this script)
#   [jobs]             Parallel build jobs (default: all CPUs)
#
# Example:
#   ./build-bear-offline.sh "$HOME/.local"
#
set -euo pipefail

PREFIX="${1:-}"
if [[ -z "$PREFIX" ]]; then
    echo "Usage: $0 <install-prefix> [tarball] [jobs]" >&2
    exit 2
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARBALL="${2:-$SCRIPT_DIR/bear-3.1.6-offline.tar.gz}"
JOBS="${3:-$(nproc 2>/dev/null || echo 4)}"

SRC_DIR_NAME="bear-3.1.6"
WORK_DIR="$SCRIPT_DIR/$SRC_DIR_NAME"

# Make install-prefix absolute (CMake requires it).
mkdir -p "$PREFIX"
PREFIX="$(cd "$PREFIX" && pwd)"

echo ">>> Install prefix : $PREFIX"
echo ">>> Tarball        : $TARBALL"
echo ">>> Parallel jobs  : $JOBS"

# 1. Extract the source tree (skip if already extracted).
if [[ ! -d "$WORK_DIR" ]]; then
    [[ -f "$TARBALL" ]] || { echo "ERROR: tarball not found: $TARBALL" >&2; exit 1; }
    echo ">>> Extracting $TARBALL ..."
    tar -xzf "$TARBALL" -C "$SCRIPT_DIR"
else
    echo ">>> Reusing existing source tree: $WORK_DIR"
fi

cd "$WORK_DIR"

# 2. Configure (Release, with the requested prefix).
#    Functional tests are OFF: they need the 'lit' pip package, which is not
#    vendored. Unit tests (googletest) build from vendored source and stay on.
echo ">>> Configuring ..."
cmake -B build -S . \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="$PREFIX" \
    -DENABLE_FUNC_TESTS=OFF

# 3. Build everything (deps + Bear).
echo ">>> Building (this compiles gRPC from source; be patient) ..."
cmake --build build --parallel "$JOBS"

# 4. Install into the prefix.
echo ">>> Installing to $PREFIX ..."
cmake --install build

echo
echo ">>> Done. Installed Bear:"
"$PREFIX/bin/bear" --version
echo ">>> Binary: $PREFIX/bin/bear"
