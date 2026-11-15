#!/usr/bin/env python3
"""Add the article link to the exported Markdown of a blog post.

export-post.sh runs this after md2zhihu has written the exports of a post:

    python3 add-article-link.py <source.md> <export.md>...

The link is the post's address on the site. A `-cn` post links to its English
version, the file without the `-cn` suffix, when that file has a `url`; any
other post links to its own `url`. The script writes

    Article link: [<URL>](<URL>)

at the top of each export and again before its trailing link definitions,
where layouts/_partials/article-link.html puts the link on the site. When
neither file has a `url`, the exports stay unchanged and a warning is printed.
"""

import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DEFINITION = re.compile(r"^\s*\[[^\]]+\]:\s*\S")


def base_url():
    """Return the site's base URL from hugo.yaml, without the trailing slash."""
    config = (ROOT / "hugo.yaml").read_text(encoding="utf-8")
    m = re.search(r"^baseURL:\s*(\S+)", config, re.M)
    if not m:
        sys.exit("add-article-link.py: hugo.yaml has no baseURL")
    return m.group(1).strip("'\"").rstrip("/")


def front_matter_url(path):
    """Return the `url` field of a source's front matter, or None."""
    lines = path.read_text(encoding="utf-8").split("\n")
    if lines[0] != "---":
        return None
    for line in lines[1:]:
        if line == "---":
            break
        m = re.match(r"url:\s*(\S+)", line)
        if m:
            return m.group(1).strip("'\"")
    return None


def article_url(source):
    """Return the URL that the article link of `source` points to, or None."""
    url = None
    if source.name.endswith("-cn.md"):
        english = source.with_name(source.name[: -len("-cn.md")] + ".md")
        if english.exists():
            url = front_matter_url(english)
    url = url or front_matter_url(source)
    return base_url() + url if url else None


def with_article_link(text, url):
    """Return `text` with the article link at the top and before its definitions."""
    line = f"Article link: [{url}]({url})"
    lines = text.rstrip("\n").split("\n")

    # The trailing link definitions, with the blank lines among them.
    k = len(lines)
    while k > 0 and (not lines[k - 1].strip() or DEFINITION.match(lines[k - 1])):
        k -= 1
    body = "\n".join(lines[:k]).strip("\n")
    definitions = "\n".join(lines[k:]).strip("\n")

    out = f"{line}\n\n{body}\n\n{line}\n"
    if definitions:
        out += f"\n{definitions}\n"
    return out


def main():
    parser = argparse.ArgumentParser(
        description="Add the article link to the exported Markdown of a blog post.")
    parser.add_argument(
        "source", type=Path,
        help="the post's source, such as _src/2026-11-15-raft-relaxed-read/raft-relaxed-read-cn.md")
    parser.add_argument(
        "exports", type=Path, nargs="+",
        help="the exported Markdown files to update in place")
    args = parser.parse_args()

    url = article_url(args.source)
    if not url:
        print(f"add-article-link.py: neither {args.source} nor its English version has a url;"
              " the exports keep no article link", file=sys.stderr)
        return

    for path in args.exports:
        text = path.read_text(encoding="utf-8")
        if text.startswith("Article link: "):
            continue
        path.write_text(with_article_link(text, url), encoding="utf-8")


if __name__ == "__main__":
    main()
