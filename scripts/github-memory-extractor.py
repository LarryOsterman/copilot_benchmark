#!/usr/bin/env python3
"""
GitHub Copilot Memory Extractor

Extracts Copilot Memory data from the GitHub web UI using Playwright browser
automation. This is the only reliable method — GitHub provides no REST API or
GraphQL endpoint for memory data.

Usage:
    # First time: authenticate interactively (saves session)
    python github-memory-extractor.py --login

    # Extract memories using saved session
    python github-memory-extractor.py --owner LarryOsterman --repo ralph-loop-20260213-102052

    # Extract and save to file
    python github-memory-extractor.py --owner LarryOsterman --repo ralph-loop-20260213-102052 -o memories.json
"""

import argparse
import json
import sys
import time
from pathlib import Path

from playwright.sync_api import sync_playwright, TimeoutError as PlaywrightTimeout

AUTH_STATE_DIR = Path(__file__).parent / ".playwright-auth"
AUTH_STATE_FILE = AUTH_STATE_DIR / "github-state.json"


def login(headed: bool = True) -> None:
    """Interactive GitHub login — saves browser state for future use.
    
    Uses a persistent Playwright user-data directory so cookies, sessions,
    and 2FA state persist across runs (like a real browser profile).
    """
    AUTH_STATE_DIR.mkdir(parents=True, exist_ok=True)

    with sync_playwright() as p:
        # Use persistent context — acts like a real browser profile that
        # remembers logins, 2FA, etc. across runs.
        context = p.chromium.launch_persistent_context(
            user_data_dir=str(AUTH_STATE_DIR / "profile"),
            headless=not headed,
            channel="chrome",       # Use installed Chrome (better compat with GitHub)
        )
        page = context.pages[0] if context.pages else context.new_page()

        page.goto("https://github.com", wait_until="commit", timeout=30000)
        page.wait_for_timeout(3000)

        # Check if we're already logged in
        cookies = context.cookies("https://github.com")
        logged_in = next(
            (c for c in cookies if c["name"] == "logged_in"), None
        )
        if logged_in and logged_in["value"] == "yes":
            username = _get_username(page)
            print(f"Already authenticated as: {username}")
            context.storage_state(path=str(AUTH_STATE_FILE))
            print(f"Session saved to {AUTH_STATE_FILE}")
            context.close()
            return

        # Navigate to login
        page.goto("https://github.com/login", wait_until="commit", timeout=30000)
        print("A browser window has opened. Please sign in to GitHub.")
        print("Waiting for authentication (checking every 3 seconds, timeout: 5 min) ...")

        for _ in range(100):
            time.sleep(3)
            try:
                cookies = context.cookies("https://github.com")
                logged_in = next(
                    (c for c in cookies if c["name"] == "logged_in"), None
                )
                if logged_in and logged_in["value"] == "yes":
                    break
            except Exception:
                continue
        else:
            print("ERROR: Login timed out after 5 minutes.", file=sys.stderr)
            context.close()
            sys.exit(1)

        username = _get_username(page)
        print(f"Authenticated as: {username}")

        context.storage_state(path=str(AUTH_STATE_FILE))
        print(f"Session saved to {AUTH_STATE_FILE}")
        context.close()


def _get_username(page) -> str:
    """Extract the logged-in username from the current page."""
    try:
        page.goto("https://github.com", wait_until="commit", timeout=30000)
        page.wait_for_timeout(3000)
        meta = page.locator("meta[name='user-login']")
        if meta.count() > 0:
            name = meta.get_attribute("content")
            if name:
                return name
        profile = page.locator("a[data-login]")
        if profile.count() > 0:
            name = profile.first.get_attribute("data-login")
            if name:
                return name
    except Exception:
        pass
    return "(verified via cookie)"


def extract_memories(owner: str, repo: str, headed: bool = False) -> list[dict]:
    """Extract Copilot memories from the repository settings page."""
    profile_dir = AUTH_STATE_DIR / "profile"
    if not profile_dir.exists():
        print("No saved session. Run with --login first.", file=sys.stderr)
        sys.exit(1)

    url = f"https://github.com/{owner}/{repo}/settings/copilot/memory"

    with sync_playwright() as p:
        # Use the same persistent profile from login() — carries all cookies
        context = p.chromium.launch_persistent_context(
            user_data_dir=str(profile_dir),
            headless=not headed,
            channel="chrome",
        )
        page = context.pages[0] if context.pages else context.new_page()

        print(f"Navigating to {url} ...")
        page.goto(url, wait_until="commit", timeout=30000)
        page.wait_for_timeout(5000)  # Let the React SPA hydrate

        # Check if we landed on a login page (session expired)
        if "/login" in page.url:
            print("Session expired. Run with --login to re-authenticate.", file=sys.stderr)
            context.close()
            sys.exit(1)

        # Check for 404 / not-found
        if page.locator("img[alt='404']").count() > 0 or "Page not found" in page.title():
            print(f"Page not found. Verify the repo exists and you have admin access.", file=sys.stderr)
            context.close()
            sys.exit(1)

        # Wait for the React app to render the memory list
        page.wait_for_timeout(3000)

        memories = _parse_memories_from_page(page)

        # Save updated state
        try:
            context.storage_state(path=str(AUTH_STATE_FILE))
        except Exception:
            pass
        context.close()

    return memories


