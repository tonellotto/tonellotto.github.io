#!/bin/bash
set -euo pipefail

echo "Entry point script running"

CONFIG_FILE=_config.yml

start_jekyll() {
    # Respect the workspace's lockfile, including uncommitted dependency changes.
    # Without a lockfile, leave Bundler's normal first-run behavior intact.
    if [[ -f Gemfile.lock ]]; then
        export BUNDLE_FROZEN=true
    fi
    exec bundle exec jekyll serve --watch --port=8080 --host=0.0.0.0 --livereload --verbose --trace --force_polling
}

while true; do
    start_jekyll &
    jekyll_pid=$!
    inotifywait -q -e modify,move,create,delete "$CONFIG_FILE"
    echo "Change detected to $CONFIG_FILE, restarting Jekyll"
    kill -KILL "$jekyll_pid" 2>/dev/null || true
    wait "$jekyll_pid" 2>/dev/null || true
done
