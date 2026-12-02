"""Configuration-matrix stress bench (review 2.0.5). Launcher of tests/matrix205.lua.

Every configuration runs the WHOLE app (AdvancedIA.lua) in a fresh Lua state against the fake game of tests/host.lua,
extended by the driver to n cars on a closed-loop toy circuit (see the header of tests/matrix205.lua), and checks the
invariants listed there at every frame. Nothing of the game is read or written.

Families of configurations (ids are stable for a given seed and mode):
  base    profile x base settings (all tabs on / what the app sets by itself) x lateral convention x grid size x player
  preset  every built-in preset and the bare defaults, per profile
  rules   every rule set of src/config.lua (base, F1, F1_2026, GT, Endurance) for practice, qualifying and race
  sec     every tab switched off alone, and switched on alone, per profile
  oat     every profile setting one at a time: minimum, maximum and schema default, every enum value, both booleans,
          in every profile where the setting is not hidden
  goat    every global setting one at a time (bounds, enum values, flipped booleans)
  pair    rows where EVERY setting takes an extreme or default value at once, chosen to cover the pairs of values
  rand    random multi-setting combinations with random scenario, grid, convention, player, frame time
  scen    scenario variants: weekend (practice, qualifying, race in one run), restart, corrupt inputs, frame-time
          jitter and spikes, rain, interface drawn, erratic player, timed race, one-make, safety car, long circuit,
          blocked track, tabs / app / profile switched in the middle of the run, app reloaded in the middle of the run
  long    twenty simulated minutes per profile, events repeating, for state growth

Usage:
  python matrix205.py                 default run (about 15 minutes with 8 processes)
  python matrix205.py --thorough      longer runs, more rows and combinations
  python matrix205.py --quick         reduced run (under 3 minutes)
  python matrix205.py --seed 7        other random rows and combinations
  python matrix205.py --family oat,pair --jobs 4
  python matrix205.py --list          print the configuration ids and stop
  python matrix205.py --ids failing.txt   only the configurations listed in the file (one id per line)
  python matrix205.py --rerun 'oat/C/caution=8'      run one configuration and print everything it reports
  python matrix205.py --no-minimize   skip the reduction of failing multi-setting configurations
Results: tests/matrix205-out/results.json (every configuration) and summary.txt (what is printed at the end).
Exit code 1 when a hard invariant failed.
"""
import argparse
import json
import multiprocessing as mp
import os
import random
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
PROFILES = ['J', 'P', 'Q', 'C', 'H']
SESSION_PRESET = {'J': 'Circuit', 'P': 'Essais', 'Q': 'Qualifications', 'C': 'Course', 'H': None}
CONV = {
    'rh': dict(conv=dict(offset=-1, side=-1), world='rh'),                       # the game: -1 / -1, measured
    'lh': dict(conv=dict(offset=1, side=1), world='lh'),                         # mirrored world: 1 / 1, measured
    'rh-prov': dict(conv=dict(offset=-1, side=-1, provisional=True), world='rh'),  # fresh install, measure confirms
    'lh-prov': dict(conv=dict(offset=-1, side=-1, provisional=True), world='lh'),  # fresh install, measure contradicts
    'zero': dict(conv=dict(offset=0, side=0), world='rh'),                       # never measured: no lateral move
}
SIZES = [1, 2, 3, 12, 30, 60]
SIZE_FRAMES = {1: 600, 2: 900, 3: 900, 12: 1200, 30: 900, 60: 600}
HARD_EXCLUDE = {'bench_error', 'bench_exception'}


# ---------------------------------------------------------------- Lua literal
def lua(v):
    if v is None:
        return 'nil'
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, int):
        return str(v)
    if isinstance(v, float):
        if v != v:
            return '(0/0)'
        if v in (float('inf'), float('-inf')):
            return 'math.huge' if v > 0 else '-math.huge'
        return repr(v)
    if isinstance(v, str):
        assert all(32 <= ord(c) < 127 for c in v), v
        return '"' + v.replace('\\', '\\\\').replace('"', '\\"') + '"'
    if isinstance(v, dict):
        return '{' + ','.join('[%s]=%s' % (lua(k), lua(x)) for k, x in v.items()) + '}'
    if isinstance(v, (list, tuple)):
        return '{' + ','.join(lua(x) for x in v) + '}'
    raise TypeError(type(v))


def new_runtime(root):
    sys.path.insert(0, str(Path(root) / 'tests'))
    import test_pdr
    return test_pdr.runtime(Path(root))


def run_one(root, source, cfg):
    started = time.perf_counter()
    try:
        rt = new_runtime(root)
        fn = rt.execute("local M=require('tests/matrix205'); return function(source,cfg) return M.run(source,assert(loadstring('return '..cfg))()) end")
        res = json.loads(fn(source, lua({k: v for k, v in cfg.items() if k != 'family'})))
    except Exception as exc:  # the bench itself failed
        res = {'id': cfg['id'], 'ok': False, 'counts': {'bench_exception': 1}, 'soft': {}, 'sizes': [], 'stats': {}, 'log': {},
               'fails': [{'k': 'bench_exception', 'field': type(exc).__name__, 'm': str(exc)[:800], 'f': -1, 't': -1, 'car': -1, 'v': '', 'soft': False, 'n': 1}]}
    for key in ('counts', 'soft'):
        if not isinstance(res.get(key), dict):
            res[key] = {}
    res['wall'] = round(time.perf_counter() - started, 2)
    return res


