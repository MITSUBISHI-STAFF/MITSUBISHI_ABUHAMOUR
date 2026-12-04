#!/bin/zsh
# Double-click this file to start the Mechanic Scheduler and put it online.
# Leave the Terminal window open while you want the site to stay reachable.
cd "$(dirname "$0")" || exit 1
mkdir -p logs

PORT=$(/usr/bin/env node -e "try{console.log(require('./server.config.json').port)}catch(e){console.log(8787)}")

if ! /usr/sbin/lsof -ti tcp:$PORT >/dev/null 2>&1; then
  nohup /opt/homebrew/bin/node server.js > logs/server.log 2>&1 &
  sleep 1
fi

KEY=$(/usr/bin/env node -e "console.log(require('./server.config.json').accessKey)")
echo ""
echo "Local link:  http://localhost:$PORT/?key=$KEY"
echo ""

# Give the tunnel time to come up, then show the public link.
nohup /usr/bin/env npx --yes cloudflared tunnel --url "http://localhost:$PORT" --no-autoupdate > logs/tunnel.log 2>&1 &

URL=""
for i in {1..30}; do
  URL=$(/usr/bin/grep -oE 'https://[a-z0-9-]+\.trycloudflare\.com' logs/tunnel.log | /usr/bin/head -1)
  [ -n "$URL" ] && break
  sleep 1
done

if [ -n "$URL" ]; then
  LINK="$URL/?key=$KEY"
  echo "Public link: $LINK"
  echo ""
  echo "Open the public link on the other computer. The access key is built in."
  echo "$LINK" > online-link.txt
else
  echo "The public tunnel did not start yet. Check logs/tunnel.log, then run this again."
fi

echo ""
echo "Keep this Terminal window open. Press Ctrl+C and close it when you want to stop hosting."
wait
