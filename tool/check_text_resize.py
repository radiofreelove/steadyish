#!/usr/bin/env python3
"""Verify WCAG 2.2 SC 1.4.4 (200% text-only resize) on the built static site.

Serves ``build/site`` locally and checks computed ``font-size`` scaling and
horizontal overflow across 320px and 1280px viewports at ``html { font-size:
100% }`` and ``html { font-size: 200% }`` in headless Chromium.
"""

from __future__ import annotations

import argparse
import functools
import http.server
import pathlib
import socketserver
import sys
import threading
from playwright.sync_api import sync_playwright

VIEWPORTS = (1280, 320)

PAGE_SELECTORS: dict[str, tuple[str, ...]] = {
    "/index.html": (
        ".painted-ask",
        ".painted-lifelines",
        ".painted-resets",
        ".painted-shield",
        ".word-in",
        ".foot-number",
        ".lead",
        ".dossier-body > h2",
        ".dossier-body > h3",
        ".ask-keys .number",
        ".script > h3",
        ".message",
        ".still-us > div > h3",
        ".prompt > h4",
        ".part > h2",
        ".foot-title",
    ),
    "/support.html": (
        ".painted-support",
        ".giant",
        ".giant-long",
        ".foot-number",
        ".lead",
        ".crisis > h2",
        ".part > h2",
        ".foot-title",
    ),
    "/field-guide.html": (
        ".painted-guide",
        ".group > h2",
        ".foot-number",
        ".lead",
        ".foot-title",
    ),
}


class _QuietHandler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, format: str, *args: object) -> None:
        pass


class _ReusableServer(socketserver.TCPServer):
    allow_reuse_address = True


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--site-dir",
        type=pathlib.Path,
        default=pathlib.Path(__file__).resolve().parent.parent / "build" / "site",
        help="Path to the built static site directory.",
    )
    parser.add_argument(
        "--min-ratio",
        type=float,
        default=1.999,
        help="Minimum required 200%%/100%% computed font-size ratio.",
    )
    args = parser.parse_args()

    if not (args.site_dir / "index.html").is_file():
        print(
            f"ERROR: {args.site_dir / 'index.html'} not found. "
            "Run `dart run steadyish_site` first.",
            file=sys.stderr,
        )
        return 2

    handler = functools.partial(_QuietHandler, directory=str(args.site_dir))
    httpd = _ReusableServer(("127.0.0.1", 0), handler)
    port = httpd.server_address[1]
    thread = threading.Thread(target=httpd.serve_forever, daemon=True)
    thread.start()

    failures: list[str] = []
    try:
        with sync_playwright() as p:
            browser = p.chromium.launch()
            for width in VIEWPORTS:
                page = browser.new_page(viewport={"width": width, "height": 900})
                for route, selectors in PAGE_SELECTORS.items():
                    page.goto(
                        f"http://127.0.0.1:{port}{route}",
                        wait_until="networkidle",
                    )

                    def measure(zoom_pct: int) -> dict[str, object]:
                        page.evaluate(
                            f"document.documentElement.style.fontSize = '{zoom_pct}%'"
                        )
                        return page.evaluate(
                            """(sels) => {
                                const res = {
                                    scrollWidth: document.documentElement.scrollWidth,
                                    clientWidth: document.documentElement.clientWidth,
                                    sizes: {}
                                };
                                for (const s of sels) {
                                    const el = document.querySelector(s);
                                    if (el) {
                                        res.sizes[s] = parseFloat(getComputedStyle(el).fontSize);
                                    }
                                }
                                return res;
                            }""",
                            list(selectors),
                        )

                    m100 = measure(100)
                    m200 = measure(200)

                    for label, data in (("100%", m100), ("200%", m200)):
                        sw = int(data["scrollWidth"])
                        cw = int(data["clientWidth"])
                        if sw > cw:
                            failures.append(
                                f"[{width}px {label}] {route}: horizontal overflow "
                                f"(scrollWidth={sw} > clientWidth={cw})"
                            )

                    sizes100: dict[str, float] = m100["sizes"]  # type: ignore[assignment]
                    sizes200: dict[str, float] = m200["sizes"]  # type: ignore[assignment]
                    for sel in selectors:
                        if sel not in sizes100:
                            failures.append(
                                f"[{width}px] {route}: selector {sel!r} not found"
                            )
                            continue
                        f1 = sizes100[sel]
                        f2 = sizes200[sel]
                        ratio = f2 / f1 if f1 else 0.0
                        if ratio < args.min_ratio:
                            failures.append(
                                f"[{width}px] {route} {sel}: {f1:.2f}px -> {f2:.2f}px "
                                f"(ratio={ratio:.2f}x < 2.00x)"
                            )
                        else:
                            print(
                                f"OK   [{width:4d}px] {route:17s} {sel:22s} "
                                f"{f1:6.2f}px -> {f2:6.2f}px ({ratio:.2f}x)"
                            )
                page.close()
            browser.close()
    finally:
        httpd.shutdown()
        httpd.server_close()

    if failures:
        print("\nFAILURES:", file=sys.stderr)
        for f in failures:
            print(f"  - {f}", file=sys.stderr)
        return 1

    print("\nAll 200% text resize and overflow checks passed.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
