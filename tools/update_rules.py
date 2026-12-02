#!/usr/bin/env python3
"""公開フィルターを取得して Rules/ を作り直し、アプリ配信用の manifest.json を書く。
GitHub Actions から毎日実行される（手元でも python3 tools/update_rules.py で同じ結果になる）。

manifest.json はアプリが最初に取得するファイル。中身が変わったときだけ version を更新するので、
アプリは version を比べるだけで更新の有無が分かる。"""
import hashlib, json, os, re, subprocess, sys, time, urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FILTERS = os.path.join(ROOT, "filters")
RULES = os.path.join(ROOT, "Rules")
TOOLS = os.path.join(ROOT, "tools")

SOURCES = {
    "adguard_base.txt": "https://filters.adtidy.org/extension/safari/filters/2.txt",
    "adguard_japanese.txt": "https://filters.adtidy.org/extension/safari/filters/7.txt",
    "adguard_mobile.txt": "https://filters.adtidy.org/extension/safari/filters/11.txt",
    "adguard_dns.txt": "https://adguardteam.github.io/AdGuardSDNSFilter/Filters/filter.txt",
}
# アプリが取得するファイル（sns.json は手書きで小さいので同梱のみ）
PUBLISHED = ["ads.json", "dns_blocklist.txt"]
# 取得失敗や壊れたリストで中身が激減したら公開しない
MIN_ADS_RULES = 50000
MIN_DNS_DOMAINS = 50000


def download(name, url):
    req = urllib.request.Request(url, headers={"User-Agent": "rules-updater/1.0"})
    with urllib.request.urlopen(req, timeout=60) as r:
        data = r.read()
    if len(data) < 10000:
        sys.exit(f"{name}: 取得サイズが小さすぎます（{len(data)}バイト）")
    with open(os.path.join(FILTERS, name), "wb") as f:
        f.write(data)
    print(f"{name}: {len(data)}バイト")


def run(*args):
    subprocess.run([sys.executable, *args], check=True)


def check_safari(path):
    """Safari が受け付けない正規表現が1件でもあるとリスト全体が無効になるので、
    WebKit の制限（ASCII のみ・| や {} などの未対応構文なし）を事前に確認する。"""
    bad = []
    for r in json.load(open(path)):
        u = r["trigger"]["url-filter"]
        bare = re.sub(r"\\.", "", u)   # エスケープ済みの文字は除いて判定
        if not u.isascii() or any(t in bare for t in "|{}"):
            bad.append(u)
    if bad:
        sys.exit(f"Safari 非対応の url-filter が {len(bad)} 件: {bad[:3]}")


def sha256(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()


def main():
    for name, url in SOURCES.items():
        download(name, url)

    ads = os.path.join(RULES, "ads.json")
    dns = os.path.join(RULES, "dns_blocklist.txt")
    # ベース（世界共通）+ 日本語。日本語フィルターはベースと併用する前提で作られている
    run(os.path.join(TOOLS, "convert.py"), ads,
        *(os.path.join(FILTERS, n) for n in ("adguard_base.txt", "adguard_japanese.txt")))
    run(os.path.join(TOOLS, "build_dns.py"), dns,
        *(os.path.join(FILTERS, n) for n in
          ("adguard_dns.txt", "adguard_mobile.txt", "adguard_japanese.txt", "ads.txt")))

    n_ads = len(json.load(open(ads)))
    check_safari(ads)
    n_dns = sum(1 for _ in open(dns))
    if n_ads < MIN_ADS_RULES or n_dns < MIN_DNS_DOMAINS:
        sys.exit(f"件数が少なすぎるため中止（ads={n_ads}, dns={n_dns}）")

    files = {n: {"sha256": sha256(os.path.join(RULES, n)),
                 "size": os.path.getsize(os.path.join(RULES, n))} for n in PUBLISHED}
    manifest_path = os.path.join(RULES, "manifest.json")
    old = json.load(open(manifest_path)) if os.path.exists(manifest_path) else {}
    if old.get("files") == files:
        print("変更なし")
        return
    manifest = {"version": int(time.time()), "files": files,
                "counts": {"ads": n_ads, "dns": n_dns}}
    with open(manifest_path, "w") as f:
        json.dump(manifest, f, indent=2)
        f.write("\n")
    print(f"manifest.json 更新: version {manifest['version']}")


if __name__ == "__main__":
    main()
