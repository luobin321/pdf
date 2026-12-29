#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""PDF locate / render / crop tool based on PyMuPDF (no external binaries).

Subcommands:
  info   PDF
  toc    PDF [--depth N]
  search PDF KEYWORD [KEYWORD ...] [--regex] [--case] [--context N] [--max N] [--bbox]
  text   PDF PAGE [--max-chars N]
  render PDF PAGE --out OUT [--dpi N] [--clip x0,y0,x1,y1] [--search KW]
                   [--pad P] [--below B] [--above A] [--union] [--full-width]
"""
import argparse
import os
import re
import sys

try:
    import pymupdf
except ImportError:  # older package name
    import fitz as pymupdf


def _utf8_stdio():
    for s in (sys.stdout, sys.stderr):
        try:
            s.reconfigure(encoding="utf-8", errors="replace")
        except Exception:
            pass


def _squash(s):
    return re.sub(r"\s+", " ", s).strip()


def _kw_pattern(kw, use_regex, case_sensitive):
    flags = 0 if case_sensitive else re.IGNORECASE
    if use_regex:
        return re.compile(kw, flags)
    words = kw.split()
    body = r"\s+".join(re.escape(w) for w in words)
    return re.compile(body, flags)


def cmd_info(args):
    doc = pymupdf.open(args.pdf)
    md = doc.metadata or {}
    print(f"file: {args.pdf}")
    print(f"pages: {doc.page_count}")
    print(f"title: {md.get('title', '')}")
    print(f"encrypted: {doc.is_encrypted}")
    chars = 0
    for page in doc:
        chars += len(page.get_text("text").strip())
    avg = chars // max(doc.page_count, 1)
    print(f"text chars: {chars} (avg {avg}/page)")
    print("text layer: " + ("yes" if avg >= 40 else "little/none - probably scanned, render pages and read visually"))
    toc = doc.get_toc()
    print(f"bookmarks: {len(toc)}")
    if toc:
        for lvl, title, pno in toc[:12]:
            print(f"  {'  ' * (lvl - 1)}{title}  -> p.{pno}")
        if len(toc) > 12:
            print(f"  ... ({len(toc) - 12} more, run: toc)")


def cmd_toc(args):
    doc = pymupdf.open(args.pdf)
    toc = doc.get_toc()
    if not toc:
        print("(no bookmarks/outline in this PDF)")
        return
    for lvl, title, pno in toc:
        if lvl <= args.depth:
            print(f"{'  ' * (lvl - 1)}{title}  -> p.{pno}")


def cmd_search(args):
    doc = pymupdf.open(args.pdf)
    found_any = False
    for kw in args.keywords:
        pat = _kw_pattern(kw, args.regex, args.case)
        hits = []
        for pno, page in enumerate(doc, 1):
            text = page.get_text("text")
            for m in pat.finditer(text):
                hits.append((pno, m))
                if len(hits) >= args.max:
                    break
            if len(hits) >= args.max:
                break
        print(f"== keyword: {kw!r}  -> {len(hits)} hit(s)" + (" (truncated)" if len(hits) >= args.max else ""))
        for pno, m in hits:
            found_any = True
            page = doc[pno - 1]
            text = page.get_text("text")
            a = max(0, m.start() - args.context)
            b = min(len(text), m.end() + args.context)
            snippet = _squash(text[a:b])
            print(f"  p.{pno}: ...{snippet}...")
            if args.bbox:
                rects = page.search_for(_squash(m.group(0)))
                if rects:
                    r = rects[0]
                    print(f"        first rect: [{r.x0:.1f},{r.y0:.1f},{r.x1:.1f},{r.y1:.1f}]  (page size {page.rect.width:.0f}x{page.rect.height:.0f} pt)")
    if not found_any:
        print("No hits. Try: shorter keywords / synonyms / --regex; if the PDF is scanned (see: info), render the page and read it visually.")


def cmd_text(args):
    doc = pymupdf.open(args.pdf)
    pno = args.page
    if pno < 1 or pno > doc.page_count:
        sys.exit(f"page {pno} out of range 1..{doc.page_count}")
    t = doc[pno - 1].get_text("text")
    if not t.strip():
        print("(this page has no text layer - probably scanned; render it and read visually)")
        return
    if args.max_chars and len(t) > args.max_chars:
        t = t[: args.max_chars] + f"\n... (truncated, {len(t)} chars total)"
    print(t.strip())


def _parse_clip(s):
    parts = [float(x) for x in s.split(",")]
    if len(parts) != 4:
        sys.exit("--clip expects x0,y0,x1,y1 in PDF points (origin top-left)")
    return pymupdf.Rect(*parts)


def cmd_render(args):
    doc = pymupdf.open(args.pdf)
    pno = args.page
    if pno < 1 or pno > doc.page_count:
        sys.exit(f"page {pno} out of range 1..{doc.page_count}")
    page = doc[pno - 1]
    pr = page.rect
    clip = None
    if args.clip:
        clip = _parse_clip(args.clip) & pr
    elif args.search:
        rects = page.search_for(args.search)
        if not rects:
            # fall back: try first word only
            rects = page.search_for(args.search.split()[0]) if args.search.split() else []
        if not rects:
            sys.exit(f"keyword {args.search!r} not found on page {pno}; run 'search' to check the page/keyword")
        if args.union:
            clip = pymupdf.Rect(rects[0])
            for r in rects[1:]:
                clip |= r
        else:
            clip = pymupdf.Rect(rects[0])
        x0 = pr.x0 if args.full_width else clip.x0 - args.pad
        x1 = pr.x1 if args.full_width else clip.x1 + args.pad
        clip = pymupdf.Rect(x0, clip.y0 - args.above, x1, clip.y1 + args.below) & pr
    pix = page.get_pixmap(dpi=args.dpi, clip=clip, alpha=False)
    out = os.path.abspath(args.out)
    os.makedirs(os.path.dirname(out), exist_ok=True) if os.path.dirname(out) else None
    pix.save(out)
    c = f" clip=[{clip.x0:.1f},{clip.y0:.1f},{clip.x1:.1f},{clip.y1:.1f}]" if clip else " (full page)"
    print(f"saved: {out}  {pix.width}x{pix.height}px  dpi={args.dpi}  page={pno}{c}")


def main():
    _utf8_stdio()
    ap = argparse.ArgumentParser(prog="pdf_tool.py", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)

    p = sub.add_parser("info", help="page count, metadata, text-layer check, bookmarks")
    p.add_argument("pdf")
    p.set_defaults(func=cmd_info)

    p = sub.add_parser("toc", help="list PDF bookmarks/outline with page numbers")
    p.add_argument("pdf")
    p.add_argument("--depth", type=int, default=3)
    p.set_defaults(func=cmd_toc)

    p = sub.add_parser("search", help="keyword search across all pages")
    p.add_argument("pdf")
    p.add_argument("keywords", nargs="+")
    p.add_argument("--regex", action="store_true")
    p.add_argument("--case", action="store_true", help="case sensitive (default: ignore case)")
    p.add_argument("--context", type=int, default=60, help="characters of context around hit (default 60)")
    p.add_argument("--max", type=int, default=40, help="max hits (default 40)")
    p.add_argument("--bbox", action="store_true", help="also print rect of first hit (for clip)")
    p.set_defaults(func=cmd_search)

    p = sub.add_parser("text", help="dump one page's text")
    p.add_argument("pdf")
    p.add_argument("page", type=int, help="1-based PDF page number")
    p.add_argument("--max-chars", type=int, default=8000)
    p.set_defaults(func=cmd_text)

    p = sub.add_parser("render", help="render a page/region to PNG")
    p.add_argument("pdf")
    p.add_argument("page", type=int, help="1-based PDF page number")
    p.add_argument("--out", required=True, help="output PNG path")
    p.add_argument("--dpi", type=int, default=200)
    p.add_argument("--clip", help="x0,y0,x1,y1 in PDF points, origin top-left")
    p.add_argument("--search", help="clip to the first hit of this text on the page")
    p.add_argument("--union", action="store_true", help="with --search: cover all hits")
    p.add_argument("--full-width", action="store_true", help="with --search: use full page width (good for tables below a heading)")
    p.add_argument("--pad", type=float, default=12.0, help="padding around search hit (pt)")
    p.add_argument("--above", type=float, default=12.0, help="extra space above hit (pt)")
    p.add_argument("--below", type=float, default=30.0, help="extra space below hit (pt)")
    p.set_defaults(func=cmd_render)

    args = ap.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
