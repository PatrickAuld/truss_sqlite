# SQLite for Truss

`patrickauld/sqlite` implements Truss's standard `SqliteQuery` contract using the system SQLite C API. It supports memory and file databases, prepared statements, bound parameters, typed row inspection, and transactions via SQL. The native integration has been exercised on x86-64 GNU/Linux with Truss commit `119633f64616a060929496c785d3eb3523d4bbbf` and its approved SQLite 3.40.1 binary.

## Use the provider

For a standalone application, copy `package.truss`, `package.proof` and `sqlite.truss` from this repository into the application’s `packages/patrickauld/sqlite/1.0.0/` directory. Bind the provider in the application’s own `package.truss`.

```truss
package "example" {
    requires SqliteQuery from "truss/database/sqlite/query" version "1.0.0"
    bind SqliteQuery to provider "patrickauld/sqlite" version "1.0.0"
}
```

```truss
function main() -> UInt8 imports Q = SqliteQuery effects { host_io } {
    let database = Q.open_file(&":memory:\0")
    let mutable statement = Q.prepare_one(database, &"SELECT ?1")
    let bound = Q.bind_integer(&mutable statement, 0, -42) == 0
    let matches = match Q.step(&mutable statement) {
        StepRow => match Q.column_integer(&statement, 0) {
            Some(value) => value == -42, None => false,
        },
        StepFailed => false, StepDone => false,
    }
    let finished = Q.finalize(statement)
    let status = Q.finalize_status(&finished)
    let closed = Q.close(finished)
    if bound and matches and status == 0 and closed { 0 } else { 1 }
}
```

On Linux amd64 the example uses Truss’s SQLite tool link profile. From the application directory, set `provider` to this repository and `bundle` to a private copy of the approved libraries described below. The native lock binds this application’s lock digest while retaining the approved library hashes.

```sh
target=x86_64-unknown-linux-gnu
truss lock --offline --target "$target" .
digest=$(sha256sum "package.$target.lock" | cut -d' ' -f1)
sed "3s/.*/package-lock $digest/" "$provider/qualification/boundary/package.$target.native.lock" > "$bundle/package.$target.native.lock"
truss build-native --linux-sqlite-tool --target "$target" . "$bundle" example
"$bundle/ld-linux-x86-64.so.2" --inhibit-cache --library-path "$bundle" "$bundle/example"
```

Prepare transfers the database owner to the statement, including on rejection. Finalize returns the database. Paths include their final NUL. SQL is a counted byte slice containing one statement. Bind positions and result columns start at zero. SQLite copies bound text and blobs, and the provider checks text for valid UTF-8 and embedded NUL. The result preserves each SQLite storage class. The contract exposes the REAL type tag, integer values, and counted bytes for TEXT and BLOB. A row expires on the next step.

[Qualification results and isolated retries](qualification/RESULTS.md)

## What is verified

| Property | Evidence |
|---|---|
| A valid zero-based parameter maps to exactly one greater and fits SQLite's signed integer API. Invalid indices map to a sentinel and bind returns RANGE. | Checked postcondition on `parameter_slot`, exercised by all four bind operations. Runtime cases include numbered gaps, repeated names and the maximum UInt32 index. |
| Native step results 100 and 101 mean ROW and DONE. Every other code means failure. | Postconditions on `classify_step`, `step_allowed` and `after_step` fix the result mapping, legal pre-step states, and recorded status after the native call. Runtime tests cover a second row, completion, terminal re-step and a real execution error propagated by finalize. |
| SQLite storage classes 1 through 5 map to integer, real, text, blob and null. Unknown tags and absent columns map to absent. | Exhaustive postcondition on `classify_column`. Runtime checks distinguish empty TEXT, empty BLOB and NULL and reject out-of-range reads. |
| The database owner moves into the statement and returns at finalize. | Truss resource checking and a negative client that tries to close a statement as a database. |
| The generated Linux image calls the qualified backend. | The native verifier checks the scoped ELF image and the locked loader, libc, libm and SQLite. Both compiler outputs execute against that bundle. |
| Transaction and SQL result behavior | Package fixtures cover copied bindings, rejection, row lifetime, commit, rollback and reopening. Four unmodified SQLite boundary scripts send each SQL statement through the Truss executable and compare every returned cell with SQLite's original expected results. |