def _parse_memories_from_page(page) -> list[dict]:
    """Parse memory entries from the rendered page DOM."""
    memories = []

    # Strategy 1: Look for embedded JSON data in <script> tags
    # GitHub React apps often inject data as JSON in the initial payload
    script_tags = page.locator("script[type='application/json']").all()
    for tag in script_tags:
        try:
            data = json.loads(tag.inner_text())
            found = _search_json_for_memories(data)
            if found:
                return found
        except (json.JSONDecodeError, Exception):
            continue

    # Strategy 2: Look for React props in data attributes
    react_roots = page.locator("[data-target*='copilot'], [data-catalyst-component*='memory'], [data-view-component]").all()
    for el in react_roots:
        try:
            props_attr = el.get_attribute("data-props") or el.get_attribute("data-catalyst-initial-state")
            if props_attr:
                data = json.loads(props_attr)
                found = _search_json_for_memories(data)
                if found:
                    return found
        except (json.JSONDecodeError, Exception):
            continue

    # Strategy 3: Parse visible DOM list items
    # Look for common list/table patterns that memory pages might use
    selectors = [
        "li[id*='memory'], li[class*='memory']",
        "tr[id*='memory'], tr[class*='memory']",
        "div[class*='memory-item'], div[class*='MemoryItem']",
        "[data-testid*='memory']",
        ".Box-row",                    # GitHub uses Box-row for list items
        "ul.js-memory-list > li",
    ]

    for selector in selectors:
        items = page.locator(selector).all()
        if items:
            for item in items:
                text = item.inner_text().strip()
                if text:
                    memories.append({"raw_text": text})
            if memories:
                return memories

    # Strategy 4: Extract the full page content and search for memory-like
    # blocks. This is the broadest fallback.
    content = page.content()

    # Look for any JSON payloads in the full HTML
    import re
    json_pattern = re.compile(r'(?:data-props|data-payload)=["\']({[^"\']+})["\']')
    for match in json_pattern.finditer(content):
        try:
            data = json.loads(match.group(1).replace("&quot;", '"'))
            found = _search_json_for_memories(data)
            if found:
                return found
        except (json.JSONDecodeError, Exception):
            continue

    # Strategy 5: Get all visible text blocks in the main content area as a last resort
    main_content = page.locator("main, #js-repo-pjax-container, .container-lg, [role='main']").first
    if main_content.count():
        all_text = main_content.inner_text()
        if all_text.strip():
            # Return the raw text so the user can at least see what's on the page
            memories.append({"raw_page_text": all_text.strip()})

    return memories


def _search_json_for_memories(data, depth=0) -> list[dict] | None:
    """Recursively search a JSON structure for memory-like objects."""
    if depth > 10:
        return None

    if isinstance(data, list):
        # Check if this list looks like memory entries
        if len(data) > 0 and isinstance(data[0], dict):
            keys = set(data[0].keys())
            memory_keys = {"subject", "fact", "content", "text", "body", "memory", "id"}
            if keys & memory_keys:
                return data
        # Recurse into list items
        for item in data:
            found = _search_json_for_memories(item, depth + 1)
            if found:
                return found

    elif isinstance(data, dict):
        # Check direct keys for memory collections
        for key in ("memories", "memory_list", "items", "nodes", "entries", "data"):
            if key in data and isinstance(data[key], list):
                found = _search_json_for_memories(data[key], depth + 1)
                if found:
                    return found
        # Recurse into dict values
        for val in data.values():
            if isinstance(val, (dict, list)):
                found = _search_json_for_memories(val, depth + 1)
                if found:
                    return found

    return None


def main():
    parser = argparse.ArgumentParser(
        description="Extract GitHub Copilot Memory data via browser automation"
    )
    parser.add_argument("--login", action="store_true",
                        help="Interactive GitHub login (saves session for later)")
    parser.add_argument("--owner", help="Repository owner")
    parser.add_argument("--repo", help="Repository name")
    parser.add_argument("-o", "--output", help="Output JSON file path")
    parser.add_argument("--headed", action="store_true",
                        help="Run with visible browser window (useful for debugging)")

    args = parser.parse_args()

    if args.login:
        login(headed=True)
        return

    if not args.owner or not args.repo:
        parser.error("--owner and --repo are required (or use --login)")

    memories = extract_memories(args.owner, args.repo, headed=args.headed)

    result = {
        "repository": f"{args.owner}/{args.repo}",
        "extracted_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "memory_count": len(memories),
        "memories": memories,
    }

    output_json = json.dumps(result, indent=2, ensure_ascii=False)

    if args.output:
        Path(args.output).write_text(output_json, encoding="utf-8")
        print(f"Wrote {len(memories)} memories to {args.output}")
    else:
        print(output_json)


if __name__ == "__main__":
    main()
