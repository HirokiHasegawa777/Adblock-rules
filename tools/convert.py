#!/usr/bin/env python3
"""ABP形式のフィルターを Safari コンテンツブロッカーJSONに変換する。
使い方: convert.py 出力.json 入力1.txt [入力2.txt ...]
対応: ||domain^ / |http / /path / @@例外 / ##CSS / domain##CSS
      $third-party $script $image $stylesheet $xmlhttprequest $domain=a|b
未対応行は無視する。"""
import sys, json, re

LIMIT = 150000
TYPES = {"script": "script", "image": "image", "stylesheet": "style-sheet",
         "xmlhttprequest": "raw", "subdocument": "document", "font": "font",
         "media": "media", "popup": "popup"}

def regex_from_pattern(p):
    anchor_domain = p.startswith("||")
    if anchor_domain: p = p[2:]
    elif p.startswith("|"): p = "^" + p[1:]
    if p.endswith("|"): p = p[:-1] + "$"
    p = re.escape(p).replace(r"\*", ".*").replace(r"\^", r"[/:?=&]?")
    if anchor_domain: p = r"^[a-z]+://([^/]+\.)?" + p
    return p.lower()

def parse(line):
    line = line.strip()
    if not line or line[0] in "![":
        return None
    # 拡張CSS・CSS注入・スクリプトレット・HTMLフィルターは Safari ルールにできない
    if any(m in line for m in ("#?#", "#@?#", "#@#", "#$#", "#@$#", "#%#", "#@%#", "$$", "$@$")):
        return None
    if "##" in line:
        doms, sel = line.split("##", 1)
        if sel.startswith("+js") or ":-abp" in sel or ":has-text" in sel or ":xpath" in sel:
            return None
        trig = {"url-filter": ".*"}
        if doms:
            if any(d.startswith("~") or not d.isascii() for d in doms.split(",")): return None
            trig["if-domain"] = ["*" + d for d in doms.split(",")]
        return {"trigger": trig, "action": {"type": "css-display-none", "selector": sel}}
    exception = line.startswith("@@")
    if exception: line = line[2:]
    opts = ""
    if "$" in line:
        line, opts = line.rsplit("$", 1)
    if not line or "#" in line: return None
    trig = {"url-filter": regex_from_pattern(line)}
    # Safari の url-filter は ASCII のみ。1件でも混ざるとリスト全体がコンパイルできない
    if not trig["url-filter"].isascii(): return None
    rtypes, doms_if, doms_unless = [], [], []
    for o in filter(None, opts.split(",")):
        if o == "third-party": trig["load-type"] = ["third-party"]
        elif o in ("~third-party", "first-party"): trig["load-type"] = ["first-party"]
        elif o in TYPES: rtypes.append(TYPES[o])
        elif o.startswith("domain="):
            for d in o[7:].split("|"):
                if not d.isascii(): return None
                (doms_unless if d.startswith("~") else doms_if).append("*" + d.lstrip("~"))
        elif o in ("important", "match-case"): pass
        else: return None
    if rtypes: trig["resource-type"] = rtypes
    if doms_if: trig["if-domain"] = doms_if
    elif doms_unless: trig["unless-domain"] = doms_unless
    return {"trigger": trig,
            "action": {"type": "ignore-previous-rules" if exception else "block"}}

def lines(srcs):
    for src in srcs:
        yield from open(src, encoding="utf-8", errors="ignore")

def main(dst, *srcs):
    block, hide, allow, seen = [], [], [], set()
    for line in lines(srcs):
        try: r = parse(line)
        except re.error: r = None
        if not r: continue
        k = json.dumps(r, sort_keys=True)
        if k in seen: continue
        seen.add(k)
        t = r["action"]["type"]
        (hide if t == "css-display-none" else allow if t.startswith("ignore") else block).append(r)
    rules = (block + hide + allow)  # 例外は最後に置く必要がある
    if len(rules) > LIMIT:
        print(f"警告: {len(rules)}件。上限{LIMIT}を超過 → 先頭{LIMIT}件に切り詰め", file=sys.stderr)
        rules = (block + hide)[:LIMIT - len(allow)] + allow
    json.dump(rules, open(dst, "w"), ensure_ascii=False)
    print(f"{dst}: ブロック{len(block)} 非表示{len(hide)} 例外{len(allow)}")

if __name__ == "__main__":
    main(*sys.argv[1:])
