<!--
SPDX-FileCopyrightText: 2025 Copyright (c) Contributors to the Eclipse Foundation

See the NOTICE file(s) distributed with this work for additional
information regarding copyright ownership.

This program and the accompanying materials are made available under the
terms of the Apache License Version 2.0 which is available at
https://www.apache.org/licenses/LICENSE-2.0

SPDX-License-Identifier: Apache-2.0
-->

# Reusable GitHub Actions Workflows

This repository contains **reusable GitHub Actions workflows** and **composite actions** designed to standardize CI/CD processes across multiple repositories in the Eclipse OpenSOVD project.

## Features

- 🔍 **Comprehensive Code Quality Checks**: YAML, Python, Rust, and TOML formatting and linting
- 📝 **Automated License Headers**: Automatically adds and validates Apache 2.0 license headers
- 🚀 **Fast Execution**: Uses modern tools like `uv`, `ruff`, and `taplo` for speed
- 🔧 **Auto-fix with Validation**: Formatters fix issues automatically but fail when changes are made
- 🌍 **Works Everywhere**: Run the same checks locally and in CI/CD pipelines
- ⚙️ **Highly Configurable**: Use default configs or provide your own

## Using the Workflows in Your Repository

To use a reusable workflow, create a workflow file inside **your repository** (e.g., `.github/workflows/ci.yml`) and reference the appropriate workflow from this repository.

### Using the Reusable CI Checks Workflow

The `checks.yml` workflow provides standardized pre-commit checks and license header validation. Add the following to your `.github/workflows/ci.yml`:

```yaml
name: CI

on:
  push:
    branches: [main]
  pull_request:

jobs:
  checks:
    uses: eclipse-opensovd/cicd-workflows/.github/workflows/checks.yml@main
    with:
      rust-nightly-version: "2025-07-14"  # Optional, defaults to 2025-07-14
      python-version: "3.13"  # Optional, defaults to 3.13
      pre-commit-config-path: ""  # Optional, uses action's default config if not specified
      copyright-text: ""  # Optional, defaults to "Copyright (c) Contributors to the Eclipse Foundation"
      license: ""  # Optional, defaults to "Apache-2.0"
      reuse-template: ""  # Optional, defaults to "opensovd"
```

#### Available Inputs

- `rust-nightly-version` (optional): Rust nightly version to use for Rust formatting in the format `YYYY-MM-DD`. Defaults to `2025-07-14`.
- `python-version` (optional): Python version to use for pre-commit environment. Defaults to `3.13`.
- `pre-commit-config-path` (optional): Path to a custom `.pre-commit-config.yml` in your repository. If not provided, uses the action's default config.
- `copyright-text` (optional): Copyright holder text for `reuse annotate` (e.g. `"ACME Inc."`). Defaults to `"Copyright (c) Contributors to the Eclipse Foundation"`.
- `license` (optional): SPDX license identifier for `reuse annotate` (e.g. `"MIT"`). Defaults to `"Apache-2.0"`.
- `reuse-template` (optional): Name of the Jinja2 template in `.reuse/templates/` (without `.jinja2` suffix). Consumer repos can provide their own template. Defaults to `"opensovd"`.
- `no-unicode-extensions` (optional): Comma-separated list of file extensions (e.g. `".py,.rs,.c"`) whose contents are checked for non-ASCII bytes.
  Any file with a matching extension that contains a byte > 127 causes the check to fail. Disabled by default (empty string).
- `allowed-unicode-chars` (optional): Comma-separated Unicode characters permitted in files checked by `no-unicode-extensions`
  (e.g. `"µ,§"`). Empty by default (all non-ASCII characters are rejected).

### Using Individual Actions

You can also use the individual actions directly in your workflows:

#### Pre-commit Checks Action

Runs pre-commit hooks with standardized configuration:

```yaml
jobs:
  pre-commit:
    runs-on: ubuntu-26.04
    steps:
      - name: Run checks
        # Or use a long SHA instead of a branch (recommended)
        uses: eclipse-opensovd/cicd-workflows/pre-commit-action@main

```

#### Rust Lint And Format Action

Runs `cargo fmt --check` and clippy. Findings are written to the step summary
and emitted as GitHub Actions annotations. The job fails if either check reports
issues.

```yaml
jobs:
  lint:
    runs-on: ubuntu-26.04
    steps:
      - uses: actions/checkout@v4
      - name: Format and clippy
        uses: eclipse-opensovd/cicd-workflows/rust-lint-and-format-action@main
        with:
          toolchain: nightly-2025-07-14   # optional, defaults to "stable"
          extra-args: '--all-features'    # optional, defaults to "--all-features"
```

