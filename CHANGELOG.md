# Changelog

The version is in the `VERSION` file and in the first comment of every
implementation (`OpenSubtitles Hash (OSHash) v2.0.0`).

## Unreleased

- The website hashes files in the browser: drop files or folders (with their
  subfolders), or pick them, and copy the hashes or download them as CSV.
  Nothing is uploaded. `public/oshash.js` is tested in CI on the same vectors.
- The large test files are now ZIP downloads, which every system can unpack:
  `large.zip` (new; `large.bin` no longer has to be built by hand) and `dummy.zip`
  (replaces `dummy.rar`; the file inside is the same). No implementation changed.
- GitHub Actions builds and tests all 55 implementations whenever they, the test
  files or the tools change, and deploys the site only if they pass. `tools/test_in_docker.sh` runs
  the same thing locally.

## 2.0.0 (2026-12-16)

**The algorithm did not change.** Any file that v2 hashes gets the same hash as
in v1, so those stored hashes stay valid. What changed is that v2 refuses files whose
hash would be meaningless, to keep wrong hashes out of databases. A refusal is an
error on stderr and a non-zero exit code, with no hash on stdout.

### All 55 implementations now refuse

| Reason | Why |
|--------|-----|
| File smaller than 131,072 bytes | The specification always required two 64 KB chunks, but 42 implementations did not check it |
| A 64 KB chunk cannot be read in full | Truncated file or read error; some implementations hashed whatever they got |
| First or last 64 KB is one repeated 8-byte pattern | All zeros, all `FF` or any other fill: a placeholder, or a download whose space is allocated but not yet written |
| Both chunks sum to zero (`hash == file_size`) | The content adds nothing to the hash |

### Breaking: `dummy.rar` is no longer a hash vector

The 4,295,033,890-byte file in `dummy.rar` (`61f7751fc2a72bfb`) ends in 4 GB of
zeros, so v2 refuses it. Implementations that return the old hash compute OSHash
correctly; they only lack the guard. The replacement for testing sizes past 2^32
is `large.bin` (5,000,000,000 bytes, `8e245d97a3141356`), made from
`breakdance.avi`.

A real file with more than 64 KB of padding at its end, such as some disc images,
is refused too.

### Added

- `tools/find_bad_hashes.sql`: finds bad hashes already stored in a database.
- `test-data/generate_guard_vectors.py`: test files for every guard.
- Every implementation is tested against files it must refuse, and the suite
  fails if a source file does not carry the current version.

### Security

- AWK, R, Standard ML, COBOL, Algol 68, Prolog and Rexx passed the file name to a
  shell without quoting it. A crafted name could run commands, and ordinary names
  with an apostrophe or `$` failed. Names are now quoted, and every implementation
  is tested with a hostile one.

### Fixed

- Common Lisp failed on names containing `[`, `*` or `\`, such as `[1080p]`.
- A failing implementation could abort the whole test suite instead of being
  reported.
- AWK and R read the size of a symbolic link instead of the file it points to.
- COBOL, Prolog, Rexx and Algol 68 used fixed file names in `/tmp`, so two runs at
  the same time could mix their data and print a wrong hash. Each run now uses a
  private temporary directory, or pipes in Prolog.
- Prolog and PowerShell exited with status 0 when the file could not be read.
- The Docker build failed because Pony no longer publishes Ubuntu 22.04 builds;
  it is now pinned to 0.65.0.
- The Scala test runs the class with `java`. The `scala` launcher read the data
  file as text and ran out of memory on large files.

## 1.0.0

The 55 implementations before versioning was introduced.
