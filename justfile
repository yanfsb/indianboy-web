set shell := ["bash", "-euo", "pipefail", "-c"]

default:
    @just --list

# Generate missing post OG cards, build the site, then compile the Cloudflare Worker.
build:
    cargo run -p site-builder --release
    worker-build --release
