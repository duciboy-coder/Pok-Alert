#!/bin/bash
set -e
export LANG=fr_CH.UTF-8
export LC_ALL=fr_CH.UTF-8
cd "$(dirname "$0")"
PORT="${PORT:-4577}"

echo "Lancement de PokéAlert CH sur http://127.0.0.1:${PORT} ..."
(sleep 1.5 && open "http://127.0.0.1:${PORT}" >/dev/null 2>&1 || true) &
exec /usr/bin/ruby server.rb "${PORT}"
