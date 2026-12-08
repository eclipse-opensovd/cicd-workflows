#!/bin/bash

# SPDX-FileCopyrightText: 2026 Copyright (c) Contributors to the Eclipse Foundation
#
# See the NOTICE file(s) distributed with this work for additional
# information regarding copyright ownership.
#
# This program and the accompanying materials are made available under the
# terms of the Apache License Version 2.0 which is available at
# https://www.apache.org/licenses/LICENSE-2.0
#
# SPDX-License-Identifier: Apache-2.0

set -euo pipefail

deps_file=${DEPS_FILE:-"DEPS.txt"}
tmp_root=${RUNNER_TEMP:-${TMPDIR:-/tmp}}
default_dash_version="1.1.0"
default_dash_sha256="ba4e84e1981f0e51f92a42ec8fc8b9668dabb08d1279afde46b8414e11752b06"
dash_version=${DASH_VERSION:-$default_dash_version}
if [[ "$dash_version" == "$default_dash_version" ]]; then
  dash_sha256=${DASH_SHA256:-$default_dash_sha256}
else
  dash_sha256=${DASH_SHA256:-}
fi
if [[ -z "$dash_sha256" ]]; then
  echo "DASH_SHA256 must be set when using a non-default Eclipse Dash version (${dash_version})"
  exit 1
fi
dash_jar=${DASH_JAR:-"${tmp_root}/eclipse-dash/org.eclipse.dash.licenses-${dash_version}.jar"}
dash_url=${DASH_URL:-"https://repo.eclipse.org/repository/dash-maven2-releases/org/eclipse/dash/org.eclipse.dash.licenses/${dash_version}/org.eclipse.dash.licenses-${dash_version}.jar"}
dash_summary=${DASH_SUMMARY:-"DASH_SUMMARY.txt"}
project=${PROJECT:-"automotive.opensovd"}
manifest_path=${MANIFEST_PATH:-"Cargo.toml"}
exclude_regex=${EXCLUDE_REGEX:-""}
read -r -a exclude_members <<< "${EXCLUDE_WORKSPACE_MEMBERS:-}"
dash_timeout=${DASH_TIMEOUT:-"300"}
dash_batch=${DASH_BATCH:-"25"}
dash_attempts=${DASH_ATTEMPTS:-"3"}
token=${1:-${DASH_TOKEN:-}}

# Ensure the summary file exists even when checks fail early so CI can upload it as artifact.
: > "$dash_summary"

echo "determining workspace members..."
workspace_members=$(
  cargo metadata --manifest-path "$manifest_path" --format-version 1 --no-deps --locked \
    | jq -r '.packages[].name'
)

exclude_args=()
for member in "${exclude_members[@]}"; do
  echo "excluding workspace member ${member} and its dependencies"
  exclude_args+=(--exclude "$member")
done

echo "creating 3rd party dependency list..."
cargo tree --manifest-path "$manifest_path" --workspace "${exclude_args[@]}" -e no-build,no-dev --prefix none --no-dedupe --locked \
  | { grep -v '^[[:space:]]*$' || true; } \
  | sed -E 's|^([^ ]+) v([^ ]+).*|\1 \2|' \
  | sort -u \
  | awk -v members="$workspace_members" \
      'BEGIN { n = split(members, m, "\n"); for (i = 1; i <= n; i++) ws[m[i]] = 1 } !($1 in ws)' \
  | { if [[ -n "$exclude_regex" ]]; then grep -v -E "$exclude_regex" || true; else cat; fi; } \
  | sed -E 's|^([^ ]+) ([^ ]+)$|crate/cratesio/-/\1/\2|' \
  > "$deps_file"

if [[ ! -s "$deps_file" ]]; then
  echo "No 3rd party dependencies found."
  exit 0
fi

verify_dash_jar() {
  echo "${dash_sha256}  ${dash_jar}" | sha256sum --check --status
}

if [[ -r "$dash_jar" ]] && ! verify_dash_jar; then
  echo "Eclipse Dash JAR file [${dash_jar}] does not match the expected SHA-256 checksum, downloading it again..."
  rm -f "$dash_jar"
fi

