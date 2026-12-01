#!/usr/bin/env bash
# Run the SDK on the build machine, selecting the runtime for the destination.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
dotnet publish "$here/host/Inkrail.csproj" -c Release -r "linux-${1:?Pass x64 or arm64}" \
    --self-contained true -p:DebugType=None -o "${2:?Pass a publish directory}"
