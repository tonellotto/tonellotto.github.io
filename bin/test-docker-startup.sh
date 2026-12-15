#!/bin/bash
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
site=$(mktemp -d)
export COMPOSE_FILE="$site/docker-compose.yml"
export COMPOSE_PROJECT_NAME="lockfile-test-$$"
container=
cleanup() {
    if [[ -n "$container" ]]; then docker compose down --timeout 1 --remove-orphans; fi
    rm -rf "$site"
}
trap cleanup EXIT

# Exercise the documented prebuilt-image path with a real, disposable bind mount.
cd "$site"
mkdir bin
cp "$repo/bin/entry_point.sh" bin/
cp "$repo"/{docker-compose.yml,Gemfile,Gemfile.lock} .
git init -q
git add Gemfile.lock
git -c user.name=test -c user.email=test@example.invalid commit -qm baseline
sed -i '/^  arm64-darwin$/d' Gemfile.lock
if git diff --quiet -- Gemfile.lock; then
    echo "Fixture lockfile was not modified" >&2
    exit 1
fi
expected=$(sha256sum Gemfile.lock)

printf 'title: initial\n' > _config.yml
printf '%s\n' '---' '---' '{{ site.title }}' > marker.txt
docker compose pull jekyll
container=$(docker compose run -d --no-deps --user "$(id -u):$(id -g)" -e HOME=/tmp jekyll)

wait_for_page() {
    for ((attempt=0; attempt<60; attempt++)); do
        if [[ $(docker exec "$container" curl -fsS --max-time 2 http://localhost:8080/marker.txt 2>/dev/null) == "$1" ]]; then
            return
        fi
        sleep 1
    done
    docker logs "$container" >&2
    return 1
}

wait_for_page initial
sha256sum --check <<< "$expected"

# A config-triggered restart must also leave an untracked lockfile alone.
git rm --cached -q Gemfile.lock
printf 'title: restarted\n' > _config.yml
wait_for_page restarted
sha256sum --check <<< "$expected"
