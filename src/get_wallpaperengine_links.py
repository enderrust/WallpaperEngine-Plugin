#!/usr/bin/env python3
"""Search the public Wallpaper Engine Steam Workshop catalogue."""
import concurrent.futures
import json
import re
import time
import urllib.parse
import urllib.request

APP_ID = "431960"
BROWSE_URL = "https://steamcommunity.com/workshop/browse/"
USER_AGENT = (
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/125.0.0.0 Safari/537.36"
)
SSR_RE = re.compile(
    r'<script type="application/json" id="valve-ssr-data"[^>]*>(.*?)</script>',
    re.S,
)
SIZE_RE = re.compile(r"^\s*(\d+)\s*[xX]\s*(\d+)\s*$")
PAGE_WORKERS = 4


def _find_browse_items(payload):
    query_data = payload.get("renderContext", {}).get("queryData")
    if not query_data:
        return []
    if isinstance(query_data, str):
        query_data = json.loads(query_data)
    for query in query_data.get("queries") or []:
        key = query.get("queryKey") or []
        if not key or key[0] != "workshop_browse":
            continue
        data = (query.get("state") or {}).get("data") or {}
        results = data.get("results")
        if isinstance(results, list):
            return results
    return []


def fetch_page(query, page, sort="toprated", timeout=25):
    params = {
        "appid": APP_ID,
        "browsesort": sort,
        "section": "readytouseitems",
        "actualsort": sort,
        "p": str(page),
    }
    if query:
        params["searchtext"] = query
    url = BROWSE_URL + "?" + urllib.parse.urlencode(params)
    request = urllib.request.Request(
        url,
        headers={
            "User-Agent": USER_AGENT,
            "Accept": "text/html,application/xhtml+xml",
            "Accept-Language": "en-US,en;q=0.8",
        },
    )
    last_error = None
    for attempt in range(3):
        try:
            with urllib.request.urlopen(request, timeout=timeout) as response:
                html = response.read().decode("utf-8", "replace")
            break
        except Exception as error:
            last_error = error
            if attempt < 2:
                time.sleep(0.5 * (attempt + 1))
    else:
        raise last_error
    match = SSR_RE.search(html)
    if not match:
        return []
    return _find_browse_items(json.loads(match.group(1)))


def _dimensions(item):
    for tag in item.get("tags") or []:
        value = str((tag or {}).get("display_name") or (tag or {}).get("tag") or "")
        match = SIZE_RE.match(value)
        if match:
            return int(match.group(1)), int(match.group(2))
    return 0, 0


def _collect_page(query, page):
    results = fetch_page(query, page)
    page_items = []
    for item in results:
        file_id = str(item.get("publishedfileid") or "").strip()
        preview = str(item.get("preview_url") or "").strip()
        if not file_id or not preview:
            continue
        try:
            subs = int(item.get("lifetime_subscriptions") or item.get("subscriptions") or 0)
        except (TypeError, ValueError):
            subs = 0
        width, height = _dimensions(item)
        page_items.append({
            "thumb": preview,
            "image": preview,
            "referer": "https://steamcommunity.com/sharedfiles/filedetails/?id=" + file_id,
            "width": width,
            "height": height,
            "title": str(item.get("title") or "").strip(),
            "weId": file_id,
            "subs": subs,
        })
    return page_items


def iter_results(query, max_pages=8, max_results=0, stop_event=None):
    pages = max(1, int(max_pages))
    collected = []
    page_one_failed = False

    pool = concurrent.futures.ThreadPoolExecutor(max_workers=PAGE_WORKERS)
    try:
        futures = {
            pool.submit(_collect_page, query, page): page
            for page in range(1, pages + 1)
        }
        for future in concurrent.futures.as_completed(futures):
            if stop_event is not None and stop_event.is_set():
                break
            page = futures[future]
            try:
                page_items = future.result()
            except Exception:
                if page == 1:
                    page_one_failed = True
                continue
            collected.extend(page_items)
    finally:
        stopped = stop_event is not None and stop_event.is_set()
        pool.shutdown(wait=not stopped, cancel_futures=stopped)

    if page_one_failed:
        raise RuntimeError("workshop page 1 failed")

    seen = set()
    unique = []
    for item in collected:
        if item["weId"] in seen:
            continue
        seen.add(item["weId"])
        unique.append(item)
    unique.sort(key=lambda e: e.get("subs") or 0, reverse=True)
    emitted = 0
    for item in unique:
        if stop_event is not None and stop_event.is_set():
            break
        if max_results and max_results > 0 and emitted >= max_results:
            break
        emitted += 1
        yield item


def _self_test():
    items = list(iter_results("city", max_pages=2, max_results=5))
    assert items, "no results"
    assert all(str(i["weId"]).isdigit() for i in items), "bad weId"
    subs = [i["subs"] for i in items]
    assert subs == sorted(subs, reverse=True), "not sorted by subs"
    assert all(i["thumb"].startswith("https://") for i in items), "bad thumb"
    print("self-test ok: {} items".format(len(items)))


if __name__ == "__main__":
    import sys
    if len(sys.argv) > 1 and sys.argv[1] == "--self-test":
        _self_test()
    else:
        for entry in iter_results(" ".join(sys.argv[1:]).strip()):
            print("{}|{}|{}|{}".format(entry["weId"], entry["subs"], entry["title"], entry["thumb"]))