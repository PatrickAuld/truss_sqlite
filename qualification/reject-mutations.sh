#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp "$root/package.truss" "$work/"
target=x86_64-unknown-linux-gnu
reject() {
    operation=$1
    substitution=$2
    sed "$substitution" "$root/sqlite.truss" > "$work/sqlite.truss"
    if cmp -s "$root/sqlite.truss" "$work/sqlite.truss"; then exit 1; fi
    truss lock --target "$target" --offline "$work"
    for compiler in truss-bootstrap truss; do
        if "$compiler" proof update --target "$target" "$work" > "$work/log" 2>&1; then
            echo "$compiler accepted invalid $operation" >&2
            exit 1
        fi
        grep -F "$operation" "$work/log" >/dev/null || { cat "$work/log" >&2; exit 1; }
        grep -E 'could not prove|could not derive' "$work/log" >/dev/null || { cat "$work/log" >&2; exit 1; }
    done
    echo "Both checkers rejected invalid $operation"
}
reject parameter_slot 's/^        index + 1$/        index/'
reject classify_step 's/if code == ROW { return StepRow }/if code == ROW { return StepDone }/'
reject classify_column 's/if kind == 5 { return ColumnNull }/if kind == 5 { return ColumnBlob }/'
reject step_allowed 's/handle != 0 and (state == 0 or state == ROW)$/handle != 0 and (state == 0 or state == DONE)/'
reject after_step 's/if code == 0 { MISUSE } else { code }/if code == 0 { UInt32(0) } else { code }/'
