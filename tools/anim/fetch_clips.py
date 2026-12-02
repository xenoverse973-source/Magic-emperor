#!/usr/bin/env python3
"""Télécharge les clips Higgsfield listés dans clip_urls.txt et les dépose dans
clips/<nom>.glb, nommés d'après plan.py.

Un même clip du catalogue peut servir à plusieurs animations du jeu
(ex. 127 -> charge_start, charge_hold, charge_release) : il est alors copié sous
chacun de ces noms.

Usage (depuis la racine du projet, Windows ou Linux) :
    python tools/anim/fetch_clips.py            # télécharge ce qui manque
    python tools/anim/fetch_clips.py --force    # retélécharge tout
    python tools/anim/fetch_clips.py --dry-run  # affiche seulement le plan
Puis : tools/run_test.sh import_anims  (ou Godot : -- --test=import_anims)

Les liens Higgsfield peuvent expirer : en cas d'erreur 403/404, régénérer les
URL avec l'outil Higgsfield jobs_wait (id des jobs dans jobs.txt).
"""
import shutil
import sys
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
CLIPS = HERE / "clips"
CACHE = HERE / "clips" / ".cache"


def load_plan():
    ns = {}
    exec((HERE / "plan.py").read_text(encoding="utf-8"), ns)
    return ns["PLAN"]


def load_urls():
    urls = {}
    for line in (HERE / "clip_urls.txt").read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        cid, _job, url = line.split()
        urls[int(cid)] = url
    return urls


def main() -> int:
    force = "--force" in sys.argv
    dry = "--dry-run" in sys.argv
    plan = load_plan()
    urls = load_urls()
    targets = {}  # id catalogue -> [noms]
    for _num, name, cid in plan:
        if cid is not None and cid in urls:
            targets.setdefault(cid, []).append(name)
    missing = sorted({cid for _n, _nm, cid in plan if cid is not None and cid not in urls})
    print(f"{len(urls)} clips générés -> {sum(len(v) for v in targets.values())} animations du jeu")
    if missing:
        print(f"{len(missing)} id du plan sans clip généré (non téléchargés) : {missing}")
    CLIPS.mkdir(exist_ok=True)
    CACHE.mkdir(exist_ok=True)
    errors = 0
    for cid, names in sorted(targets.items()):
        cached = CACHE / f"{cid}.glb"
        if dry:
            print(f"  {cid:>4} -> {', '.join(n + '.glb' for n in names)}")
            continue
        if force or not cached.exists() or cached.stat().st_size == 0:
            try:
                with urllib.request.urlopen(urls[cid], timeout=120) as r, open(cached, "wb") as f:
                    shutil.copyfileobj(r, f)
            except Exception as e:  # lien expiré, réseau…
                print(f"  ÉCHEC {cid} : {e}")
                errors += 1
                continue
        if cached.read_bytes()[:4] != b"glTF":
            print(f"  ÉCHEC {cid} : le fichier reçu n'est pas un GLB")
            cached.unlink()
            errors += 1
            continue
        for n in names:
            shutil.copyfile(cached, CLIPS / f"{n}.glb")
        print(f"  {cid:>4} -> {', '.join(names)}")
    print("terminé" + (f" avec {errors} échec(s)" if errors else ""))
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
