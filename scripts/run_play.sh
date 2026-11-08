#!/bin/sh
# Start the NeuralPet play app on 127.0.0.1:8798 (docs/PLAY.md). Prints the sign-in link once.
# NEURALPET_PLAY=0 scripts/run_play.sh   -> read-only emergency mode.
cd "$(dirname "$0")/.." || exit 1
# NEURALPET_PLAY_HOSTS (extra allowed Host names, e.g. a named-tunnel hostname) lives in .env.
[ -z "$NEURALPET_PLAY_HOSTS" ] && NEURALPET_PLAY_HOSTS=$(sed -n 's/^NEURALPET_PLAY_HOSTS=//p' .env 2>/dev/null) && export NEURALPET_PLAY_HOSTS
exec uv run python -u -m neuralpet_play.server
