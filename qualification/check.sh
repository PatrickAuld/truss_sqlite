#!/bin/sh
set -eu
if [ "$#" -ne 2 ]; then
    echo "usage: $0 APPROVED_AMD64_BUNDLE SQLITE_3_40_1_SOURCE" >&2
    exit 2
fi
bundle=$(cd "$1" && pwd)
sqlite=$(cd "$2" && pwd)
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
target=x86_64-unknown-linux-gnu
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
(cd "$sqlite" && sha256sum -c "$root/qualification/sqlite-source.sha256")
mkdir "$work/provider" "$work/bin"
cp "$root"/package.* "$root/sqlite.truss" "$work/provider/"
for file in libsqlite3.so.0 libm.so.6 libc.so.6 ld-linux-x86-64.so.2; do
    cp -L "$bundle/$file" "$work/bin/"
done
for triple in aarch64-apple-darwin aarch64-unknown-linux-gnu "$target"; do
    truss-bootstrap proof check --target "$triple" "$work/provider"
    truss proof check --target "$triple" "$work/provider"
done

for fixture in tests/bindings tests/persistence tests/close-before-finalize qualification/boundary; do
    app=$work/provider/$fixture
    store=$app/packages/patrickauld/sqlite/1.0.0
    mkdir -p "$store"
    cp "$root/$fixture"/*.truss "$root/$fixture"/*.lock "$app/"
    cp "$root"/package.truss "$root"/package.proof "$root"/sqlite.truss "$store/"
    truss fetch --offline --locked --target "$target" "$app"
done
for compiler in truss-bootstrap truss; do
    "$compiler" test --target "$target" "$work/provider" --case close-before-finalize
done

for fixture in tests/bindings tests/persistence qualification/boundary; do
    app=$work/provider/$fixture
    native=package.$target.native.lock
    cp "$app/$native" "$work/bin/"
    profile=--linux-sqlite-query
    if [ "$fixture" = qualification/boundary ]; then profile=--linux-sqlite-tool; fi
    truss build-native "$profile" --target "$target" "$app" "$work/bin" bootstrap
    truss verify-native "$profile" --target "$target" --replay-only "$app" "$work/bin" bootstrap
    truss build-native --self-hosted "$profile" --target "$target" "$app" "$work/bin" self-hosted
    truss build-native --self-hosted "$profile" --target "$target" --replay-only "$app" "$work/bin" replay
    cmp "$work/bin/self-hosted" "$work/bin/replay"
    for image in bootstrap self-hosted; do
        cases=$work/${fixture##*/}-$image
        mkdir "$cases"
        if [ "$fixture" = qualification/boundary ]; then
            actual=$(cd "$cases" && env -i "$work/bin/ld-linux-x86-64.so.2" --inhibit-cache \
                --library-path "$work/bin" "$work/bin/$image" "SELECT sqlite_source_id()")
            test "$actual" = "2022-12-28 14:03:47 df5c253c0b3dd24916e4ec7cf77d3db5294cc9fd45ae7b9c5e82ad8197f3alt1"
            (cd "$cases" && tclsh "$root/qualification/boundary.tcl" "$sqlite" "$work/bin" "$image")
        else
            (cd "$cases" && env -i "$work/bin/ld-linux-x86-64.so.2" --inhibit-cache \
                --library-path "$work/bin" "$work/bin/$image")
        fi
    done
done
sh "$root/qualification/reject-mutations.sh"
