#!/bin/sh
# Compiles each program in this folder on its own. Its first line says what the compiler must
# answer: `// expect: <text>`. Most must be refused; valid.blood shows the setup itself compiles.
#
# Usage: sh refusals/check.sh
set -eu

here=$(cd "$(dirname "$0")" && pwd)
root=$(dirname "$here")
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT

cp -R "$root/packages" "$stage/packages"
cp "$root/package.lock" "$stage/package.lock"
sed 's#members: .*#members: ["packages/*", "program"]#' "$root/workspace.blood" > "$stage/workspace.blood"
mkdir "$stage/program"
cat > "$stage/program/package.blood" <<'EOF'
Package {
    name: "program"
    deps: [
        Dep { name: "aorta", caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler] }
        Dep { name: "aorta.events", caps: [.Clock] }
        Dep { name: "aorta.orm", caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler] }
        Dep { name: "http", source: .Blood, caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler] }
        Dep { name: "sql", source: .Blood, caps: [.Clock] }
    ]
}
EOF

failed=0
for program in "$here"/*.blood; do
    name=$(basename "$program" .blood)
    expected=$(sed -n '1s#^// expect: ##p' "$program")
    if [ -z "$expected" ]; then
        echo "FAIL $name: its first line must be // expect: <text>"
        failed=1
        continue
    fi
    cp "$program" "$stage/program/program.blood"
    answer=$(cd "$stage" && blood check 2>&1) || true
    case "$answer" in
        *"$expected"*) echo "ok   $name" ;;
        *)
            echo "FAIL $name: expected \"$expected\", got:"
            echo "$answer" | sed 's/^/     /'
            failed=1
            ;;
    esac
done
exit "$failed"