def worker(root, inq, outq):
    source = (Path(root) / 'AdvancedIA.lua').read_text(encoding='utf-8')
    while True:
        item = inq.get()
        if item is None:
            return
        index, cfg = item
        outq.put(('start', index, os.getpid()))
        outq.put(('done', index, run_one(root, source, cfg)))


def run_all(root, configs, jobs, timeout=240, progress=None):
    """Runs every configuration in its own Lua state, jobs processes; a configuration that hangs is killed and reported."""
    results = [None] * len(configs)
    if not configs:
        return results
    jobs = max(1, min(jobs, len(configs)))
    inq, outq = mp.Queue(), mp.Queue()
    for item in enumerate(configs):
        inq.put(item)
    procs = {}

    def spawn():
        p = mp.Process(target=worker, args=(str(root), inq, outq), daemon=True)
        p.start()
        procs[p.pid] = [p, None, 0.0]

    for _ in range(jobs):
        spawn()
    done = 0
    last = time.time()
    while done < len(configs):
        try:
            kind, index, payload = outq.get(timeout=2)
        except Exception:
            kind = None
        now = time.time()
        if kind == 'start':
            if payload in procs:
                procs[payload][1] = index
                procs[payload][2] = now
        elif kind == 'done':
            results[index] = payload
            done += 1
            for rec in procs.values():
                if rec[1] == index:
                    rec[1] = None
        for pid, rec in list(procs.items()):
            p, index, since = rec
            if index is not None and results[index] is None and now - since > timeout:
                p.terminate()
                del procs[pid]
                results[index] = {'id': configs[index]['id'], 'ok': False, 'counts': {'hang': 1}, 'soft': {}, 'sizes': [], 'stats': {}, 'log': {}, 'wall': timeout,
                                  'fails': [{'k': 'hang', 'field': 'timeout', 'm': 'no result after %d s: killed' % timeout, 'f': -1, 't': -1, 'car': -1, 'v': '', 'soft': False, 'n': 1}]}
                done += 1
                spawn()
            elif not p.is_alive() and index is not None and results[index] is None:
                del procs[pid]
                results[index] = {'id': configs[index]['id'], 'ok': False, 'counts': {'crash': 1}, 'soft': {}, 'sizes': [], 'stats': {}, 'log': {}, 'wall': 0,
                                  'fails': [{'k': 'crash', 'field': 'process', 'm': 'the Lua process died', 'f': -1, 't': -1, 'car': -1, 'v': '', 'soft': False, 'n': 1}]}
                done += 1
                spawn()
        if progress and now - last > 20:
            last = now
            progress(done, len(configs))
    for _ in procs:
        inq.put(None)
    for p, _, _ in procs.values():
        p.join(timeout=5)
        if p.is_alive():
            p.terminate()
    return results


# ---------------------------------------------------------------- enumeration
def describe(root):
    rt = new_runtime(root)
    desc = json.loads(rt.execute("return require('tests/matrix205').describe()"))
    # values of the preset that the app applies by itself to each profile (base of the one-at-a-time runs)
    preset = rt.execute("""
      local C=require('src/config'); local J=require('tests/matrix205').json
      local out={}
      for _,p in ipairs(C.profiles) do
       local name=({J='Circuit',P='Essais',Q='Qualifications',C='Course'})[p]
       local t=name and C.preset(name,p) or C.validate(p,C.defaults(p))
       local row={}; for _,s in ipairs(C.schema) do row[s.key]=t[s.key] end; out[p]=row
      end
      return J(out)""")
    desc['presetValues'] = json.loads(preset)
    return desc


def values_of(s, profile, base_value):
    """Values of one setting to run one at a time; the value already in the base run is left out (covered by it)."""
    if s['kind'] == 'number':
        vals = [s['min'], s['max'], s['defaults'][profile]]
    elif s['kind'] == 'enum':
        vals = list(s['choices'])
    else:
        vals = [True, False]
    out = []
    for v in vals:
        same = v == base_value and type(v) == type(base_value) or (isinstance(v, (int, float)) and not isinstance(v, bool) and isinstance(base_value, (int, float)) and not isinstance(base_value, bool) and abs(v - base_value) < 1e-9)
        if not same and v not in out:
            out.append(v)
    return out


def fmt(v):
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, float):
        return ('%.6g' % v)
    return str(v)


def cfg_base(**kw):
    c = dict(profile='J', cars=12, frames=1500, dt=0.05, base='allon', player='drive', scenario='std', classes=2, seed=205)
    c.update(CONV['rh'])
    c.update(kw)
    return c


