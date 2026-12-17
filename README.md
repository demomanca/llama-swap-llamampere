# llama-swap + llamAmpere — prebuilt Docker image

[![build-image](https://git.spinifex.cloud/demomanca/llama-swap-llamampere/actions/workflows/build-image.yml/badge.svg)](https://git.spinifex.cloud/demomanca/llama-swap-llamampere/actions/workflows/build-image.yml)

A Docker image that combines **[llama-swap](https://github.com/mostlygeek/llama-swap)** (the
model-swapping OpenAI-compatible proxy for llama.cpp-style servers) with the
**[llamAmpere](https://github.com/JakeATX/llamAmpere)** llama.cpp fork engine, rebuilt
automatically whenever either upstream ships:

- **Base**: `ghcr.io/mostlygeek/llama-swap:unified-cuda13` — bundles llama-swap plus
  mainline `llama-server`, `llama-cli`, `sd-server`, `whisper-server`, `audiocpp_server`
- **Added**: the latest llamAmpere release tarball (sha256-verified), extracted to
  `/opt/llamampere/<version>/` with a `/opt/llamampere/current` symlink

Point llama-swap's `llamampere` macro at `/opt/llamampere/current/llama-server` and you get
llamAmpere's Ampere-optimized runtime (Dynamic Tiered KV, prompt-cache, presets) behind
llama-swap's hot-swappable model routing.

## Compatibility (read this first)

| Requirement | Detail |
|---|---|
| GPU | **NVIDIA RTX 30-series (sm_86)** — llamAmpere builds for Ampere only. Other GPUs: use the plain `ghcr.io/mostlygeek/llama-swap:unified-cuda13` image instead. |
| Driver | Recent enough that `nvidia-smi` reports CUDA ≥ 13.3 (the base image's `NVIDIA_REQUIRE_CUDA`). The llamAmpere engine itself bundles its own CUDA 12.4 runtime libs and needs driver R550+. |
| Host | Linux amd64, Docker with [nvidia-container-toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html) |

The image is **amd64-only** (llamAmpere ships x86_64 binaries).

## Quick start

`docker-compose.yml`:

```yaml
services:
  llama-swap:
    image: git.spinifex.cloud/demomanca/llama-swap-llamampere:latest
    container_name: llama-swap
    restart: unless-stopped
    network_mode: host            # or bridge + ports: ["8080:8080"]
    user: "1000:1000"             # adjust to your user; keeps cache files yours
    environment:
      LLAMA_SWAP_CONFIG: /etc/llama-swap/config/config.yaml
      LLAMA_SWAP_LISTEN: 0.0.0.0:8080
      LLAMA_SWAP_WATCH_CONFIG: "true"
    volumes:
      - ./config.yaml:/etc/llama-swap/config/config.yaml:ro
      - ./models:/models:ro
      - ./cache:/data/cache
    deploy:
      resources:
        reservations:
          devices:
            - driver: nvidia
              count: all
              capabilities: [gpu]
    healthcheck:
      test: ["CMD", "curl", "-fsS", "http://127.0.0.1:8080/health"]
      interval: 30s
      timeout: 5s
      retries: 3
      start_period: 20s
```

`config.yaml` (see [`examples/`](examples/) for a complete annotated version):

```yaml
macros:
  "llamampere": >
    /opt/llamampere/current/llama-server

models:
  "my-model":
    cmd: |
      ${llamampere}
      -m /models/my-model.gguf
      --port ${PORT} --host 127.0.0.1
    name: "My Model"
```

Run it:

```bash
docker compose up -d
curl -s http://127.0.0.1:8080/health    # -> OK
```

### Dockhand users

Paste the compose file into a new Dockhand stack and enable per-container
**auto-update** (Settings tab): this image lives on a registry, so Dockhand's
digest-based updates work on it — and CI keeps it fresh daily, so an update
check usually finds something. Notes:

- A recreation drops loaded models; llama-swap's slot-save/prompt-cache flags
  (`--slot-save-path`, `--cache-disk-path`) let models resume quickly.
- On a **hawser** (remote-agent) host, use absolute volume paths — relative
  stack paths resolve against Dockhand's own data dir, not the host.

## Image tags

| Tag | Meaning |
|---|---|
| `latest` | newest build (llamAmpere version = the tag below) |
| `vX.Y.Z.W` | pinned llamAmpere release, e.g. `v0.9.0.1` |

Inspect what's inside:

```bash
docker buildx imagetools inspect git.spinifex.cloud/demomanca/llama-swap-llamampere:latest
# org.opencontainers.image.version = llamAmpere tag
# com.demomanca.llama-swap-llamampere.base-image-digest = base image digest
```

## How the rebuild pipeline works

[`.forgejo/workflows/build-image.yml`](.forgejo/workflows/build-image.yml) runs:

- **daily** (05:17 UTC cron), **on push** touching the Dockerfile/workflow, or
  **manually** (Actions → build-image → Run workflow, optionally with an
  explicit `llamAmpere` tag)

Each run resolves the latest llamAmpere release + the base image's amd64 digest,
then compares against the published image's labels. It rebuilds **only** when
llamAmpere shipped a new release or the base image moved — otherwise it skips.
Downloads are sha256-verified against the release checksums; the engine is
extracted to `/opt/llamampere/` with an atomic `current` symlink.

## Alternative: bind-mounted engine (no custom image)

If you'd rather not depend on a derived image, run the official
`ghcr.io/mostlygeek/llama-swap:unified-cuda13` and bind-mount llamAmpere
releases yourself:

- mount a directory containing `<version-dirs>` + a `current` symlink at
  `/opt/llamampere:ro`
- point the macro at `/opt/llamampere/current/llama-server` (same config as above)
- update the engine by swapping the symlink (next model load picks it up — no
  container restart)

This updates the engine without any image rebuild, at the cost of you managing
the releases on the host. This repo's image exists so you don't have to.

## Build it yourself

```bash
TAG=v0.9.0.1
docker build \
  --build-arg LLAMAMPERE_TAG=${TAG} \
  --build-arg LLAMAMPERE_ASSET=llamampere-${TAG}-linux-x86_64-cuda12-server.tar \
  -t llama-swap-llamampere:${TAG} .
```

## Upstreams & licenses

- [mostlygeek/llama-swap](https://github.com/mostlygeek/llama-swap) — MIT
- [JakeATX/llamAmpere](https://github.com/JakeATX/llamAmpere) — MIT (llama.cpp fork; see upstream for bundled-component licenses)
- [NVIDIA CUDA base images](https://github.com/NVIDIA/nvidia-container-toolkit) — see NVIDIA terms

This repo (Dockerfile, workflow, docs) is MIT — see [LICENSE](LICENSE). The
image it produces redistributes the upstream binaries under their respective
licenses.
