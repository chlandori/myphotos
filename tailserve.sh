#!/usr/bin/env bash
set -euo pipefail

tailscale serve --service=svc:photos --https=443 127.0.0.1:2283
