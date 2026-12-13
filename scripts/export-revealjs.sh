#!/bin/bash
# Export Reveal.js slide decks to PDF (one PDF per deck)
# Usage: ./scripts/export-revealjs.sh [path]
#   path: a deck .html file, or a directory searched recursively for decks
#         (default: every day*/slides directory in the repo)
#
# Output: the companion repo (sibling of this repo, named "<repo>-companion"),
#   at the same relative path as the deck
#   e.g. day1/slides/01-foo.html -> ../<repo>-companion/day1/slides/01-foo.pdf
#
# Requires Node.js 22+ and Chrome or Chromium (set CHROME to override detection).
# Decks load Reveal.js and the theme from a CDN, so network access is required.
#
# Chrome's own --print-to-pdf prints before Reveal finishes its print layout, so
# this script drives Chrome over the DevTools protocol, waits for Reveal's
# print-pdf layout, then prints at the deck's own page size.

set -e
shopt -s nullglob

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
COMPANION_DIR="${REPO_ROOT}-companion"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

print_info()    { echo -e "${BLUE}ℹ${NC} $1"; }
print_success() { echo -e "${GREEN}✓${NC} $1"; }
print_warning() { echo -e "${YELLOW}⚠${NC} $1"; }
print_error()   { echo -e "${RED}✗${NC} $1"; }

show_usage() {
    echo "Usage: $0 [path]"
    echo ""
    echo "Export Reveal.js slide decks to PDF"
    echo ""
    echo "Arguments:"
    echo "  path    A deck .html file or a directory to search (default: day*/slides)"
    echo ""
    echo "Examples:"
    echo "  $0                                   # Export all decks under day*/slides"
    echo "  $0 day1/slides                       # Export every deck in one folder"
    echo "  $0 day1/slides/01-from-chat-to-agency-and-agent-skills.html"
}

find_chrome() {
    if [ -n "$CHROME" ]; then
        echo "$CHROME"
        return
    fi
    local candidate
    for candidate in \
        "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
        "/Applications/Chromium.app/Contents/MacOS/Chromium" \
        google-chrome google-chrome-stable chromium chromium-browser; do
        if [ -x "$candidate" ] || command -v "$candidate" >/dev/null 2>&1; then
            echo "$candidate"
            return
        fi
    done
}

check_prerequisites() {
    if [ ! -d "$COMPANION_DIR" ]; then
        print_error "Companion repo not found: $COMPANION_DIR"
        exit 1
    fi
    CHROME_BIN="$(find_chrome)"
    if [ -z "$CHROME_BIN" ]; then
        print_error "Chrome or Chromium not found"
        echo "Install one or set CHROME to its path."
        exit 1
    fi
    if ! command -v node >/dev/null 2>&1 || [ "$(node -p 'process.versions.node.split(".")[0]')" -lt 22 ]; then
        print_error "Node.js 22 or later is required"
        exit 1
    fi
    print_success "Chrome found: $CHROME_BIN"
}

