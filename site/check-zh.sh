#!/usr/bin/env bash
# Small consistency check for the Simplified Chinese pages (no extra dependencies).
set -eu
cd "$(dirname "$0")"

bad=0
fail() { echo "FAIL: $*" >&2; bad=1; }

for f in index.html info/index.html zh/index.html zh/info/index.html; do
  [ -f "$f" ] || { fail "missing $f"; continue; }
done

# zh pages: language, alternates, canonical, entry path
grep -q '<html lang="zh-Hans">' zh/index.html || fail "zh/index.html: html lang"
grep -q '<html lang="zh-Hans">' zh/info/index.html || fail "zh/info/index.html: html lang"
grep -q 'hreflang="zh-Hans"' zh/index.html || fail "zh/index.html: hreflang zh-Hans"
grep -q 'hreflang="en"' zh/index.html || fail "zh/index.html: hreflang en"
grep -q 'hreflang="x-default"' zh/index.html || fail "zh/index.html: hreflang x-default"
grep -q 'hreflang="zh-Hans"' zh/info/index.html || fail "zh/info/index.html: hreflang zh-Hans"
grep -q 'rel="canonical" href="https://hensobo.github.io/earth-now/zh/"' zh/index.html || fail "zh/index.html: canonical"
grep -q 'rel="canonical" href="https://hensobo.github.io/earth-now/zh/info/"' zh/info/index.html || fail "zh/info/index.html: canonical"
grep -q 'data-root="../"' zh/index.html || fail "zh/index.html: data-root for the shared earth renderer"
grep -q 'href="../" hreflang="en"' zh/index.html || fail "zh/index.html: language switch to English"
grep -q 'href="../../info/" hreflang="en"' zh/info/index.html || fail "zh/info/index.html: language switch to English"

# English pages: alternates and language switch
for f in index.html info/index.html; do
  grep -q 'hreflang="zh-Hans"' "$f" || fail "$f: hreflang zh-Hans"
  grep -q 'hreflang="en"' "$f" || fail "$f: hreflang en"
  grep -q 'hreflang="x-default"' "$f" || fail "$f: hreflang x-default"
done
grep -q 'href="zh/" hreflang="zh-Hans"' index.html || fail "index.html: language switch to Chinese"
grep -q 'href="../zh/info/" hreflang="zh-Hans"' info/index.html || fail "info/index.html: language switch to Chinese"

# sitemap
grep -q 'https://hensobo.github.io/earth-now/zh/' sitemap.xml || fail "sitemap: /zh/"
grep -q 'https://hensobo.github.io/earth-now/zh/info/' sitemap.xml || fail "sitemap: /zh/info/"

# same IDs as the English page (structure did not drift)
ids() { grep -oE 'id="[^"]+"' "$1" | sed -E 's/id="//; s/"$//' | sort; }
diff -u <(ids index.html) <(ids zh/index.html) >&2 || fail "zh/index.html: IDs differ from index.html"
diff -u <(ids info/index.html) <(ids zh/info/index.html) >&2 || fail "zh/info/index.html: IDs differ from info/index.html"

# every relative href/src/srcset/data-preview points at a real file
check_refs() {
  local file=$1 dir ref
  dir=$(dirname "$file")
  while read -r ref; do
    case "$ref" in ''|'#'*|http://*|https://*|//*|mailto:*|data:*) continue;; esac
    ref=${ref%%\?*}; ref=${ref%%#*}
    [ -n "$ref" ] || continue
    [ -e "$dir/$ref" ] || fail "$file: missing target $ref"
  done < <(
    { grep -oE '(href|src)="[^"]+"' "$file" | sed -E 's/^(href|src)="//; s/"$//';
      grep -oE 'srcset="[^"]+"' "$file" | sed -E 's/^srcset="//; s/"$//' | tr ',' '\n' | awk '{print $1}';
      grep -oE 'data-preview="[^"]+"' "$file" | sed -E 's/^data-preview="//; s/"$//'; } | sort -u
  )
}
for f in index.html info/index.html zh/index.html zh/info/index.html; do check_refs "$f"; done

if [ "$bad" -ne 0 ]; then
  echo "Website translation check failed." >&2
  exit 1
fi
echo "Website translation check OK (4 pages, alternates, sitemap, IDs, local assets)."
