# Qualification results

Truss revision `119633f64616a060929496c785d3eb3523d4bbbf`. Native runtime on x86-64 GNU/Linux with Debian SQLite `3.40.1-2+deb12u2`, glibc `2.36-9+deb12u14`, and the binary hashes recorded in the native locks.

| Run | Observed result |
|---|---|
| Published provider proof | Both Truss stages accepted every target lock (Linux x86-64, Linux ARM64, Darwin ARM64). |
| Incorrect provider mutations | Both stages independently rejected each of five changes at the intended proof obligation. |
| Resource ownership | Both stages rejected closing a database while the statement owns it. |
| Linux native images | Bootstrap image verification and byte-identical self-hosted replay passed for all three programs. |
| Bindings, row access, cleanup, file persistence | Both executables passed each package fixture. |
| SQLite boundary1–boundary4 via Truss | 1,511 + 3,021 + 1,896 + 54 = 6,482 cases per compiler. All passed on both stages. |
| Truss bootstrap SQLite-specific Rust unit tests | 10 passed. |
| SQLite 3.40.1 standard upstream suite | 255,401 Tcl checks passed, 46,217 fuzzcheck cases passed, 339 sessionfuzz inputs ran without a crash. |
| SQLite upstream release matrix | 9,651 script/configuration jobs across 26 configurations. The combined run reported 8 errors out of 3,563,756 checks and one unfinished script. Both affected scripts passed in isolated retries. |

## Release-matrix exceptions

- `mmap/recovercorrupt2.test` reported eight assertion errors in the shared worker run. Its output included a table from another fixture in the recovery destination. Rerunning the same mmap configuration in a fresh directory passed all 18 checks.
- The worker executing `full/bigsort.test` exited before reporting. A separate run with the default allocator was killed with status 137. The unchanged script passed with the same testfixture executable and a file-backed heap (`libvmmalloc`), including the 300,000-row insert and index construction. SQLite reported 7,013,031,120 bytes of peak heap usage in the standalone retry. A second retry using the release runner’s exact `full` permutation also completed successfully.

SQLite's C/Tcl counts are for the public source build at `1fdaa9d1a79b05503ee5243e360b9b5dea0ff25c`. The Truss-driven counts use the locked Debian shared library. The nine reference files in `sqlite-source.sha256` also matched the extracted Debian source package. Only x86-64 GNU/Linux was executed natively.
