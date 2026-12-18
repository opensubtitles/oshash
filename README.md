# OSHash — OpenSubtitles Hash

[![CI](https://github.com/opensubtitles/oshash/actions/workflows/ci.yml/badge.svg)](https://github.com/opensubtitles/oshash/actions/workflows/ci.yml)

The **OpenSubtitles Hash** (OSHash) is a fast file identification algorithm used by [OpenSubtitles](https://www.opensubtitles.org) to match video files with subtitles. This repository contains **55 verified implementations** across every major programming language, a test suite, and a reference website.

**Website:** [opensubtitles.github.io/oshash](https://opensubtitles.github.io/oshash) — also hashes your files in the browser (drop files or folders; nothing is uploaded)

## Algorithm

```
hash = file_size + sum_uint64_le(first_64KB) + sum_uint64_le(last_64KB)
```

1. Start with the file size as a 64-bit unsigned integer
2. Read the first 64 KB (65,536 bytes) as 8,192 little-endian `uint64` values and add them to the hash
3. Read the last 64 KB the same way and add them to the hash
4. All arithmetic wraps at 64 bits (unsigned overflow)

**Minimum file size:** 128 KB (131,072 bytes). Only 128 KB of data is ever read, regardless of file size — hashing a 50 GB file takes the same time as a 200 KB file.

**Origin:** First implemented in [Media Player Classic](https://github.com/mpc-hc/mpc-hc) by Gabest ([original source](https://github.com/mpc-hc/mpc-hc/blob/develop/src/mpc-hc/SubtitlesProvidersUtils.cpp#L791)).

## Safety guards

Since v2.0.0 every implementation refuses to hash a file when the result would be meaningless. The algorithm itself is unchanged; see the [changelog](CHANGELOG.md).

| Refused when | Catches |
|--------------|---------|
| The file is smaller than 131,072 bytes | Files without two full chunks |
| A 64 KB chunk cannot be read in full | Truncated files, read errors |
| The first or last 64 KB is one repeated 8-byte pattern | Placeholders and unfinished downloads (all zeros, all `FF`, any other fill) |
| Both chunks sum to zero (`hash == file_size`) | Content that adds nothing to the hash |

The guards only see the first and last 64 KB. A download with a hole in the middle still gets a hash, so hash files only once they are complete.

**If you store hashes**, check submissions on the server too, because older clients have no guards. [`tools/find_bad_hashes.sql`](tools/find_bad_hashes.sql) finds bad hashes from the hash and file size alone.

## Implementations

| Category | Languages |
|----------|-----------|
| **Systems** | [C](implementations/c/oshash.c), [C++](implementations/cpp/oshash.cpp), [Rust](implementations/rust/src/main.rs), [Zig](implementations/zig/oshash.zig), [Go](implementations/go/oshash.go), [D](implementations/d/oshash.d), [Nim](implementations/nim/oshash.nim), [Crystal](implementations/crystal/oshash.cr), [Swift](implementations/swift/oshash.swift), [Odin](implementations/odin/oshash.odin), [Pony](implementations/pony/oshash.pony) |
| **JVM** | [Java](implementations/java/OSHash.java), [Kotlin](implementations/kotlin/oshash.kt), [Scala](implementations/scala/oshash.scala), [Groovy](implementations/groovy/oshash.groovy), [Clojure](implementations/clojure/oshash.clj) |
| **.NET** | [C#](implementations/csharp/oshash.cs), [F#](implementations/fsharp/oshash.fsx) |
| **Scripting** | [Python](implementations/python/oshash.py), [JavaScript](implementations/nodejs/oshash.js), [TypeScript](implementations/typescript/oshash.ts), [Ruby](implementations/ruby/oshash.rb), [PHP](implementations/php/oshash.php), [Perl](implementations/perl/oshash.pl), [Lua](implementations/lua/oshash.lua), [Elixir](implementations/elixir/oshash.exs), [R](implementations/r/oshash.R), [Dart](implementations/dart/oshash.dart), [Julia](implementations/julia/oshash.jl), [Raku](implementations/raku/oshash.raku) |
| **Shell** | [Bash](implementations/bash/oshash.sh), [PowerShell](implementations/powershell/oshash.ps1), [AWK](implementations/awk/oshash.awk), [Tcl](implementations/tcl/oshash.tcl) |
| **Functional** | [Haskell](implementations/haskell/oshash.hs), [OCaml](implementations/ocaml/oshash.ml), [Common Lisp](implementations/lisp/oshash.lisp), [Erlang](implementations/erlang/oshash.erl), [Scheme](implementations/scheme/oshash.scm), [Racket](implementations/racket/oshash.rkt), [Standard ML](implementations/sml/oshash.sml) |
| **Logic / OO / stack** | [Prolog](implementations/prolog/oshash.pl), [Smalltalk](implementations/smalltalk/oshash.st), [Forth](implementations/forth/oshash.fs), [Rexx](implementations/rexx/oshash.rexx) |
| **Other** | [Ada](implementations/ada/oshash.adb), [Algol 68](implementations/algol68/oshash.a68), [COBOL](implementations/cobol/oshash.cob), [Modula-2](implementations/modula2/oshash.mod), [Objective-C](implementations/objc/oshash.m), [Pascal](implementations/pascal/oshash.pas), [Vala](implementations/vala/oshash.vala), [Fortran](implementations/fortran/oshash.f90), [V](implementations/vlang/oshash.v), [x86-64 Assembly](implementations/asm/oshash.asm) |

> **Ada**, **Algol 68**, **COBOL**, **Forth**, **Modula-2**, **Objective-C**, **Odin**, **Pony**, **Prolog**, **Racket**, **Rexx**, **Scheme** (Gambit), **Smalltalk** and **Standard ML** are built inside a throwaway Docker image (no host toolchain) — run `bash tools/build_docker_langs.sh` once; pass `--rmi` to delete the image afterwards. The resulting binaries run on the host on their own.

Every implementation:
- Takes a file path as a CLI argument
- Prints the 16-character lowercase hex hash to stdout
- Refuses unsafe files (see [Safety guards](#safety-guards)) with an error on stderr and a non-zero exit code
- Carries its version in the first comment
- Has been verified against the canonical reference files (`breakdance.avi` and the 5 GB `large.bin`, whose size exceeds 2^32)

## Test Vectors

| File | Size (bytes) | Expected Hash |
|------|-------------|---------------|
| `breakdance.avi` | 12,909,756 | `8e245d9679d31e12` |
| `large.bin` (from `large.zip`) | 5,000,000,000 | `8e245d97a3141356` |
| `dummy.bin` (from `dummy.zip`) | 4,295,033,890 | must be refused (was `61f7751fc2a72bfb` in v1) |

`large.bin` is the first and last 64 KB of `breakdance.avi` with zeros in between. `large.zip` (4.7 MB)
unpacks to 5 GB and `dummy.zip` (4.0 MB) to 4.3 GB, so check your free disk space first.

Download test files from the [reference page](https://opensubtitles.github.io/oshash/#test-vectors).

## Quick Start

### Use an implementation

```bash
# Python
python3 implementations/python/oshash.py /path/to/video.mkv

# Node.js
node implementations/nodejs/oshash.js /path/to/video.mkv

# Go (compile first)
go build -o oshash implementations/go/oshash.go
./oshash /path/to/video.mkv
```

### Run the test suite

```bash
# Generate test files
python3 test-data/generate_testfile.py

# Test the languages installed on this machine (the others are skipped)
bash test_all.sh

# Test all 55, with every toolchain in Docker (what CI runs, about 15 GB of disk)
bash tools/test_in_docker.sh --rmi
```

### Run the website locally

```bash
npm install
node server.js --dev    # http://localhost:3005 with live reload
```

## Adding a New Language

1. Create `implementations/{lang}/oshash.{ext}` — CLI program: takes file path, prints 16-char hex hash, implements the safety guards, and has `OpenSubtitles Hash (OSHash) v<VERSION>` in its first comment
2. Add a `run_test` entry in `test_all.sh`
3. Add the source file mapping in `server.js`
4. Add the language to the `LANGUAGES` array in `public/app.js`
5. Run `bash test_all.sh` to verify

## Security Notice

OSHash is **not** a cryptographic hash. It is designed for speed, not security. Do not use it for integrity verification or authentication. Two files with the same size, same first 64 KB, and same last 64 KB will produce the same hash regardless of content in between. See the [security analysis](https://opensubtitles.github.io/oshash/#security) for details.

## License

MIT
