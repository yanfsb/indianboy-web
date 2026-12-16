# indianboy-web

A Rust-built personal blog and portfolio for [indianboy.sh](https://indianboy.sh).

The site builder compiles Markdown+ content into static HTML, feeds, metadata, and assets. A small `workers-rs` WebAssembly Worker runs on Cloudflare Workers and delegates generated assets to Cloudflare Static Assets.

## Local build

Requires Rust, `worker-build`, ImageMagick (`magick` on v7 or `convert` on v6), and Just. The OG generator uses Georgia/Menlo on macOS and Liberation fonts on Linux; Linux developers can install `imagemagick` and `fonts-liberation2`.

```sh
just build
```

`just build` runs the site builder, which generates a unique 1200×630 OG card from each post's title, description/summary, and tags when that post has no custom `assets/og/<slug>.png`. Generated cards go into ignored build output and `dist/`; they are not added to Git. A supplied custom PNG takes precedence. The recipe then builds the Worker.

## Validation

```sh
cargo fmt --all -- --check
cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace
npm ci
npx playwright install chromium
```

With a local Worker running, execute the HTTP and browser smoke tests:

```sh
./tests/route-smoke.sh
BASE_URL=http://localhost:8787 npm run test:browser
```

## Publishing checklist

1. Add `content/posts/<slug>.md` with `title`, `description` or `summary`, `publishedAt`, `tags`, and optional `author` frontmatter.
2. Optionally add `assets/og/<slug>.png` for custom artwork. Otherwise `just build` generates a post-specific card from its frontmatter.
3. Build and validate locally:

   ```sh
   just build
   npx wrangler@4.58.0 dev --local --port 8787
   ./tests/route-smoke.sh
   BASE_URL=http://localhost:8787 npm run test:browser
   ```

4. Commit and push the source changes. Pull requests run validation only. A push to `main` validates and builds without Cloudflare credentials, then passes those exact build artifacts to a separate deploy job. That job deploys only the latest `main` commit and runs route smoke tests against `https://indianboy.sh`.
5. Check the CI/CD run in GitHub Actions and verify the new post, its OG image, and its RSS and sitemap entries. Production runs are serialized and queued; stale commits skip deployment.

## Production deployment setup

Configure the `production` environment under **Settings → Environments** in GitHub:

- Environment secret `CLOUDFLARE_API_TOKEN`: a Cloudflare API token scoped to the account in `wrangler.toml`. Use Cloudflare's **Edit Cloudflare Workers** token template, scoped to this account and the `indianboy.sh` zone.
- Restrict deployments to `main`. Leave required reviewers off if pushes should deploy without manual approval. Pull requests never receive this secret.

The deployment job downloads the exact `build/` and `dist/` artifacts produced and tested by CI. Wrangler is installed before the token is exposed, and a generated deployment config omits the custom Rust build command, so repository build code never runs with Cloudflare credentials.

For a manual deploy, use `npx wrangler@4.58.0 deploy` from a validated checkout with Cloudflare authentication. To recover a previous deployment, inspect `npx wrangler@4.58.0 deployments list` and roll back the intended version.

## Cloudflare preview

Install `worker-build` and Wrangler, then run:

```sh
wrangler dev
```

## Design

The visual direction is a quiet technical journal: one reading column, concise archive rows, editorial body text, restrained color, and no sidebar. It borrows content-first principles from the reference sites without copying their branding, artwork, wording, or layout.
