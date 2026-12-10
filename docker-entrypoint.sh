#!/bin/sh
set -e

# Started as root: give the node user the bind-mounted temp dir, then
# re-run this script as node so updates and the server never run as root.
if [ "$(id -u)" = "0" ]; then
  chown -R node:node /app/temp
  export HOME=/home/node
  exec su-exec node "$0" "$@"
fi

if [ "$UPDATER_ENABLED" = "false" ] || [ "$UPDATER_ENABLED" = "0" ]; then
  echo "[amia] Updates disabled. Starting server..."
  exec "$@"
fi

# After a host reboot the container can start before DNS works, so wait up
# to 60s. If it never comes up, skip: the 24h updater catches up later.
# Each lookup is capped at 3s because a dead resolver can hang far longer.
deadline=$(($(date +%s) + 60))
until node -e "setTimeout(() => process.exit(1), 3000); require('dns').lookup('api.github.com', e => process.exit(e ? 1 : 0))" 2>/dev/null; do
  if [ "$(date +%s)" -ge "$deadline" ]; then
    echo "[amia] No DNS after 60s, skipping updates. Starting server..."
    exec "$@"
  fi
  sleep 2
done

echo "[amia] Updating yt-dlp..."
yt-dlp -U 2>&1 || echo "[amia] yt-dlp update failed (non-fatal)"

echo "[amia] Updating SomeDL..."
pip install --upgrade somedl -q 2>&1 || echo "[amia] SomeDL update failed (non-fatal)"

echo "[amia] Updates complete. Starting server..."
exec "$@"
