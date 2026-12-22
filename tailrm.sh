#!/usr/bin/env bash
set -euo pipefail

tailscale serve drain svc:photos
printf '%s\n' 'The Immich service is draining. Wait for active connections to finish.'
read -r -p 'Press Enter to clear its Tailscale configuration, or Ctrl-C to leave it drained. '
tailscale serve clear svc:photos
