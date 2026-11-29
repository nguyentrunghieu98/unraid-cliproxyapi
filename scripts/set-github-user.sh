#!/bin/bash
# Replace the YOUR_GITHUB_USER placeholder in every template, script and README.
# Usage: scripts/set-github-user.sh <github-username>
set -euo pipefail
[ $# -eq 1 ] || { echo "Usage: $0 <github-username>" >&2; exit 1; }
cd "$(dirname "$0")/.."
grep -rl --exclude=set-github-user.sh YOUR_GITHUB_USER . --exclude-dir=.git | xargs -r sed -i "s/YOUR_GITHUB_USER/$1/g"
echo "Done. Remaining placeholders: $(grep -r --exclude=set-github-user.sh --exclude-dir=.git -c YOUR_GITHUB_USER . | awk -F: '{s+=$2} END {print s+0}')"
