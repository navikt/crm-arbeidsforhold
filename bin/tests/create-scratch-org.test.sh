#!/usr/bin/env bash
set -euo pipefail

BIN_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="$(mktemp -d)"
ORIGINAL_PATH="$PATH"
trap 'rm -rf "$WORK_DIR"' EXIT

mkdir "$WORK_DIR/fake-bin"
cat > "$WORK_DIR/fake-bin/node" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$FORWARDED_ARGUMENTS"
exit "${FAKE_NODE_EXIT_CODE:-0}"
EOF
chmod +x "$WORK_DIR/fake-bin/node"

export FORWARDED_ARGUMENTS="$WORK_DIR/arguments.txt"
export PATH="$WORK_DIR/fake-bin:$PATH"

set +e
bash "$BIN_DIR/create-scratch-org.sh" --post-steps "deploy,data" "path with spaces"
status=$?
set -e

if [[ "$status" -ne 0 ]]; then
    echo "Expected the launcher to return zero; got $status" >&2
    exit 1
fi

expected="$(printf '%s\n' "$BIN_DIR/create-scratch-org.js" '--post-steps' 'deploy,data' 'path with spaces')"
actual="$(cat "$FORWARDED_ARGUMENTS")"
if [[ "$actual" != "$expected" ]]; then
    printf 'Unexpected forwarded arguments:\n%s\n' "$actual" >&2
    exit 1
fi

export FAKE_NODE_EXIT_CODE=23
set +e
bash "$BIN_DIR/create-scratch-org.sh" --dry-run
status=$?
set -e

if [[ "$status" -ne 23 ]]; then
    echo "Expected the launcher to preserve exit code 23; got $status" >&2
    exit 1
fi

export PATH="$ORIGINAL_PATH"
help="$(bash "$BIN_DIR/create-scratch-org.sh" --help)"
[[ "$help" == *"Usage: create-scratch-org"* ]] || { echo 'Missing compatibility help' >&2; exit 1; }

project="$WORK_DIR/project with spaces æøå"
mkdir -p "$project/force-app" "$project/dependency"
printf '%s\n' '{"packageDirectories":[{"path":"force-app","dependencies":[{"package":"dependency"}]},{"path":"dependency"}]}' > "$project/sfdx-project.json"
refresh="$(bash "$BIN_DIR/create-scratch-org.sh" --refresh-dependency-sources --dry-run --no-color --project-dir "$project")"
[[ "$refresh" == *"dependencies.refresh (dry run)"* ]] || { echo 'Missing refresh dry-run plan' >&2; exit 1; }
[[ "$refresh" == *"Would retrieve dependency"* ]] || { echo 'Expected fixture dependency in refresh plan' >&2; exit 1; }
[[ "$refresh" != *$'\033'* ]] || { echo 'No-color output contains ANSI escape codes' >&2; exit 1; }
[[ "$refresh" != *"org.create"* && "$refresh" != *"org.delete"* && "$refresh" != *"packages.install"* ]] || {
    echo 'Refresh unexpectedly planned an org or package operation' >&2
    exit 1
}

echo 'Bash launcher tests passed.'