def enumerate_configs(desc, args):
    quick = args.quick
    thorough = args.thorough
    # frames of the short runs (one setting at a time, tabs, globals): race / other profiles ; circuit of 800 m, one-lap race
    oat_c, oat_o = (400, 300) if quick else (1500, 900) if thorough else (900, 500)
    rnd = random.Random(args.seed)
    schema = [s for s in desc['schema'] if not s['pending']]
    sections = desc['sections']
    out = []

    def add(family, ident, **kw):
        c = cfg_base(**{k: v for k, v in kw.items() if v is not None})
        c['id'] = family + '/' + ident
        c['family'] = family
        c['seed'] = args.seed
        out.append(c)

    def race_kw(profile, frames):
        return dict(sc=True) if profile == 'C' and frames >= 1200 else {}

    # ---- base: profile x base x convention x grid size x player
    for profile in PROFILES:
        for base in (['allon'] if quick else ['allon', 'session']):
            for conv in (['rh', 'lh', 'rh-prov'] if quick else list(CONV)):
                for size in ([1, 3, 12, 60] if quick else SIZES):
                    players = ['drive'] if base == 'session' or (quick and size != 12) else ['drive', 'ai']
                    for player in players:
                        frames = SIZE_FRAMES[size] if not quick else min(600 if size < 60 else 300, SIZE_FRAMES[size])
                        add('base', '%s/%s/%s/n%d/%s' % (profile, base, conv, size, player), profile=profile, base=base, cars=size, player=player, frames=frames,
                            spawn='pits' if (size + len(conv)) % 2 == 0 and profile != 'C' else 'track', **CONV[conv])
        if not quick:
            for player in ('pits', 'ghost', 'erratic'):
                add('base', '%s/allon/rh/n12/%s' % (profile, player), profile=profile, cars=12, player=player, frames=1500)
    # ---- presets and bare defaults
    presets = {'J': ['Circuit', 'Nordschleife', 'Endurance'], 'P': ['Essais'], 'Q': ['Qualifications'], 'C': ['Course', 'Endurance'], 'H': []}
    for profile in PROFILES:
        for name in presets[profile] + ['defaults']:
            base = 'defaults' if name == 'defaults' else 'preset:' + name
            for conv in (['rh'] if quick else ['rh', 'lh']):
                for size in ([12] if quick else [3, 12, 30]):
                    extra = dict(track='ks_nordschleife', length=20832) if name == 'Nordschleife' and size == 30 else {}
                    add('preset', '%s/%s/%s/n%d' % (profile, name, conv, size), profile=profile, base=base, cars=size, frames=900 if quick else 1500 if size <= 12 else 900,
                        keepSessionPreset=False, **CONV[conv], **extra)
    # ---- rule sets
    for cat in desc['rules']:
        for profile in (['C'] if quick else desc['ruleProfiles']):
            for base in (['allon'] if quick else ['allon', 'session']):
                for size in ([12] if quick else [12, 30]):
                    add('rules', '%s/%s/%s/n%d' % (cat, profile, base, size), profile=profile, base=base, rules=cat, cars=size, frames=900 if quick else 2400 if size == 12 else 1200,
                        sc=profile == 'C', longStop=True, block=size == 12 and base == 'allon', keepSessionPreset=False)
    # ---- tabs: each one off alone, each one on alone
    for profile in (['C', 'J'] if quick else PROFILES):
        for sec in sections:
            add('sec', '%s/-%s' % (profile, sec), profile=profile, sections={sec: False}, cars=8, length=800, frames=oat_c if profile == 'C' else oat_o, raceLaps=1)
            if not quick:
                add('sec', '%s/+%s' % (profile, sec), profile=profile, base='session', sections={x: (x == sec or x == 'lights') for x in sections}, cars=8, length=800,
                    frames=oat_c if profile == 'C' else oat_o, raceLaps=1, keepSessionPreset=False)
    # ---- one setting at a time
    order = ['C', 'J', 'Q', 'P', 'H']
    for profile in PROFILES:
        frames = oat_c if profile == 'C' else oat_o
        add('oat', '%s/_base' % profile, profile=profile, cars=8, length=800, frames=frames, raceLaps=1)
        for s in schema:
            if s['hidden'][profile]:
                continue
            if quick and profile != next(p for p in order if not s['hidden'][p]):
                continue
            for v in values_of(s, profile, desc['presetValues'][profile][s['key']]):
                add('oat', '%s/%s=%s' % (profile, s['key'], fmt(v)), profile=profile, set={s['key']: v}, cars=8, length=800, frames=frames, raceLaps=1)
        for label, text in (('empty', ''), ('three', 'proto:1,gt3:2,cup:3'), ('one', 'gt3:1'), ('invalid', 'gt3:9;;x'), ('all4', 'proto:4,gt3:4,cup:4')):
            if not quick or profile == 'C':
                add('oat', '%s/classPatterns=%s' % (profile, label), profile=profile, set={'classPatterns': text, 'multiClass': True}, cars=8, classes=3, length=800, frames=frames, raceLaps=1)
    # ---- one global at a time
    strings = {'safetyCarModel': ['', 'gt3_evo', 'ferrari_458_s3'], 'flashField': None, 'loadedPreset': ['custom:x'], 'builtinMarks': ['J=Perso,C=Endurance'], 'floodBackup': ['x']}
    for g in desc['globals']:
        key = g['key']
        if key in ('schemaVersion', 'offsetSign', 'sideSign', 'dataRevision'):
            continue  # lateral convention: its own dimension ; versions: migration code, outside this bench
        if g['kind'] == 'enum':
            vals = [v for v in g['choices'] if v != g['default']]
        elif g['kind'] == 'boolean':
            vals = [not g['default']]
        elif g['kind'] == 'number':
            vals = [v for v in (g.get('min'), g.get('max')) if v is not None and v != g['default']]
        else:
            vals = strings.get(key) or []
        for profile in (['C'] if quick else PROFILES if g['runtime'] or key in ('enabled', 'levelMode', 'autoProfile', 'trackLights', 'presetBySession', 'safetyCarModel') else ['C', 'J']):
            if quick and not g['runtime'] and key not in ('enabled', 'autoProfile'):
                continue
            for v in vals:
                extra = dict(manual=profile) if key == 'manualProfile' else {}
                add('goat', '%s/%s=%s' % (profile, key, fmt(v) or 'empty'), profile=profile, gset={key: v}, cars=8, length=800, sc=key == 'safetyCarModel',
                    frames=oat_c if profile == 'C' else oat_o, raceLaps=1, draw=10 if key.startswith(('overlay', 'panel', 'window', 'language')) else 0, **extra)
    # ---- pairwise rows: every setting at an extreme or default value at once
    cover = {}
    rows = args.pair_rows if args.pair_rows is not None else (6 if quick else 40 if thorough else 24)
    for profile in PROFILES:
        factors = []
        for s in schema:
            if s['hidden'][profile]:
                continue
            if s['kind'] == 'number':
                levels = sorted({s['min'], s['max'], s['defaults'][profile]})
            elif s['kind'] == 'enum':
                levels = list(s['choices'])
            else:
                levels = [True, False]
            factors.append(('set', s['key'], levels))
        for g in desc['globals']:
            if g['runtime'] and g['key'] not in ('seed', 'debugLog'):
                if g['kind'] == 'enum':
                    factors.append(('gset', g['key'], list(g['choices'])))
                elif g['kind'] == 'boolean':
                    factors.append(('gset', g['key'], [True, False]))
                elif g.get('min') is not None:
                    factors.append(('gset', g['key'], sorted({g['min'], g['max'], g['default']})))
        total_pairs = 0
        nf = len(factors)
        for i in range(nf):
            for j in range(i + 1, nf):
                total_pairs += len(factors[i][2]) * len(factors[j][2])
        covered = set()
        chosen = []
        for r in range(rows):
            best, best_gain = None, -1
            step = max(1, nf // 60)
            for _ in range(1 if quick or r == 0 else 4):
                cand = [rnd.randrange(len(f[2])) for f in factors]
                gain = 0
                if not quick and r > 0:  # gain estimated on a regular sample of the pairs of settings
                    for i in range(0, nf, step):
                        ci = cand[i]
                        for j in range(i + 1, nf, step):
                            if (i, j, ci, cand[j]) not in covered:
                                gain += 1
                if gain > best_gain:
                    best, best_gain = cand, gain
            chosen.append(best)
            for i in range(nf):
                bi = best[i]
                for j in range(i + 1, nf):
                    covered.add((i, j, bi, best[j]))
            setv = {f[1]: f[2][best[k]] for k, f in enumerate(factors) if f[0] == 'set'}
            gsetv = {f[1]: f[2][best[k]] for k, f in enumerate(factors) if f[0] == 'gset'}
            conv = ['rh', 'lh', 'rh-prov'][r % 3]
            add('pair', '%s/%02d' % (profile, r), profile=profile, set=setv, gset=gsetv, cars=12, frames=900 if quick else 1800 if thorough else 1500, sc=profile == 'C' and r % 2 == 0, rain=r % 4 == 1, block=r % 5 == 2,
                classes=1 + r % 3, spawn='pits' if r % 2 == 1 and profile != 'C' else 'track', longStop=r % 3 == 0, **CONV[conv])
        cover[profile] = dict(factors=nf, rows=rows, pairs=total_pairs, covered=len(covered), percent=round(100.0 * len(covered) / max(1, total_pairs), 2))
    # ---- random combinations
    count = args.rand if args.rand is not None else (30 if quick else 400 if thorough else 200)
    gkeys = [g for g in desc['globals'] if g['key'] not in ('schemaVersion', 'offsetSign', 'sideSign', 'dataRevision', 'manualProfile', 'autoProfile') and (g['kind'] in ('enum', 'boolean') or g.get('min') is not None)]
    for r in range(count):
        profile = rnd.choice(['J', 'P', 'Q', 'C', 'C', 'J', 'H'] if r % 9 else ['H'])
        visible = [s for s in schema if not s['hidden'][profile]]
        setv = {}
        for s in rnd.sample(visible, rnd.randint(2, 8)):
            if s['kind'] == 'number':
                roll = rnd.random()
                v = s['min'] if roll < 0.2 else s['max'] if roll < 0.4 else s['min'] + (s['max'] - s['min']) * rnd.random()
                setv[s['key']] = float(round(v)) if s['integer'] else float('%.4g' % v)
            elif s['kind'] == 'enum':
                setv[s['key']] = rnd.choice(s['choices'])
            else:
                setv[s['key']] = rnd.random() < 0.5
        gsetv = {}
        for g in rnd.sample(gkeys, rnd.randint(0, 3)):
            if g['kind'] == 'enum':
                gsetv[g['key']] = rnd.choice(g['choices'])
            elif g['kind'] == 'boolean':
                gsetv[g['key']] = rnd.random() < 0.5
            else:
                gsetv[g['key']] = float('%.4g' % (g['min'] + (g['max'] - g['min']) * rnd.random()))
        if 'seed' in gsetv:
            gsetv['seed'] = int(gsetv['seed'])
        secs = {x: rnd.random() < 0.8 for x in sections}
        size = rnd.choice([1, 2, 3, 12, 12, 12, 30, 30, 60])
        conv = rnd.choice(list(CONV) + ['rh', 'lh'])
        scenario = rnd.choice(['std', 'std', 'std', 'weekend', 'restart', 'chaos', 'quiet'])
        dt_mode = rnd.choice(['fixed', 'fixed', 'fixed', 'jitter', 'spikes'])
        dt = rnd.choice([0.05, 0.05, 1 / 30, 1 / 60, 1 / 144]) if dt_mode == 'fixed' else 0.04
        frames = int({1: 900, 2: 1200, 3: 1200, 12: 1800, 30: 1000, 60: 500}[size] * (0.05 / dt if dt < 0.05 else 1) ** 0.5)
        kw = dict(profile=profile, set=setv, gset=gsetv, sections=secs, cars=size, frames=frames, dt=dt, dtMode=dt_mode, scenario=scenario,
                  player=rnd.choice(['drive', 'drive', 'drive', 'ai', 'pits', 'erratic', 'ghost']), rain=rnd.random() < 0.3, wetStart=rnd.random() < 0.1,
                  timed=rnd.random() < 0.3, extraLap=rnd.random() < 0.5, classes=rnd.randint(1, 3), onemake=rnd.random() < 0.1, sc=rnd.random() < 0.4,
                  spawn=rnd.choice(['pits', 'track']), draw=rnd.choice([0, 0, 0, 7]), flip=rnd.choice([None, None, None, 'sections', 'disable', 'profile', 'reload']), longStop=rnd.random() < 0.4, endSession=rnd.random() < 0.3, block=rnd.random() < 0.25,
                  base=rnd.choice(['allon', 'allon', 'session']))
        if scenario == 'weekend':
            kw['profile'] = 'P'
            kw['profiles'] = ['P', 'Q', 'C']
            kw['frames'] = max(kw['frames'], 2400 if size <= 12 else 900)
            kw['set'] = {k: v for k, v in setv.items() if not any(s['key'] == k and (s['hidden']['P'] or s['hidden']['Q'] or s['hidden']['C']) for s in schema)}
        if rnd.random() < 0.08:
            kw['manual'] = rnd.choice(PROFILES)
        if rnd.random() < 0.06:
            kw.update(track='ks_nordschleife', length=20832)
        kw.update(CONV[conv])
        if rnd.random() < 0.05:
            kw.update(conv=dict(offset=-1, side=-1), world='lh')  # stored convention wrong for this world
        add('rand', '%03d' % r, **kw)
    # ---- scenario variants
    scen_profiles = ['C', 'J'] if quick else PROFILES
    for conv in (['rh'] if quick else ['rh', 'lh']):
        add('scen', 'weekend/%s' % conv, profile='P', profiles=['P', 'Q', 'C'], scenario='weekend', frames=1500 if quick else 4200, spawn='pits', sc=True, **CONV[conv])
        add('scen', 'weekend-session/%s' % conv, profile='P', profiles=['P', 'Q', 'C'], base='session', scenario='weekend', frames=1500 if quick else 4200, spawn='pits', **CONV[conv])
        for profile in scen_profiles:
            f = 900 if quick else 1800
            add('scen', 'restart/%s/%s' % (profile, conv), profile=profile, scenario='restart', frames=f, **CONV[conv])
            add('scen', 'chaos/%s/%s' % (profile, conv), profile=profile, scenario='chaos', frames=f, **CONV[conv])
            add('scen', 'quiet/%s/%s' % (profile, conv), profile=profile, scenario='quiet', frames=f, **CONV[conv])
            add('scen', 'spikes/%s/%s' % (profile, conv), profile=profile, dtMode='spikes', dt=0.04, frames=f, **CONV[conv])
            if conv == 'rh':
                add('scen', 'jitter/%s' % profile, profile=profile, dtMode='jitter', dt=0.03, frames=f)
                add('scen', 'fps144/%s' % profile, profile=profile, dt=1 / 144, frames=2 * f)
                add('scen', 'fps60/%s' % profile, profile=profile, dt=1 / 60, frames=2 * f)
                add('scen', 'fps8/%s' % profile, profile=profile, dt=0.125, frames=f // 2)
                add('scen', 'rain/%s' % profile, profile=profile, rain=True, frames=f, longStop=True)
                add('scen', 'blocked/%s' % profile, profile=profile, block=True, longStop=True, sc=profile == 'C', frames=f if quick else 3000)
                add('scen', 'wet/%s' % profile, profile=profile, wetStart=True, frames=f)
                add('scen', 'draw/%s' % profile, profile=profile, draw=5, frames=f // 2)
                add('scen', 'erratic/%s' % profile, profile=profile, player='erratic', frames=f)
                add('scen', 'pits-spawn/%s' % profile, profile=profile, spawn='pits', frames=f, endSession=True)
                add('scen', 'three-classes/%s' % profile, profile=profile, classes=3, set={'multiClass': True, 'classPatterns': 'proto:1,gt3:2,cup:3'}, frames=f)
                add('scen', 'onemake/%s' % profile, profile=profile, onemake=True, classes=1, frames=f)
                add('scen', 'disabled/%s' % profile, profile=profile, gset={'enabled': False}, frames=f // 2)
                add('scen', 'manual-J/%s' % profile, profile=profile, manual='J', frames=f // 2)
                add('scen', 'manual-C/%s' % profile, profile=profile, manual='C', frames=f // 2)
                for flip in ('sections', 'disable', 'profile', 'reload'):
                    add('scen', 'flip-%s/%s' % (flip, profile), profile=profile, flip=flip, frames=f, sc=profile == 'C', longStop=flip == 'reload')
    if not quick:
        add('scen', 'timed/C', profile='C', timed=True, frames=2400, sc=True)
        add('scen', 'timed-extra/C', profile='C', timed=True, extraLap=True, frames=2400)
        add('scen', 'onemake-sc/C', profile='C', onemake=True, classes=1, sc=True, playerModel='ferrari_458_s3', frames=1800, longStop=True)
        add('scen', 'sc-longstop/C', profile='C', sc=True, longStop=True, frames=3000)
        for cat in desc['rules']:
            add('scen', 'sc-longstop-%s/C' % cat, profile='C', rules=cat, sc=True, longStop=True, frames=3000, keepSessionPreset=False)
            add('scen', 'restart-%s/C' % cat, profile='C', rules=cat, sc=True, scenario='restart', frames=2400, keepSessionPreset=False)
            add('scen', 'blocked-%s/C' % cat, profile='C', rules=cat, sc=True, block=True, longStop=True, frames=3600, cars=30, keepSessionPreset=False)
        add('scen', 'nordschleife/J', profile='J', base='session', track='ks_nordschleife', length=20832, cars=30, frames=1200)
        add('scen', 'nordschleife-60/J', profile='J', base='session', track='ks_nordschleife', length=20832, cars=60, frames=600, spawn='pits')
        add('scen', 'short-track-60/C', profile='C', length=1200, cars=60, frames=500)
        add('scen', 'draw-60/C', profile='C', cars=60, frames=300, draw=5)
    # ---- long runs (state growth)
    for profile in ([] if quick else PROFILES):
        add('long', profile, profile=profile, frames=24000, period=120, samples=[0.25, 0.5, 0.75, 1], sc=profile == 'C', raceLaps=40, floodOne=1200)
    return out, cover


# ---------------------------------------------------------------- judgement
def growth(res, strict):
    """Entries reachable from the engine and the applier still growing between the samples."""
    sizes = res.get('sizes') or []
    if len(sizes) < 3:
        return None
    a, b, c = sizes[-3], sizes[-2], sizes[-1]
    d1, d2 = b['total'] - a['total'], c['total'] - b['total']
    limit = max(600, 0.004 * b['total']) if strict else max(20000, 0.25 * b['total'])
    if d2 > limit and d1 > limit * 0.5:
        by = []
        for key, n in (c.get('by') or {}).items() if isinstance(c.get('by'), dict) else []:
            before = (a.get('by') or {}).get(key, 0) if isinstance(a.get('by'), dict) else 0
            if n - before > 0.1 * (c['total'] - a['total']):
                by.append('%s +%d' % (key, n - before))
        return 'entries %d -> %d -> %d (frames %d, %d, %d); biggest: %s' % (a['total'], b['total'], c['total'], a['f'], b['f'], c['f'], ', '.join(sorted(by)) or '?')
    return None


def signature(f):
    return f['k'] + ' | ' + f['field']


def judge(cfg, res):
    msg = growth(res, cfg.get('family') == 'long')
    if msg:
        res.setdefault('fails', []).append({'k': 'growth', 'field': 'state size', 'm': msg, 'f': -1, 't': -1, 'car': -1, 'v': '', 'soft': False, 'n': 1})
        res['counts']['growth'] = 1
        res['ok'] = False
    return res


def overrides(cfg):
    items = [('set', k, v) for k, v in (cfg.get('set') or {}).items()]
    items += [('gset', k, v) for k, v in (cfg.get('gset') or {}).items()]
    items += [('sections', k, v) for k, v in (cfg.get('sections') or {}).items() if v is False]
    return items


def with_items(cfg, items):
    c = {k: v for k, v in cfg.items() if k not in ('set', 'gset', 'sections')}
    keep_sections = {k: v for k, v in (cfg.get('sections') or {}).items() if v is not False}
    for scope, k, v in items:
        if scope == 'sections':
            keep_sections[k] = v
        else:
            c.setdefault(scope, {})[k] = v
    if keep_sections or cfg.get('sections'):
        # tabs that the failing configuration had on stay on ; the others come back on unless listed off
        c['sections'] = {k: (False if ('sections', k, False) in items else True) for k in (cfg.get('sections') or {})}
    return c


def minimize(root, cfg, sig, jobs, budget=70):
    """ddmin on the overrides (settings, globals, tabs off), then simpler scenario dimensions."""
    def fails(results):
        return [any(signature(f) == sig for f in (r.get('fails') or [])) for r in results]

    used = 0
    items = overrides(cfg)
    current = dict(cfg)
    # the empty set first: a failure of the base configuration
    r = fails(run_all(root, [with_items(cfg, [])], 1))
    used += 1
    if r[0]:
        items = []
    else:
        n = 2
        while len(items) >= 2 and used < budget:
            size = max(1, len(items) // n)
            chunks = [items[i:i + size] for i in range(0, len(items), size)]
            cands = chunks + [[x for x in items if x not in ch] for ch in chunks] if len(chunks) > 2 else chunks
            res = fails(run_all(root, [with_items(cfg, c) for c in cands], jobs))
            used += len(cands)
            hit = next((c for c, ok in zip(cands, res) if ok), None)
            if hit is not None:
                items = hit
                n = max(2, n - 1) if len(hit) < size * 2 else 2
            elif n >= len(items):
                break
            else:
                n = min(len(items), n * 2)
    current = with_items(cfg, items)
    # simpler dimensions, kept when the failure stays
    steps = [('scenario', 'std'), ('dtMode', 'fixed'), ('player', 'drive'), ('draw', 0), ('manual', None), ('rain', False), ('wetStart', False), ('timed', False),
             ('onemake', False), ('sc', False), ('longStop', False), ('block', False), ('flip', None), ('cars', 12), ('cars', 3), ('cars', 2)]
    cands = []
    for key, value in steps:
        if current.get(key) not in (value, None) and not (key == 'cars' and current.get('cars', 12) <= value):
            c = dict(current)
            if value is None:
                c.pop(key, None)
            else:
                c[key] = value
            if key == 'scenario':
                c.pop('profiles', None)
            cands.append((key, value, c))
    if cands and used < budget + 20:
        res = fails(run_all(root, [c for _, _, c in cands], jobs))
        for (key, value, _), ok in zip(cands, res):
            if ok and key != 'cars':
                if value is None:
                    current.pop(key, None)
                else:
                    current[key] = value
                if key == 'scenario':
                    current.pop('profiles', None)
        smaller = [value for (key, value, _), ok in zip(cands, res) if ok and key == 'cars']
        if smaller:
            current['cars'] = min(smaller)
        final = run_all(root, [current], 1)[0]
        if not fails([final])[0]:
            current = with_items(cfg, items)  # the reductions do not combine: keep the reduced settings only
    current['id'] = cfg['id'] + '#min'
    return current


def short_cfg(cfg):
    keys = ['profile', 'base', 'rules', 'cars', 'player', 'world', 'conv', 'scenario', 'frames', 'dt', 'dtMode', 'set', 'gset', 'sections', 'sc', 'rain', 'wetStart', 'timed', 'manual',
            'classes', 'onemake', 'spawn', 'length', 'track', 'longStop', 'block', 'flip', 'draw', 'profiles', 'endSession', 'period', 'raceLaps', 'extraLap', 'playerModel', 'keepSessionPreset', 'samples', 'floodOne', 'seed']
    c = {}
    for k in keys:
        if k in cfg and cfg[k] not in (None, False, 0, {}, []):
            v = cfg[k]
            if k == 'sections':
                v = {s: on for s, on in v.items() if not on} or None
                if v is None:
                    continue
            c[k] = v
    return json.dumps(c, ensure_ascii=True, sort_keys=True)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--quick', action='store_true')
    ap.add_argument('--thorough', action='store_true', help='longer short runs, more rows and combinations (about twice the default run)')
    ap.add_argument('--seed', type=int, default=205)
    ap.add_argument('--jobs', type=int, default=min(8, max(1, (os.cpu_count() or 2) - 2)))
    ap.add_argument('--family', default='')
    ap.add_argument('--filter', default='', help='only the configurations whose id contains this text')
    ap.add_argument('--ids', default='', help='file with one configuration id per line: only these')
    ap.add_argument('--list', action='store_true')
    ap.add_argument('--rerun', default='')
    ap.add_argument('--no-minimize', action='store_true')
    ap.add_argument('--pair-rows', type=int, default=None)
    ap.add_argument('--rand', type=int, default=None)
    ap.add_argument('--out', default=str(HERE / 'matrix205-out'))
    ap.add_argument('--root', default=str(ROOT))
    args = ap.parse_args()
    root = Path(args.root).resolve()
    started = time.time()
    desc = describe(root)
    configs, cover = enumerate_configs(desc, args)
    if args.family:
        wanted = set(args.family.split(','))
        configs = [c for c in configs if c['family'] in wanted]
    if args.filter:
        configs = [c for c in configs if args.filter in c['id']]
    if args.ids:
        listed = set(x.strip() for x in Path(args.ids).read_text(encoding='utf-8').splitlines() if x.strip())
        configs = [c for c in configs if c['id'] in listed]
    if args.list:
        for c in configs:
            print(c['id'])
        print(len(configs), 'configurations')
        return 0
    if args.rerun:
        found = [c for c in configs if c['id'] == args.rerun]
        if not found:
            print('unknown configuration id (same --seed and --quick as the run that named it?):', args.rerun)
            return 2
        source = (root / 'AdvancedIA.lua').read_text(encoding='utf-8')
        res = judge(found[0], run_one(root, source, found[0]))
        print(short_cfg(found[0]))
        print(json.dumps(res, indent=1, ensure_ascii=True))
        return 0 if res['ok'] else 1
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    lines = []

    def say(text=''):
        print(text, flush=True)
        lines.append(text)

    say('AdvancedIA %s - configuration matrix, %s run, seed %d, %d processes, %d configurations' % (desc['release'], 'quick' if args.quick else 'thorough' if args.thorough else 'default', args.seed, args.jobs, len(configs)))
    results = run_all(root, configs, args.jobs, progress=lambda d, n: print('  ... %d / %d (%.0f s)' % (d, n, time.time() - started), flush=True))
    results = [judge(c, r) for c, r in zip(configs, results)]
    wall = time.time() - started
    # ---- families
    fams = {}
    for c, r in zip(configs, results):
        f = fams.setdefault(c['family'], dict(n=0, failed=0, frames=0, cpu=0.0, sim=0))
        f['n'] += 1
        f['failed'] += 0 if r['ok'] else 1
        f['frames'] += (r.get('stats') or {}).get('frames', 0) if isinstance(r.get('stats'), dict) else 0
        f['sim'] += (r.get('stats') or {}).get('simSeconds', 0) if isinstance(r.get('stats'), dict) else 0
        f['cpu'] += r.get('wall', 0)
    say()
    say('family      configurations   failing      frames   simulated h   cpu s')
    for name, f in fams.items():
        say('%-10s %15d %9d %11d %13.1f %7.0f' % (name, f['n'], f['failed'], f['frames'], f['sim'] / 3600.0, f['cpu']))
    tot = dict(n=len(configs), failed=sum(1 for r in results if not r['ok']), frames=sum(f['frames'] for f in fams.values()), sim=sum(f['sim'] for f in fams.values()), cpu=sum(f['cpu'] for f in fams.values()))
    say('%-10s %15d %9d %11d %13.1f %7.0f   (wall %.0f s)' % ('total', tot['n'], tot['failed'], tot['frames'], tot['sim'] / 3600.0, tot['cpu'], wall))
    if 'pair' in fams:
        say()
        say('pairs of setting values covered by the rows of the "pair" family (every setting at minimum / default / maximum, every enum value, both booleans):')
        for p, cv in cover.items():
            say('  profile %s: %d settings, %d rows, %d of %d pairs of values = %.2f %%' % (p, cv['factors'], cv['rows'], cv['covered'], cv['pairs'], cv['percent']))
    # ---- signatures
    sigs = {}
    for c, r in zip(configs, results):
        for f in r.get('fails') or []:
            s = sigs.setdefault(signature(f), dict(soft=f.get('soft', False), configs=[], n=0, example=None, families=set()))
            s['configs'].append(c['id'])
            s['families'].add(c['family'])
            s['n'] += f.get('n', 1)
            cost = (len(overrides(c)), c.get('cars', 12) * c.get('frames', 1))
            if s['example'] is None or cost < s['example'][0]:
                s['example'] = (cost, c, f)
    hard = {k: v for k, v in sigs.items() if not v['soft']}
    soft = {k: v for k, v in sigs.items() if v['soft']}
    minimal = {}
    if hard and not args.no_minimize:
        say()
        say('reducing the failing configurations (ddmin on the overrides, then simpler dimensions)...')
        for key, s in sorted(hard.items()):
            _, c, f = s['example']
            if f['k'] in HARD_EXCLUDE or f['k'] in ('hang', 'crash'):
                continue
            if len(overrides(c)) <= 1 and c.get('scenario', 'std') == 'std' and c['family'] in ('oat', 'goat', 'sec', 'base', 'preset'):
                base_fail = run_all(root, [with_items(c, [])], 1)[0]
                minimal[key] = (with_items(c, []) if any(signature(x) == key for x in base_fail.get('fails') or []) else c)
                continue
            try:
                minimal[key] = minimize(root, c, key, args.jobs)
            except Exception as exc:
                say('  reduction failed for %s: %s' % (key, exc))
    for title, group in (('HARD INVARIANT FAILURES', hard), ('SOFT observations (not counted as failures)', soft)):
        say()
        say('%s: %d signature(s)' % (title, len(group)))
        for key, s in sorted(group.items(), key=lambda kv: -len(kv[1]['configs'])):
            _, c, f = s['example']
            say('- %s' % key)
            say('    %d configuration(s), %d occurrence(s), families: %s' % (len(set(s['configs'])), s['n'], ', '.join(sorted(s['families']))))
            say('    first seen: %s  frame %s  t=%s s  car %s  value %s' % (c['id'], f.get('f'), f.get('t'), f.get('car'), f.get('v')))
            if f.get('m'):
                say('    %s' % str(f['m'])[:700].replace('\n', ' | '))
            m = minimal.get(key)
            if m is not None:
                say('    minimal reproduction: %s' % short_cfg(m))
            else:
                say('    configuration: %s' % short_cfg(c))
            others = sorted(set(s['configs']))[:8]
            say('    in: %s%s' % (', '.join(others), ' ...' if len(set(s['configs'])) > 8 else ''))
    # ---- journal volume
    rates = sorted(((r.get('log') or {}).get('perMinute', 0), c['id']) for c, r in zip(configs, results) if isinstance(r.get('log'), dict))
    if rates:
        say()
        say('journal: lines per simulated minute, median %d, 95 %% %d, highest %d (%s)' % (rates[len(rates) // 2][0], rates[int(len(rates) * 0.95)][0], rates[-1][0], rates[-1][1]))
    seen = dict(neutral=0, red=0, yellow=0, sc=0, active=0)
    for r in results:
        st = r.get('stats') if isinstance(r.get('stats'), dict) else {}
        for k in ('neutral', 'red', 'yellow', 'sc'):
            seen[k] += 1 if st.get(k) else 0
        seen['active'] += 1 if st.get('activeFrames', 0) > 0 else 0
    say('situations reached: commands active in %d configurations, yellow zone in %d, neutralisation in %d (safety car in %d), red flag in %d' % (seen['active'], seen['yellow'], seen['neutral'], seen['sc'], seen['red']))
    say()
    say('RESULT: %d configuration(s) run, %d with a hard invariant failure, %d distinct hard signature(s), %d soft signature(s)' % (len(configs), tot['failed'], len(hard), len(soft)))
    compact = []
    for c, r in zip(configs, results):
        compact.append(dict(id=c['id'], family=c['family'], cfg=json.loads(short_cfg(c)), ok=r['ok'], counts=r.get('counts'), soft=r.get('soft'), fails=r.get('fails'), stats=r.get('stats'),
                            sizes=[dict(f=s['f'], total=s['total'], mem=s['mem']) for s in (r.get('sizes') or [])], log={k: v for k, v in (r.get('log') or {}).items() if k != 'top'} if isinstance(r.get('log'), dict) else {},
                            changedBy=r.get('changedBy'), wall=r.get('wall')))
    (out_dir / 'results.json').write_text(json.dumps(dict(release=desc['release'], seed=args.seed, quick=args.quick, families=fams, pairCoverage=cover, invariants=desc['invariants'],
                                                          minimal={k: json.loads(short_cfg(v)) for k, v in minimal.items()}, results=compact), ensure_ascii=True, indent=1), encoding='utf-8')
    (out_dir / 'summary.txt').write_text('\n'.join(lines) + '\n', encoding='utf-8')
    return 1 if hard else 0


if __name__ == '__main__':
    sys.exit(main())
