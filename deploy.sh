#!/bin/bash
# Deploy Astro Fuwari blog to GitHub Pages
# This script handles the _astro/ -> astro/ rename for GitHub Pages compatibility

set -e

echo "==> Building Astro site..."
pnpm build

echo "==> Renaming _astro/ to astro/ for GitHub Pages..."
cd dist

if [ -d "_astro" ]; then
  mv _astro astro
  # Byte-level replace to preserve UTF-8 Chinese text
  python -c "import pathlib;[p.write_bytes(p.read_bytes().replace(b'/_astro/',b'/astro/')) for p in pathlib.Path('.').rglob('*') if p.suffix in ('.html','.js','.css') and p.is_file()]"
  echo "   Done renaming."
fi

echo "==> Deploying to GitHub Pages..."
rm -rf .git
git init
git add -A
git commit -m "Deploy Fuwari blog $(date +%Y-%m-%d)"
git branch -M master
git remote add origin https://github.com/dididudu998/dididudu998.github.io.git
if ! git push --force origin master; then
  echo "==> [FAILED] git push failed - the site was NOT updated!"
  echo "    Check your network / Git credentials, then re-run this script."
  exit 1
fi

echo "==> Deploy complete!"
