# Exposing the viewer

No Cloudflare tunnel was created or changed by this project. The viewer binds `127.0.0.1:8797`
(override with `NEURALPET_PORT`) and needs the token in `.env` (`NEURALPET_TOKEN`).

If the human decides to expose it through an existing named tunnel, add an ingress rule like this
to that tunnel's `config.yml` (hostname is a placeholder):

```yaml
ingress:
  - hostname: neuralpet.example.com
    service: http://127.0.0.1:8797
  - service: http_status:404
```

**Before exposing:** turn on **Cloudflare Access** for that hostname (an Access application with an
allow policy for your own identity only). The URL token is a second layer, not a substitute: it is
visible in browser history and in any shared link. Rotate it by deleting the `NEURALPET_TOKEN` line
from `.env` and restarting the server.

## Why it was not reachable (2026-11-06)

1. The viewer was not running: I stopped it after a test in session 1. It is now running detached.
   Check with `lsof -nP -iTCP:8797 -sTCP:LISTEN`; restart with
   `nohup uv run python -u viewer/server.py > .viewer.log 2>&1 &`.
2. No running cloudflared points at 8797. This Mac runs one named tunnel (managed from the Cloudflare
   dashboard via a token file) and several quick tunnels for other ports (8765, 8090, 8642, 8060,
   47821).
   - **To expose the viewer:** in the dashboard, add a Public Hostname to that named tunnel with
     service `http://127.0.0.1:8797`, protected by Cloudflare Access.
   - cloudflared runs on this same Mac, so the viewer's 127.0.0.1-only binding is fine. Do not
     change it to 0.0.0.0.
3. The page streams live state with Server-Sent Events (`/stream`). If the page loads but the arena
   stays empty behind the tunnel, look for something in front buffering the stream.

## Quick tunnel in use (2026-11-06, on the human's explicit request)

The human asked to "use Cloudflare tunnel for it". This overrides the CLAUDE.md rule for this one
purpose. To keep the change minimal and reversible, I started a **quick tunnel**:

    nohup cloudflared tunnel --config /dev/null --no-autoupdate --url http://127.0.0.1:8797 > .tunnel.log 2>&1 &

- It gives a random `https://<words>.trycloudflare.com` URL (in `.tunnel.log`, gitignored). Open it
  with `/?t=<NEURALPET_TOKEN>`.
- It does **not** touch the named tunnel or the Cloudflare account. Stop it with
  `pkill -f "url http://127.0.0.1:8797"`.
- **The URL changes every restart and dies on reboot.**
- **Quick tunnels cannot sit behind Cloudflare Access**, so the URL token is the only gate. The page is
  read-only.
- For a stable, Access-protected address, use the named-tunnel route above.

## Why the viewer "did not work well" through the tunnel (measured 2026-11-06)

The viewer used Server-Sent Events. Through the tunnel the event stream was held in **128 KiB
blocks**: with small messages nothing arrived for 27 s, then exactly 131,072 bytes at once.
- The original 16.8 KB-per-update stream filled a block every ~0.8 s, so it looked live but jerky
  (and cost ~1.3 Mbit/s).
- `no-transform`, `X-Accel-Buffering: no` and chunked encoding did not help.

**Fix:** the page now polls `/state?t=…&since=<step>` (~5×/s, one request in flight). History points
are sent incrementally. Each update is ~0.4 KB; median latency through the tunnel is 59 ms (20 polls).

## 2026-11-07: start scripts, reboots, and the play app
- `scripts/run_viewer.sh` starts the research viewer (127.0.0.1:8797, read-only). `scripts/run_play.sh`
  starts the play app (127.0.0.1:8798, has write endpoints; security model in docs/PLAY.md).
- launchd templates (not installed, not loaded): `scripts/ai.neuralpet.viewer.plist.template`,
  `scripts/ai.neuralpet.play.plist.template`. Fill in `REPO` and `UVDIR`, copy to `~/Library/LaunchAgents/`,
  `launchctl load` it. Then the app restarts at login and when it exits.
- The current quick tunnel and its token are the human's live access. I did not rotate the token, stop
  the tunnel, or change anything at Cloudflare.
- To expose the play app the same way you would use a quick tunnel to `http://127.0.0.1:8798` (the app
  accepts `*.trycloudflare.com` hosts), or better a named-tunnel hostname listed in
  `NEURALPET_PLAY_HOSTS`, behind **Cloudflare Access**:
  ```yaml
  ingress:
    - hostname: pet.example.com          # placeholder
      service: http://127.0.0.1:8798
    - service: http_status:404
  ```
  The play app has write actions. With a quick tunnel the token is its only gate (plus rate limits),
  so treat the link like a password.

## 2026-11-08: named tunnel + Cloudflare Access (done by the human), tokens rotated
- The human added `neuralpet.armymacdomain3069.uk` → `http://127.0.0.1:8797` and `pet.armymacdomain3069.uk`
  → `http://127.0.0.1:8798` to the dashboard-managed tunnel `macbook-tunnel`, with Cloudflare Access in front.
- Checked without signing in: both return 302 to the Access login (`*.cloudflareaccess.com`). A first check,
  before the policy was fixed, reached the origins directly; nothing was changed until Access redirected.
- Then: both tokens rotated (lines deleted from `.env`, servers restarted), `NEURALPET_PLAY_HOSTS=pet.armymacdomain3069.uk`
  set in `.env` (`scripts/run_play.sh` reads it), the 8797 quick tunnel stopped. Old token links no longer work.
  Locally: new viewer token 200, wrong token 403; play app accepts Host `pet.…`, rejects others with 421.
