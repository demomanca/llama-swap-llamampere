# syntax=docker/dockerfile:1
# =============================================================================
# llama-swap-llamampere — prebuilt image
#
# Layers the llamAmpere llama.cpp-fork engine (checksum-verified release
# tarball) onto ghcr.io/mostlygeek/llama-swap:unified-cuda13, which already
# bundles llama-swap plus mainline llama-server, sd-server, whisper-server
# and audiocpp_server.
#
# The engine lands at /opt/llamampere/<version>/ with a
# /opt/llamampere/current symlink, so llama-swap configs reference the
# engine as:
#
#   macros:
#     "llamampere": >
#       /opt/llamampere/current/llama-server
#
# Build args (CI resolves them automatically — see
# .forgejo/workflows/build-image.yml):
#   BASE_IMAGE          base image (pinned by digest in CI)
#   LLAMAMPERE_TAG      llamAmpere release tag, e.g. v0.9.0.1
#   LLAMAMPERE_ASSET    release asset name (derived from the tag)
#   BASE_IMAGE_DIGEST   base digest, recorded in an image label so CI can
#                       tell when a rebuild is needed
#   SOURCE_URL          OCI source label
# =============================================================================

ARG BASE_IMAGE=ghcr.io/mostlygeek/llama-swap:unified-cuda13
FROM ${BASE_IMAGE}

ARG LLAMAMPERE_TAG=v0.9.0.1
ARG LLAMAMPERE_ASSET=llamampere-${LLAMAMPERE_TAG}-linux-x86_64-cuda12-server.tar
ARG BASE_IMAGE_DIGEST=unknown
ARG SOURCE_URL=https://git.spinifex.cloud/demomanca/llama-swap-llamampere

LABEL org.opencontainers.image.title="llama-swap-llamampere" \
      org.opencontainers.image.description="llama-swap unified CUDA image with the llamAmpere llama.cpp-fork engine baked in" \
      org.opencontainers.image.source="${SOURCE_URL}" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.version="${LLAMAMPERE_TAG}" \
      com.demomanca.llama-swap-llamampere.base-image-digest="${BASE_IMAGE_DIGEST}"

# Download + sha256-verify + extract the release; mirror the layout used by
# the bind-mounted variant so one config.yaml works for both:
#   /opt/llamampere/<version-dir>/ + /opt/llamampere/current -> <version-dir>
# (sh, not bash: `tar tf | head` is SIGPIPE-safe here — no pipefail.)
RUN set -eux; \
    asset="${LLAMAMPERE_ASSET}"; \
    base="https://github.com/JakeATX/llamAmpere/releases/download/${LLAMAMPERE_TAG}"; \
    curl -fsSL -o "/tmp/${asset}" "${base}/${asset}"; \
    curl -fsSL -o "/tmp/${asset}.sha256" "${base}/${asset}.sha256"; \
    (cd /tmp && sha256sum -c "${asset}.sha256"); \
    mkdir -p /opt/llamampere; \
    tar xf "/tmp/${asset}" -C /opt/llamampere; \
    version="$(tar tf "/tmp/${asset}" | head -1 | cut -d/ -f1)"; \
    version="${version%/}"; \
    ln -sfn "${version}" /opt/llamampere/.current.tmp; \
    mv -Tf /opt/llamampere/.current.tmp /opt/llamampere/current; \
    rm -f "/tmp/${asset}" "/tmp/${asset}.sha256"; \
    test -x /opt/llamampere/current/llama-server

# Entrypoint (run.sh → llama-swap) and defaults come from the base image.
