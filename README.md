# hec2logstashhttp

[![CI](https://github.com/hellqvio86/hec2logstashhttp/actions/workflows/ci.yml/badge.svg)](https://github.com/hellqvio86/hec2logstashhttp/actions/workflows/ci.yml)
[![Coverage](https://raw.githubusercontent.com/hellqvio86/hec2logstashhttp/main/badges/coverage.svg)](https://github.com/hellqvio86/hec2logstashhttp/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/hellqvio86/hec2logstashhttp)](https://github.com/hellqvio86/hec2logstashhttp/releases)
[![Go Version](https://img.shields.io/github/go-mod/go-version/hellqvio86/hec2logstashhttp)](https://github.com/hellqvio86/hec2logstashhttp/blob/main/go.mod)
[![License](https://img.shields.io/github/license/hellqvio86/hec2logstashhttp)](https://github.com/hellqvio86/hec2logstashhttp/blob/main/LICENSE)
[![GHCR](https://img.shields.io/badge/ghcr-hec2logstashhttp-blue?logo=docker)](https://github.com/hellqvio86/hec2logstashhttp/pkgs/container/hec2logstashhttp)

`hec2logstashhttp` is a small Go service that provides a Splunk HEC-compatible HTTP endpoint for senders like Home Assistant and forwards events to Logstash HTTP input.

> [!NOTE]
> **OpenSearch Data Prepper alternative:** Starting with **OpenSearch Data Prepper 2.17+**, Data Prepper provides a native [`splunk_hec`](https://opensearch.org/docs/latest/data-prepper/pipelines/configuration/sources/splunk-hec/) source plugin (with TLS, token auth, `/services/collector/health`, and indexer acknowledgements). If you are using Data Prepper to ingest into OpenSearch, you can use `splunk_hec` directly without this shim.
>
> Logstash itself (`logstash-input-http`) still only replies with plain text `ok` (or `204`) and does not natively implement Splunk HEC token validation or response semantics, so `hec2logstashhttp` remains useful when ingesting directly through Logstash.

## Disclaimer

This project is an independent community effort and is not affiliated with, endorsed by, or sponsored by Splunk or Elastic.

## Why

Some senders expect Splunk HEC response semantics (`{"text":"Success","code":0}`), while Logstash `input-http` typically responds with plain text `ok`. This shim bridges that gap.

## Features

- Splunk-compatible endpoints:
  - `POST /services/collector`
  - `POST /services/collector/event`
- Health endpoint:
  - `GET /healthz`
- Optional token validation (`Authorization: Splunk <token>`)
- Optional token profile routing (`token -> forward_url/datastream/defaults`)
- Forwards event payloads to Logstash HTTP input
- Adds standard proxy forwarding headers (`Forwarded`, `X-Forwarded-*`, `X-Real-IP`)
- Normalizes Splunk HEC envelopes into Logstash-friendly JSON (supports single and batched HEC events)
- Rejects non-HEC payloads with Splunk-compatible error response (`{"text":"Invalid data format","code":6}`)
- TLS/HTTPS support with configurable minimum TLS version and optional client CA authentication (mTLS)

## Configuration

Environment variables:

- `HEC_LISTEN_ADDR` (default `:8088`)
- `HEC_FORWARD_URL` (default `http://127.0.0.1:18088/services/collector/event`)
- `HEC_FORWARD_UA` (default `false`; when `true`, forwards incoming client `User-Agent`)
- `HEC_TOKEN` (default empty; if empty, auth is not enforced)
- `HEC_INPUTS_CONFIG` (optional path to token profile config in YAML or JSON; enables Splunk-style token-centric routing)
- `HEC_TLS_ENABLED` (default `false`; automatically enabled if `HEC_TLS_CERT_FILE` and `HEC_TLS_KEY_FILE` are configured)
- `HEC_TLS_CERT_FILE` (optional path to TLS server certificate in PEM format)
- `HEC_TLS_KEY_FILE` (optional path to TLS private key in PEM format)
- `HEC_TLS_CLIENT_CA_FILE` (optional path to client CA certificate in PEM format for mutual TLS / mTLS)
- `HEC_TLS_MIN_VERSION` (minimum TLS version: `1.2` or `1.3`; default `1.2`)
- `HEC_REQUEST_TIMEOUT` (default `5s`)
- `HEC_SHUTDOWN_TIMEOUT` (default `10s`)
- `HEC_MAX_BODY_BYTES` (default `1048576`)
- `HEC_LOG_LEVEL` (`debug`, `info`, `warn`, `error`; default `info`)

### Token-Centric Routing (Splunk-style)

When `HEC_INPUTS_CONFIG` is set, tokens are resolved from that file.
Each token profile can define:

- `forward_url`: where this token forwards (route target)
- `datastream` and `namespace`: enrichment fields for downstream routing/indexing
- default `sourcetype` and `source`
- whether event payload is allowed to override those defaults

The shim enriches forwarded events with:

- `hec_token_name`
- `hec_route`
- `hec_datastream`
- `hec_namespace`

Clear example (`/etc/hec2logstashhttp/inputs.yml`):

```yaml
inputs:
  - token: "ha_prod_token"
    name: "homeassistant-prod"
    route: "default"
    forward_url: "http://127.0.0.1:18088/services/collector/event"
    datastream: "logs-homeassistant"
    namespace: "prod"
    default_sourcetype: "homeassistant:event"
    default_source: "homeassistant"
    allow_event_sourcetype_override: false
    allow_event_source_override: true

  - token: "sec_prod_token"
    name: "security-prod"
    route: "security"
    forward_url: "http://127.0.0.1:18089/services/collector/event"
    datastream: "logs-security"
    namespace: "prod"
    default_sourcetype: "security:event"
    default_source: "sensor-gateway"
    allow_event_sourcetype_override: false
    allow_event_source_override: false

fallback:
  reject_unknown_tokens: true
```

Run with profile config:

```bash
docker run --rm -p 8088:8088 \
  -v /etc/hec2logstashhttp/inputs.yml:/etc/hec2logstashhttp/inputs.yml:ro \
  -e HEC_INPUTS_CONFIG=/etc/hec2logstashhttp/inputs.yml \
  ghcr.io/hellqvio86/hec2logstashhttp:latest
```

Notes:

- If `HEC_INPUTS_CONFIG` is set, token auth comes from the file.
- If `HEC_INPUTS_CONFIG` is not set, legacy mode is used (`HEC_TOKEN` + `HEC_FORWARD_URL`).
- `reject_unknown_tokens` defaults to `true` when omitted.

## Local Run

```bash
make run
```

## Build

```bash
make build
```

## Versioning and Releases

Release version is controlled by the root `VERSION` file (for example `0.1.0`).
Builds inject version metadata into the binary via `-ldflags`.

Build with current version:

```bash
make build
```

Set a new release version:

```bash
# Bump patch version (e.g. 0.2.0 -> 0.2.1):
make version

# Or bump minor / major version:
make version BUMP=minor
make version BUMP=major

# Or set an explicit version:
make version V=0.2.1
```

Print version from the binary:

```bash
./bin/hec2logstashhttp -version
```

### CI/CD release flow

1. Update `VERSION` and merge to `main`.
2. `ci.yml` automatically creates a **draft GitHub Release** (`v<version>`) when `VERSION` changes.
3. Publish that draft release in GitHub UI.
4. On publish, `ci.yml` will:
- validate release tag matches `VERSION` (`v0.2.0` -> `0.2.0`)
- build and attach Go release artifacts for:
  - `linux/amd64`
  - `linux/arm64` (Raspberry Pi 64-bit)
  - `linux/arm/v7` (Raspberry Pi 32-bit)
- generate and attach SBOM files (source + container image)
- build and publish multi-arch Docker image to `ghcr.io/<owner>/<repo>`

## Test

```bash
make test
make coverage
make vet
```

## Docker

Published image:

- `ghcr.io/hellqvio86/hec2logstashhttp`

Image tags are pushed when a GitHub Release is published:

- `latest`
- `<major>` (example `1`)
- `<major>.<minor>` (example `1.2`)
- `<major>.<minor>.<patch>` (example `1.2.3`)

Supported platforms:

- `linux/amd64`
- `linux/arm64`
- `linux/arm/v7`

Pull from GHCR:

```bash
docker pull ghcr.io/hellqvio86/hec2logstashhttp:latest
```

Run published image:

```bash
docker run --rm -p 8088:8088 \
  -e HEC_FORWARD_URL=http://host.docker.internal:18088/services/collector/event \
  ghcr.io/hellqvio86/hec2logstashhttp:latest
```

Build locally:

```bash
docker build -t hec2logstashhttp:dev .
docker run --rm -p 8088:8088 \
  -e HEC_FORWARD_URL=http://host.docker.internal:18088/services/collector/event \
  hec2logstashhttp:dev
```

## Quick Check

```bash
curl -i -H "Content-Type: application/json" \
  -d '{"event":"hello"}' \
  http://localhost:8088/services/collector/event
```

Expected response body:

```json
{"text":"Success","code":0}
```

<p align="right">
  <a href="https://www.buymeacoffee.com/olofhellqvc">
    <img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me a Coffee" height="48">
  </a>
</p>