**Inputs:**

- `toolchain`: Rust toolchain to use (e.g. `"nightly"` or `"nightly-2025-07-14"`).
  When empty (the default), the toolchain from the project's `rust-toolchain.toml`
  or the pre-installed active toolchain is used.
- `extra-args`: Additional arguments passed to `cargo clippy` (default: `"--all-features"`).

#### Dependency License Check (Eclipse Dash)

Checks the licenses of all 3rd party Rust dependencies (normal dependencies, no build/dev
dependencies) with the [Eclipse Dash License Tool](https://github.com/eclipse-dash/dash-licenses).
Workspace members are excluded automatically. If some dependencies cannot be vetted, the job fails
and the generated `DEPENDENCIES.txt` summary is uploaded as artifact.

Use the reusable workflow:

```yaml
jobs:
  dependency-licenses:
    uses: eclipse-opensovd/cicd-workflows/.github/workflows/dependency-licenses.yml@main
    with:
      exclude-regex: '^mbedtls-'  # optional
      exclude-workspace-members: 'integration-tests'  # optional
```

or the action directly (requires Rust, `jq` and Java on the runner, all present on
`ubuntu-26.04`):

```yaml
      - uses: eclipse-opensovd/cicd-workflows/dash-license-check-action@main
```

**Inputs:**

- `manifest-path`: Path to the workspace `Cargo.toml` (default: `"Cargo.toml"`).
- `exclude-regex`: Extended regex matched against `<crate> <version>` lines to exclude crates.
- `exclude-workspace-members`: Space-separated workspace members whose dependencies are not checked.
  Dependencies that are also used by other members are still checked. See below for when this is
  allowed.
- `timeout`: Timeout in seconds for the Dash license lookups (default: `"300"`).
- `batch-size`: Number of dependencies per license lookup request (default: `"25"`). Smaller
  batches avoid timeouts of the ClearlyDefined service.
- `attempts`: Number of attempts if Dash fails without results, e.g. on service errors (default: `"3"`).
- `dash-version`: Eclipse Dash License Tool version (default: `"1.1.0"`). The JAR is downloaded
  from `repo.eclipse.org`, verified against `dash-sha256` and cached with `actions/cache`.
- `dash-sha256`: Expected SHA-256 checksum of the Dash JAR. Defaults to the checksum of the
  default version and must be set when `dash-version` is changed.
- `cicd-workflows-ref`: Ref of this repository the action is taken from (workflow only, default:
  `"main"`). Set it to the same ref as the workflow when pinning to a commit.
- `summary-file`: Path of the generated summary (action only, default: `"DEPENDENCIES.txt"`).

**Test-only dependencies:** the
[Eclipse Project Handbook (Test and Build Dependencies)](https://www.eclipse.org/projects/handbook/#ip-third-party)
treats test and build dependencies that the project does not distribute as non-distribution
content that does not need to be vetted. `[dev-dependencies]` and `[build-dependencies]` are never
checked. Workspace members that only exist for testing (e.g. an integration test crate) can be
skipped with `exclude-workspace-members`, as long as nothing they pull in is shipped. The handbook
still requires the project documentation to list these dependencies, how they are obtained and
their licenses.

#### Requesting reviews for unvetted dependencies

The CI check never creates review requests. Dependencies reported as not vetted have to be
submitted to the Eclipse IP team ([IPLab](https://gitlab.eclipse.org/eclipsefdn/emo-team/iplab))
by a committer, by running the same script locally with an Eclipse GitLab token. Doing this
locally keeps the personal token out of GitHub secrets and avoids review requests for dependencies
that only exist in unmerged pull requests. Dash does not create a request if one already exists
for the same dependency version.

**Getting the token:**

1. Make sure you are a committer on at least one Eclipse project (required by Dash for
   review requests).
2. Sign in at [gitlab.eclipse.org](https://gitlab.eclipse.org) with your Eclipse Foundation account.
3. Open
   [Edit profile -> Access tokens](https://gitlab.eclipse.org/-/user_settings/personal_access_tokens)
   and add a new personal access token with the scope `api`. Use a short expiry date.
4. Keep the token private. Do not store it in repository or organization secrets.

**Requesting the reviews** (requires Rust, `jq`, Java and `curl` or `wget`), from the root of
the Cargo workspace, ideally on an up-to-date `main`:

```sh
git clone https://github.com/eclipse-opensovd/cicd-workflows.git /tmp/cicd-workflows
read -rs DASH_TOKEN && export DASH_TOKEN
EXCLUDE_WORKSPACE_MEMBERS="integration-tests" PROJECT="automotive.opensovd" \
  /tmp/cicd-workflows/dash-license-check-action/check-3rd-party-licenses.sh
```

Use the same exclusions as in the CI workflow. Dash prints a link to the IPLab issue for each
dependency. The CI check passes once the IP team has approved them.

## Actions in This Repository

### Pre-commit Action (`pre-commit-action/`)

Provides comprehensive code quality checks via uv and pre-commit.
All formatters **automatically fix issues** and **fail when changes are made**.
This action additionally verifies that the lints from [shared-lints](shared-lints/README.md)
are applied in the Cargo.toml

#### Checks Performed

**File Validation:**

- YAML syntax validation
- Merge conflict detection
- End-of-file fixer (ensures files end with a newline)
- Trailing whitespace removal
- Mixed line ending normalization

**Code Formatting:**

- **YAML**: Formatted with `yamlfmt` using basic formatter with retained line breaks
- **Python**: Formatted with `ruff format` (extremely fast Python formatter)
- **TOML**: Formatted and linted with `taplo`
- **Rust**: Formatted with `cargo fmt` (only if `Cargo.toml` exists)
  - Long line and overflow checks
  - Import order using `StdExternalCrate` grouping
  - Import granularity using `Crate` setting

**Linting:**

- **Python**: `ruff check` for linting and code quality

**License Headers (Auto-fix):**

- **FSFE REUSE tool**: Automatically adds and validates license headers per the [REUSE Specification](https://reuse.software/)
- `reuse lint` validates all files have proper SPDX headers
- `reuse annotate` auto-adds headers to new files with the current year

**Lint verification:**

- [check-cargo-lints](shared-lints/check_cargo_lints.py): checks that the Cargo.toml (workspace or package) has all lints specified according to [shared-lints.toml](shared-lints/shared-lints.toml)

**How Auto-fix Works:**

When a formatter makes changes to your code, the pre-commit hook fails, requiring you to review and commit the changes. This ensures:

- All code modifications are tracked in version control
- Developers can review formatting changes before committing
- CI pipelines fail if code is not properly formatted

**Inputs:**

- `python-version`: Python version for pre-commit environment (default: `3.13`)
- `config-path`: Path to custom `.pre-commit-config.yml` (optional)
- `copyright-text`: Copyright holder text for `reuse annotate` (default: `"Copyright (c) Contributors to the Eclipse Foundation"`)- `license`: SPDX license identifier for `reuse annotate` (default: `"Apache-2.0"`)
- `reuse-template`: Name of Jinja2 template in `.reuse/templates/` (default: `"opensovd"`)
- `no-unicode-extensions`: Comma-separated file extensions to check for non-ASCII characters (e.g. `".py,.rs,.c"`).
  Disabled by default (empty string). When enabled, any file with a matching extension containing a byte > 127 fails the check.
- `allowed-unicode-chars`: Comma-separated Unicode characters permitted in files checked by `no-unicode-extensions` (e.g. `"µ,§"`).
  Empty by default.

## Running Checks Locally

Run all pre-commit hooks on your repository using [prek](https://github.com/j178/prek):

```bash
prek run --all-files
```

Or without installing prek globally:

```bash
uv run prek run --all-files
```

### Installing Required Tools

#### prek (Required)

[Install prek](https://github.com/j178/prek) - Pre-commit hook runner. Install via `uv tool install prek` or `pip install prek`.

#### FSFE REUSE tool (Required for License Checks)

[Install reuse](https://reuse.readthedocs.io/en/stable/readme.html) - Required for local license header validation. Install via `pip install reuse`.

#### Rust Toolchain (Required for Rust Projects)

[Install Rust](https://www.rust-lang.org/tools/install) - Required if your project has a `Cargo.toml` file.

### Running nightly clippy locally

The pre-commit `clippy` hook uses the stable toolchain by default. To opt in to
nightly clippy locally for a single run, set `RUSTUP_TOOLCHAIN`:

```bash
RUSTUP_TOOLCHAIN=nightly prek run clippy
```

Or for all hooks:

```bash
RUSTUP_TOOLCHAIN=nightly prek run --all-files
```
