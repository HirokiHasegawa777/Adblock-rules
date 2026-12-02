#!/usr/bin/env python3
"""フィルターリストから DNS ブロック用のドメイン一覧を作る。
使い方: build_dns.py 出力.txt 入力1.txt [入力2.txt ...]
対応: ||domain^ （オプションなし / $important / $third-party / $all）、hosts形式、@@||domain^ 例外
ページ単位の指定（$domain= や $script など）はDNSでは扱えないため除外する。"""
import sys, re

DOMAIN = r"([a-z0-9_-]+(?:\.[a-z0-9_-]+)+)"
RULE = re.compile(r"^(@@)?\|\|" + DOMAIN + r"\^(?:\$(.*))?$")
HOSTS = re.compile(r"^(?:0\.0\.0\.0|127\.0\.0\.1)\s+" + DOMAIN + r"\s*(?:#.*)?$")
OK_OPTS = {"", "important", "third-party", "3p", "all"}

def main(dst, *srcs):
    block, allow = set(), set()
    for src in srcs:
        for line in open(src, encoding="utf-8", errors="ignore"):
            line = line.strip().lower()
            if m := RULE.match(line):
                exc, dom, opts = m.group(1), m.group(2), m.group(3) or ""
                if not set(opts.split(",")) <= OK_OPTS: continue
                (allow if exc else block).add(dom)
            elif m := HOSTS.match(line):
                if m.group(1) not in ("localhost", "0.0.0.0"): block.add(m.group(1))

    def covered(d, s):  # d 自身か親ドメインが s に含まれるか
        parts = d.split(".")
        return any(".".join(parts[i:]) in s for i in range(len(parts) - 1))

    # 例外に一致するもの・例外の親を除外（親を消すと子の許可が効かなくなるため）
    block = {d for d in block if not covered(d, allow)}
    allow_parents = {".".join(a.split(".")[i:]) for a in allow for i in range(1, len(a.split(".")) - 1)}
    block -= allow_parents
    # 親が登録済みのサブドメインは冗長なので削る
    def redundant(d):
        parts = d.split(".")
        return any(".".join(parts[i:]) in block for i in range(1, len(parts) - 1))
    final = sorted(d for d in block if not redundant(d))  # バイト順。アプリ側は二分探索する
    open(dst, "w").write("\n".join(final) + "\n")
    print(f"{dst}: {len(final)}ドメイン（例外{len(allow)}件を適用）")

if __name__ == "__main__":
    main(*sys.argv[1:])