The host supplies SQLite handle validity, SQLite's implementation of copied bindings, column memory lifetime, transaction behavior, and filesystem semantics. The proofs establish properties of the adapter under that interface. SQLite's own engine tests run at its C/Tcl interface. Its test-only VFS, allocator, pager controls, and other internal interfaces are outside `SqliteQuery`.

### Matching the C implementation

In `src/vdbeapi.c`, `sqlite3_bind_parameter_count` returns `Vdbe.nVar`. The bind routines subtract one from the C index, then `vdbeUnbind` rejects an index at or above `nVar`. This accounts for gaps such as `?3` and reuse of a slot by a repeated parameter name. The adapter proves the inverse index translation before the host call. The ROW/DONE and storage-class mapping postconditions use the constants in `src/sqlite.h.in`. The native integer getter runs only on an INTEGER cell, avoiding SQLite's implicit coercion.

The text and blob adapters pass the transient destructor to the 64-bit bind APIs. Follow `bindText` into `sqlite3VdbeMemSetStr` for the copy, and `sqlite3_finalize` into the reset/delete path for destruction and return of the final execution status. The stricter Truss lifecycle admits a native step only on a live, freshly prepared or row-ready statement. File hashes pin these implementation sites and the runner checks the Debian library's reported source ID through the Truss binding. [SQLite VDBE API](https://github.com/sqlite/sqlite/blob/1fdaa9d1a79b05503ee5243e360b9b5dea0ff25c/src/vdbeapi.c) · [SQLite value storage](https://github.com/sqlite/sqlite/blob/1fdaa9d1a79b05503ee5243e360b9b5dea0ff25c/src/vdbemem.c)

## Reproduce on x86-64 GNU/Linux

Install the [pinned Truss checkout](https://github.com/finiteloop/truss/tree/119633f64616a060929496c785d3eb3523d4bbbf) with its `tools/install-truss.sh` and put the installation's `bin` on PATH. Use [SQLite 3.40.1](https://github.com/sqlite/sqlite/tree/1fdaa9d1a79b05503ee5243e360b9b5dea0ff25c) as the SQLite source directory. The runner verifies the digests of the C interface, relevant implementation files and Tcl fixtures. These files also match Debian's patched source release `3.40.1-2+deb12u2`.

The bundle directory must contain the four files listed in each `*.native.lock`. Obtain `libsqlite3.so.0` from Debian amd64 `libsqlite3-0_3.40.1-2+deb12u2` and the loader, libc and libm from `libc6_2.36-9+deb12u14`. Extract with `dpkg-deb -x` and copy the resolved ELF files into one directory. The package runner stages fresh test directories and checks all binary pins before execution.

```sh
qualification/check.sh /path/to/bundle /path/to/sqlite-source
```

This replays the provider proof on both compiler stages for all three target locks, checks rejection of the invalid client, builds and verifies the native fixtures, and reruns all 6,482 boundary cases on each stage. It also attempts to prove five deliberately incorrect provider implementations. Each must fail at its corresponding proof obligation.

For SQLite's independent public engine suites, use a separate build directory and provide the Tcl development headers. The standard suite includes the fuzz corpus and the default Tcl suite. The release runner executes the configurations used by SQLite's fulltest target and records per-script counts in `testrunner.db`.

```sh
sqlite=/absolute/path/to/sqlite-source
mkdir sqlite-build && cd sqlite-build
"$sqlite/configure"
make -j4 testfixture sqlite3
make test
./testfixture "$sqlite/test/testrunner.tcl" --jobs 4 release
```

The provider and the two package runtime fixtures derive from the pinned Truss SQLite integration, copyright Bret Taylor, under the [Apache License 2.0](licenses/Truss-Apache-2.0.txt). This repository adds the checked mapping functions, standalone packaging and qualification against SQLite.
