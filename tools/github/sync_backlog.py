#!/usr/bin/env python3
"""Cria/atualiza labels, milestones e Issues no GitHub a partir de backlog.py.

Idempotente: labels com --force; milestones e Issues existentes (mesmo título) são
atualizados, não duplicados. Requer `gh` autenticado.
Uso: python -X utf8 tools/github/sync_backlog.py [--repo owner/name]
"""
import argparse
import json
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import backlog  # noqa: E402


def gh(*args: str, input_: str | None = None) -> str:
    r = subprocess.run(["gh", *args], capture_output=True, text=True, encoding="utf-8", input=input_)
    if r.returncode != 0:
        raise RuntimeError(f"gh {' '.join(args[:3])}...: {r.stderr.strip()}")
    return r.stdout


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", default="juniorrondini/genynho-rift-protocol")
    a = ap.parse_args()
    repo = a.repo

    for name, color in backlog.LABELS.items():
        gh("label", "create", name, "--color", color, "--force", "--repo", repo)
    print(f"labels: {len(backlog.LABELS)}")

    existing_ms = {m["title"]: m["number"] for m in json.loads(gh("api", f"repos/{repo}/milestones?state=all&per_page=100"))}
    for title, desc in backlog.MILESTONES:
        if title in existing_ms:
            gh("api", "-X", "PATCH", f"repos/{repo}/milestones/{existing_ms[title]}", "-f", f"description={desc}")
        else:
            gh("api", "-X", "POST", f"repos/{repo}/milestones", "-f", f"title={title}", "-f", f"description={desc}")
    print(f"milestones: {len(backlog.MILESTONES)}")

    existing = {i["title"]: i["number"] for i in json.loads(gh("issue", "list", "--repo", repo, "--state", "all", "--limit", "500", "--json", "title,number"))}
    for item in backlog.ISSUES:
        title = f"[{item['n']:02d}] {item['title']}"
        body = backlog.body(item)
        ms = backlog.M[item["m"]]
        if title in existing:
            num = existing[title]
            gh("issue", "edit", str(num), "--repo", repo, "--body-file", "-", "--milestone", ms, "--add-label", ",".join(item["labels"]), input_=body)
            print(f"atualizada #{num} {title}")
        else:
            out = gh("issue", "create", "--repo", repo, "--title", title, "--body-file", "-", "--milestone", ms, "--label", ",".join(item["labels"]), input_=body)
            num = int(out.strip().rsplit("/", 1)[-1])
            print(f"criada #{num} {title}")
            if num != item["n"]:
                print(f"  AVISO: número #{num} difere do backlog n={item['n']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
