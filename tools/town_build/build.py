#!/usr/bin/env python3
"""Builds the town and the houses from the originals: build.py town|outside|inn|lib|craft|all [--repo target folder]
Everything in between lies in build/town_build and is made again when it is missing."""
import argparse, os, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
import paths
HERE = os.path.dirname(os.path.abspath(__file__))


def run(script, *args, **env):
    print('>', script, *args, *env.items(), flush=True)
    p = subprocess.run([sys.executable, os.path.join(HERE, script), *args], env={**os.environ, **env},
                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if p.returncode:
        sys.exit('%s failed:\n%s' % (script, p.stdout[-3000:]))


def town(repo):
    # the cut pieces are written by the first part, the others share them; two at once need about 6 GB
    run('town/bake.py', PART='day')
    with ThreadPoolExecutor(2) as pool:
        list(pool.map(lambda e: run('town/bake.py', **e), [dict(PART='evening'), dict(PART='market')]))
        # stage 1 last: it writes town.json, which the game starts with
        list(pool.map(lambda s: run('town/bake.py', PART='map', SHELL_=s), ['2', '3']))
    run('town/bake.py', PART='map', SHELL_='1')
    run('town/togame.py', repo)
    outside(repo)


def outside(repo):
    "the three open houses at every stage of their parts"
    with ThreadPoolExecutor(2) as pool:
        list(pool.map(lambda h: run('town/bake.py', PART='outside', HOUSE=h), ['Gasthaus', 'Bücherei', 'Handwerkerhof']))
    run('town/outside_togame.py', repo)


def houses(names, repo):
    for script, out in (('kit', 'empty.npz'), ('plate', 'ref.npz'), ('mask', 'masks.npz'), ('mask2', 'masks2.npz')):
        if not os.path.exists(paths.WORK + out):
            run('houses/%s.py' % script)
    with ThreadPoolExecutor(2) as pool:
        list(pool.map(lambda n: run('houses/togame.py', repo, n), names))


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('what', choices=['town', 'outside', 'inn', 'lib', 'craft', 'all'])
    p.add_argument('--repo', default=paths.ROOT, help='write the result there instead of into the game')
    a = p.parse_args()
    if a.what in ('town', 'all'):
        town(a.repo)
    elif a.what == 'outside':
        outside(a.repo)
    if a.what not in ('town', 'outside'):
        houses(['inn', 'lib', 'craft'] if a.what == 'all' else [a.what], a.repo)