if [[ ! -r "$dash_jar" ]]; then
  echo "Eclipse Dash JAR file [${dash_jar}] not found, downloading version ${dash_version} from Eclipse repository..."
  mkdir -p "$(dirname "$dash_jar")"

  if command -v wget >/dev/null 2>&1; then
    wget --tries=3 --retry-connrefused --waitretry=2 -O "$dash_jar" "$dash_url"
  elif command -v curl >/dev/null 2>&1; then
    curl --fail --silent --show-error --location --retry 3 --retry-delay 2 --output "$dash_jar" "$dash_url"
  else
    echo "Neither wget nor curl is available on PATH"
    exit 127
  fi

  if [[ ! -s "$dash_jar" ]]; then
    echo "Failed to download Eclipse Dash JAR from ${dash_url}"
    exit 1
  fi

  if ! verify_dash_jar; then
    echo "SHA-256 checksum of downloaded Eclipse Dash JAR does not match the expected value ${dash_sha256}"
    echo "actual: $(sha256sum "$dash_jar" | cut -d ' ' -f 1)"
    rm -f "$dash_jar"
    exit 1
  fi

  echo "successfully downloaded and verified Eclipse Dash JAR to ${dash_jar}"
fi

args=(-jar "$dash_jar" -timeout "$dash_timeout" -batch "$dash_batch" -summary "$dash_summary")
if [[ -n "$token" ]]; then
  args=("${args[@]}" -review -token "$token" -project "$project")
fi
args=("${args[@]}" "$deps_file")

report() {
  echo "$1"
  if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
    echo "$1" >> "$GITHUB_STEP_SUMMARY"
  fi
}

dash_log="${tmp_root}/dash.log"
status=0
for ((attempt = 1; attempt <= dash_attempts; attempt++)); do
  echo "checking 3rd party licenses (attempt ${attempt}/${dash_attempts})..."
  : > "$dash_summary"
  status=0
  java "${args[@]}" 2>&1 | tee "$dash_log" || status=$?

  if [[ "$status" -eq 0 ]]; then
    exit 0
  fi
  # A non-empty summary is a real result; only retry when Dash failed without one,
  # e.g. on timeouts or errors of the license services.
  if [[ -s "$dash_summary" ]]; then
    break
  fi
  if ((attempt < dash_attempts)); then
    echo "Eclipse Dash License Tool failed with exit code ${status} without results, retrying in $((attempt * 30)) seconds..."
    sleep $((attempt * 30))
  fi
done

unvetted=$(grep -v -E ', approved, ' "$dash_summary" || true)
if [[ -n "$unvetted" ]]; then
  echo "::error::$(wc -l <<< "$unvetted") 3rd party dependencies could not be vetted"
  report ""
  report "### 3rd party dependencies that could not be vetted"
  report ""
  report "| Dependency | License | Status | Authority |"
  report "| --- | --- | --- | --- |"
  while IFS= read -r row; do
    report "$row"
  done < <(awk -F', ' '{ printf "| `%s` | %s | %s | %s |\n", $1, $2, $3, $4 }' <<< "$unvetted")
  report ""
  report "A committer has to request reviews for these dependencies by running the license check locally"
  report "with an Eclipse GitLab token, see"
  report "https://github.com/eclipse-opensovd/cicd-workflows#requesting-reviews-for-unvetted-dependencies"
else
  echo "::error::Eclipse Dash License Tool failed with exit code ${status} without reporting unvetted dependencies"
  report ""
  report "Eclipse Dash License Tool failed with exit code ${status} after ${dash_attempts} attempts and did not"
  report "report any unvetted dependencies. This usually means a license lookup did not finish within"
  report "${dash_timeout} seconds (\`timeout\` input) or a license service (Eclipse Foundation, ClearlyDefined)"
  report "was not reachable or returned an error."
  dash_errors=$(grep -E '(ERROR|Exception)' "$dash_log" || true)
  if [[ -n "$dash_errors" ]]; then
    report ""
    report "Errors reported by the Eclipse Dash License Tool:"
    report ""
    report '```'
    report "$dash_errors"
    report '```'
  fi
fi

exit "$status"
