#!/usr/bin/env bash
set -euo pipefail

readme=README.md
start='<!-- last-run -->'
end='<!-- /last-run -->'

if [ "$(grep -cxF "$start" "$readme")" != 1 ] || [ "$(grep -cxF "$end" "$readme")" != 1 ]; then
  echo "::error::$readme needs exactly one '$start' line and one '$end' line"
  exit 1
fi

stamp="$(date -u '+%Y-%m-%d %H:%M UTC')"
LINE="${LINE} at ${stamp}" perl -0pi -e \
  's/^\Q<!-- last-run -->\E\n.*?^\Q<!-- \/last-run -->\E$/<!-- last-run -->\n$ENV{LINE}\n<!-- \/last-run -->/ms' \
  "$readme"

git config user.name 'github-actions[bot]'
git config user.email '41898282+github-actions[bot]@users.noreply.github.com'
git add "$readme"
git commit -m "chore(readme): record run #${GITHUB_RUN_NUMBER}"

for attempt in 1 2 3; do
  git push origin "HEAD:${GITHUB_REF_NAME}" && exit 0
  echo "push attempt $attempt failed, rebasing onto the latest ${GITHUB_REF_NAME}"
  git pull --rebase origin "$GITHUB_REF_NAME"
done
echo "::error::could not push the README update"
exit 1
