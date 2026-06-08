# Session Report — Self-Contained Offline Build of Bear

**Date:** 2026-06-08
**Repository:** `/home/sunjoo.park/workspace/Bear` (branch `linux-stdcxxfs`, Bear 3.1.6)
**Author:** sunjoo.park@rebellions.ai

## Objective

Produce a **single self-contained source tarball** of Bear that bundles every
build dependency — including gRPC's submodules — so a recipient can extract it,
point CMake at an install prefix, and build **fully offline** without fetching
any additional modules.

## Deliverables

| File | Description |
|------|-------------|
| `dist/bear-3.1.6-offline.tar.gz` | Self-contained Bear source + all vendored dependencies (95 MB) |
| `dist/build-bear-offline.sh`     | One-step script: extract → configure prefix → build → install |
| `dist/SESSION-REPORT.md`         | This report |

## Background

Bear uses a CMake *superbuild*: `third_party/*/CMakeLists.txt` first looks for
each dependency as a system package, and if absent falls back to downloading and
building it via `ExternalProject_Add`. On this machine none of the deps
(grpc/protobuf, fmt, spdlog, nlohmann_json, gtest) nor `protoc` /
`grpc_cpp_plugin` are installed, so all are normally fetched from the network at
build time. That network step is what the tarball eliminates.

## What was done

1. **Staged a clean source tree** via `git archive HEAD` (excludes `build/` and
   `.git`) into `bear-3.1.6/`.

2. **Vendored every dependency** inside `third_party/`, at the exact versions the
   build expects:

   | Dependency      | Version | Vendored as | Verified |
   |-----------------|---------|-------------|----------|
   | nlohmann/json   | 3.11.3  | `third_party/nlohmann_json/json-3.11.3.tar.gz` | MD5 matches config |
   | fmt             | 11.0.2  | `third_party/fmt/fmt-11.0.2.tar.gz`            | MD5 matches config |
   | spdlog          | 1.14.1  | `third_party/spdlog/spdlog-1.14.1.tar.gz`      | MD5 matches config |
   | googletest      | 1.14.0  | `third_party/googletest/googletest-1.14.0.tar.gz` | MD5 matches config |
   | gRPC            | 1.49.2  | `third_party/grpc/grpc-src/` (full tree) | submodules populated, `.git` stripped |

   gRPC was cloned with `--recurse-submodules --shallow-submodules`; all
   submodules (protobuf, abseil-cpp, boringssl, re2, zlib, c-ares, upb, xxhash,
   …) are checked out. `.git` directories were removed to shrink the tree
   (677 MB → 464 MB).

3. **Patched the superbuild to read local sources** (no network):
   - The four tarball deps: `URL https://…` → `URL ${CMAKE_CURRENT_SOURCE_DIR}/<archive>`
     (the `URL_HASH MD5=…` integrity checks were kept).
   - gRPC: replaced the git download
     (`GIT_REPOSITORY` / `GIT_TAG` / `GIT_SUBMODULES` / `GIT_SHALLOW`) with
     `SOURCE_DIR ${CMAKE_CURRENT_SOURCE_DIR}/grpc-src` + `DOWNLOAD_COMMAND ""`.

   The system-package `find_package` checks were left intact, so if the target
   machine *does* have a dep installed it is used; otherwise the vendored copy is
   the fallback. Either way, no download occurs.

4. **Added `BUILD-OFFLINE.md`** to the tree documenting the build command.

5. **Packed** the tree into `bear-3.1.6-offline.tar.gz`.

## Verification

Extracted the tarball into a fresh directory, exported **bogus HTTP/HTTPS
proxies** (`http_proxy=https_proxy=http://127.0.0.1:9`) so any network call would
fail immediately, then ran the full configure → build → install:

- gRPC reported `No download step` and built from the vendored tree.
- json / fmt / spdlog / googletest verified + extracted from the local tarballs.
- Unit tests (vendored googletest) ran as part of the build.
- Installed to the prefix; `bin/bear --version` printed **`bear 3.1.6`**.
- Exit code 0, **zero network access**.

## How to build (recipient)

One step:

```sh
./build-bear-offline.sh "$HOME/.local"          # <- your install prefix
```

Or manually:

```sh
tar xzf bear-3.1.6-offline.tar.gz && cd bear-3.1.6
cmake -B build -S . -DCMAKE_INSTALL_PREFIX=/your/prefix -DENABLE_FUNC_TESTS=OFF
cmake --build build --parallel
cmake --install build
```

## Caveats

- **Functional tests stay OFF** (`-DENABLE_FUNC_TESTS=OFF`). They rely on the
  `lit` Python package installed via pip, which cannot be vendored as a C++
  source archive. Unit tests (googletest) are fully offline and remain on by
  default; disable with `-DENABLE_UNIT_TESTS=OFF` if desired.
- Building gRPC from source is CPU/time intensive — use `--parallel`.
- A C++17 compiler, CMake ≥ 3.12, and `pkg-config` must be present on the
  target machine (these are toolchain prerequisites, not downloadable modules).