# Drives Chrome over DevTools: loads the deck with ?print-pdf, waits for Reveal's
# print layout and images/fonts, then writes the PDF.
read -r -d '' PRINT_JS <<'EOF' || true
const { spawn } = require('node:child_process');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const [chrome, url, out] = process.argv.slice(1);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function main() {
  const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'reveal-pdf-'));
  const proc = spawn(chrome, [
    '--headless=new', '--disable-gpu', '--no-first-run', '--no-default-browser-check',
    '--remote-debugging-port=0', `--user-data-dir=${profile}`, 'about:blank',
  ], { stdio: 'ignore' });
  try {
    const portFile = path.join(profile, 'DevToolsActivePort');
    for (let i = 0; i < 100 && !fs.existsSync(portFile); i++) await sleep(100);
    if (!fs.existsSync(portFile)) throw new Error('Chrome did not start');
    const port = fs.readFileSync(portFile, 'utf8').split('\n')[0];

    let target;
    for (let i = 0; i < 50 && !target; i++) {
      const list = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
      target = list.find((t) => t.type === 'page');
      if (!target) await sleep(100);
    }
    if (!target) throw new Error('No page target');

    const ws = new WebSocket(target.webSocketDebuggerUrl);
    await new Promise((resolve, reject) => { ws.onopen = resolve; ws.onerror = reject; });
    let id = 0;
    const pending = new Map();
    ws.onmessage = (e) => {
      const m = JSON.parse(e.data);
      if (m.id && pending.has(m.id)) {
        const { resolve, reject } = pending.get(m.id);
        pending.delete(m.id);
        m.error ? reject(new Error(m.error.message)) : resolve(m.result);
      }
    };
    const send = (method, params = {}) => new Promise((resolve, reject) => {
      const n = ++id;
      pending.set(n, { resolve, reject });
      ws.send(JSON.stringify({ id: n, method, params }));
    });
    const evaluate = async (expression) =>
      (await send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true })).result.value;

    await send('Page.enable');
    await send('Page.navigate', { url });

    // Reveal is ready, print-pdf layout exists, fonts and images have loaded.
    const ready = `(async () => {
      if (!window.Reveal || !Reveal.isReady || !Reveal.isReady()) return false;
      if (!document.documentElement.classList.contains('reveal-print')) return false;
      if (!document.querySelector('.pdf-page')) return false;
      await document.fonts.ready;
      return [...document.images].every((img) => img.complete);
    })()`;
    let ok = false;
    for (let i = 0; i < 300 && !ok; i++) {
      ok = await evaluate(ready);
      if (!ok) await sleep(200);
    }
    if (!ok) throw new Error('Timed out waiting for Reveal print-pdf layout');
    await sleep(500);

    const pdf = await send('Page.printToPDF', {
      printBackground: true, preferCSSPageSize: true,
      displayHeaderFooter: false, transferMode: 'ReturnAsBase64',
    });
    fs.writeFileSync(out, Buffer.from(pdf.data, 'base64'));
    ws.close();
  } finally {
    const exited = new Promise((r) => proc.once('exit', r));
    proc.kill();
    await Promise.race([exited, sleep(5000)]);
    try {
      fs.rmSync(profile, { recursive: true, force: true, maxRetries: 10, retryDelay: 200 });
    } catch {
      // A leftover temp profile is harmless; do not fail the export for it.
    }
  }
}

main().catch((err) => { console.error(`    failed: ${err.message}`); process.exit(1); });
EOF

# Collect deck files (HTML containing class="reveal") from the given targets.
collect_decks() {
    local target html_file
    for target in "$@"; do
        if [ -f "$target" ]; then
            printf '%s\n' "$target"
        elif [ -d "$target" ]; then
            find "$target" -name '*.html' -not -path '*/\.*' -print0 | sort -z | while IFS= read -r -d '' html_file; do
                printf '%s\n' "$html_file"
            done
        fi
    done | while IFS= read -r html_file; do
        if grep -q 'class="reveal"' "$html_file"; then
            printf '%s\n' "$html_file"
        fi
    done
}

export_decks() {
    local -a decks=("$@")
    local failed=0 html_file rel out_file

    for html_file in "${decks[@]}"; do
        case "$html_file" in
            "$REPO_ROOT"/*) rel="${html_file#"$REPO_ROOT"/}" ;;
            *) rel="$(basename "$html_file")" ;;
        esac
        out_file="$COMPANION_DIR/${rel%.html}.pdf"
        mkdir -p "$(dirname "$out_file")"

        print_info "Exporting $rel"
        if node -e "$PRINT_JS" -- "$CHROME_BIN" "file://$html_file?print-pdf" "$out_file" < /dev/null; then
            print_success "Exported: $out_file ($(du -h "$out_file" | cut -f1))"
        else
            print_error "Failed to export: $rel"
            failed=$((failed + 1))
        fi
    done

    EXPORT_FAILURES=$failed
}

main() {
    case "${1:-}" in
        -h|--help) show_usage; exit 0 ;;
    esac

    local -a targets
    if [ $# -gt 0 ]; then
        if [ ! -e "$1" ]; then
            print_error "Path not found: $1"
            exit 1
        fi
        targets=("$(cd "$(dirname "$1")" && pwd)/$(basename "$1")")
    else
        targets=("$REPO_ROOT"/day*/slides)
    fi

    echo ""
    print_info "Reveal.js slides export"
    echo ""

    check_prerequisites

    local -a decks
    while IFS= read -r line; do
        decks+=("$line")
    done < <(collect_decks "${targets[@]}")

    if [ "${#decks[@]}" -eq 0 ]; then
        print_error "No Reveal.js decks (class=\"reveal\") found"
        exit 1
    fi

    print_info "Found ${#decks[@]} deck(s)"
    echo ""

    EXPORT_FAILURES=0
    export_decks "${decks[@]}"

    echo ""
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    print_success "Exported to: $COMPANION_DIR"
    if [ "$EXPORT_FAILURES" -gt 0 ]; then
        print_warning "Failed to export: $EXPORT_FAILURES deck(s)"
        echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
        exit 1
    fi
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
}

main "$@"
