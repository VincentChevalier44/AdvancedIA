"""Lifecycle, sequence and long-run bench (review 2.0.5 round 2, reviewer I). Launcher of tests/life205.lua.

The whole app (AdvancedIA.lua) runs against the fake game of tests/host.lua on the toy circuit of tests/matrix205.lua,
with the per-frame invariants of that bench, driven by a scripted scenario (tests/life205_scen.lua).

Families:
  awk    session sequences: first session, an awkward moment (formation lap, lights, safety car, red flag, tow, pit
         stop, overtake, yellow, lateral measure, countdown, finished), then restart / next session / back to practice,
         with the session callback called after, never, early or late. Each run has a BASELINE run (same times, no
         awkward event); every scalar of the engine, the applier and the fake game is compared after the change.
  week   whole week-ends chaining the changes
  life   app off / panic / reload (with release, without, fresh game) / long pause / replay / online / menu / fewer
         cars / more cars / teleport / disconnected cars / player handing his car to the AI / track changed
  time   long runs (endurance), heap and table sizes sampled
  wrap   same run with K.timeWrap small and with no re-base: journal lines and final state compared
  dt     frame-time extremes
  store  stored settings empty, truncated, old / newer dataRevision, wrong types, out of range, huge ; corrupt files
Usage: python life205.py --family awk --jobs 6 --out <dir> ; --rerun <id> ; --list ; --only <substring>
"""
import argparse
import concurrent.futures as cf
import json
import re
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
sys.path.insert(0, str(HERE))
import matrix205 as MX  # noqa: E402  (Lua literal writer, runtime)

CONV = MX.CONV


def run_one(args):
    root, cfg = args
    started = time.perf_counter()
    try:
        source = (Path(root) / 'AdvancedIA.lua').read_text(encoding='utf-8')
        rt = MX.new_runtime(root)
        fn = rt.execute("local M=require('tests/life205'); return function(source,cfg) return M.run(source,assert(loadstring('return '..cfg))()) end")
        res = json.loads(fn(source, MX.lua({k: v for k, v in cfg.items() if k not in ('family', 'pair')})))
    except Exception as exc:  # the bench itself failed
        res = {'id': cfg['id'], 'ok': False, 'counts': {'bench_exception': 1}, 'soft': {}, 'sizes': [], 'stats': {}, 'log': {}, 'dumps': {}, 'marks': {}, 'notes': {},
               'fails': [{'k': 'bench_exception', 'field': type(exc).__name__, 'm': str(exc)[:1500], 'f': -1, 't': -1, 'car': -1, 'v': '', 'soft': False, 'n': 1}]}
    for key in ('counts', 'soft', 'dumps', 'marks', 'notes'):
        if not isinstance(res.get(key), dict):
            res[key] = {}
    res['wall'] = round(time.perf_counter() - started, 2)
    res['cfg'] = cfg
    return res


def base(**kw):
    c = dict(profile='C', cars=10, frames=40000, dt=1 / 30, base='allon', player='drive', scenario='std', classes=2, seed=205,
             profiles=['J', 'P', 'Q', 'C'], sc=True, keepSessionPreset=False)
    c.update(CONV['rh'])
    c.update(kw)
    return c


FIRSTS = {
    # first session -> order of race.ini, targets (name -> index)
    'C': (['C', 'P', 'Q', 'C'], {'restart': 1, 'practice': 2, 'quali': 3, 'race2': 4}),
    'P': (['P', 'Q', 'C'], {'restart': 1, 'quali': 2, 'race': 3}),
    'Q': (['Q', 'C', 'P'], {'restart': 1, 'race': 2, 'practice': 3}),
    'J': (['J', 'C'], {'restart': 1, 'race': 2}),
}
MOMENT_KW = {
    'formation': dict(set={'raceStart': 'formation'}, gridTime=5),
    'lights': dict(set={'raceStart': 'formation'}, gridTime=5),
    'gridPhase': dict(set={'raceStart': 'formation'}, gridTime=5),
    'rolling': dict(set={'raceStart': 'rolling'}, gridTime=5),
    'countdown': dict(gridTime=30, armAt=3),
    'calib': dict(conv=dict(offset=-1, side=-1, provisional=True), world='rh'),
    'finished': dict(raceLaps=2),
    'sc': dict(set={'neutralization': 'sc', 'majorIncidentTime': 5}),
    'neutral': dict(set={'neutralization': 'fcy', 'majorIncidentTime': 5}),
    'red': dict(set={'redFlagCars': 2, 'redRestart': 'standing'}),
}
RACE_MOMENTS = ['quiet', 'countdown', 'formation', 'lights', 'sc', 'red', 'yellow', 'tow', 'pit', 'overtake', 'offsets', 'calib', 'finished']
OTHER_MOMENTS = ['quiet', 'yellow', 'tow', 'pit', 'overtake', 'offsets', 'calib']


def enumerate_configs(args):
    out = []

    def add(family, ident, **kw):
        c = base(**kw)
        c['id'] = family + '/' + ident
        c['family'] = family
        out.append(c)

    # ---- awk
    cbs = ['after', 'none', 'early', 'late'] if not args.quick else ['after']
    for first, (order, targets) in FIRSTS.items():
        moments = RACE_MOMENTS if first == 'C' else OTHER_MOMENTS
        for moment in moments:
            for tname, tindex in targets.items():
                for cb in cbs:
                    if cb != 'after' and (args.quick or tname not in ('restart', 'practice', 'quali', 'race')):
                        continue
                    kw = dict(MOMENT_KW.get(moment if moment != 'lights' else 'lights', {}))
                    add('awk', '%s/%s/%s/%s' % (first, moment, tname, cb), script='awk', profile=first, sessions=order, moment=moment, target=tindex, cb=cb,
                        spawn='track', **kw)
    # ---- week-ends
    for conv in ('rh', 'lh'):
        for cb in ('after', 'none'):
            add('week', 'full/%s/%s' % (conv, cb), script='weekend', profile='P', sessions=['P', 'Q', 'C'], cb=cb, frames=60000, **CONV[conv])
            add('week', 'formation/%s/%s' % (conv, cb), script='weekend', profile='P', sessions=['P', 'Q', 'C'], cb=cb, frames=60000, set={'raceStart': 'formation'},
                plan=[['pit', 2], ['yellow', 3], ['formation', 3], ['lights', 3], ['sc', 3], ['red', 1], ['tow', 2], ['overtake', 3], ['gridPhase', 3], ['red', 3], ['finished', 1]], **CONV[conv])
            add('week', 'rolling/%s/%s' % (conv, cb), script='weekend', profile='P', sessions=['P', 'Q', 'C'], cb=cb, frames=60000, set={'raceStart': 'rolling'},
                plan=[['quiet', 3], ['formation', 3], ['formation', 1], ['quiet', 3], ['sc', 3], ['quiet', 2], ['quiet', 3], ['red', 3], ['finished', 3]], **CONV[conv])
    # ---- lifecycle
    actions = ['appoff', 'panic', 'reload', 'reload-hard', 'reload-same', 'newgame', 'newgame-hard', 'reload-twice', 'reload-hard-twice', 'pause', 'replay', 'pause-replay',
               'online', 'menu', 'fewer', 'fewer-stay', 'one', 'teleport', 'teleport-pit', 'disconnect', 'swap', 'track', 'track-live', 'length',
               'newgame-fewer', 'newgame-one', 'newgame-hard-fewer']
    for first in (['C', 'P'] if args.quick else ['C', 'P', 'Q', 'J']):
        order = FIRSTS[first][0]
        moments = (['quiet', 'sc', 'red', 'pit', 'offsets', 'formation'] if first == 'C' else ['quiet', 'pit', 'offsets', 'calib', 'tow'])
        if not args.quick and first == 'C':
            moments += ['lights', 'tow', 'calib', 'countdown', 'finished', 'yellow']
        for moment in moments:
            for action in actions:
                kw = dict(MOMENT_KW.get(moment, {}))
                if action == 'pause':
                    kw['long'] = 600 if moment == 'quiet' else 60
                add('life', '%s/%s/%s' % (first, moment, action), script='life', profile=first, sessions=order, moment=moment, action=action, frames=60000, **kw)
    # ---- frame time
    for first in ('C', 'P'):
        for mode in ('zeros', 'tiny', 'alltiny', 'cap', 'overcap', 'alt', 'alt2', 'neg', 'nan', 'huge', 'ramp', 'fps1000', 'fps4', 'fps500'):
            total = 4 if mode == 'alltiny' else 60 if mode in ('fps1000', 'fps500') else 400
            add('dt', '%s/%s' % (first, mode), script='dt', profile=first, sessions=FIRSTS[first][0], mode=mode, total=total, frames=200000, floodOne=2000)
    # ---- long runs
    hours = args.hours
    for first, cars, dt in (('C', 12, 0.05), ('P', 12, 0.05), ('J', 20, 0.05), ('C', 30, 0.1)):
        add('time', 'endurance/%s/n%d' % (first, cars), script='long', profile=first, sessions=[first], cars=cars, dt=dt, total=hours * 3600, frames=int(hours * 3600 / dt) + 100,
            timed=True, sampleEvery=600, pauses=True, replays=True, floodOne=1e9, floodAll=1e9, keepLines=200, sessionSpan=hours * 3600 + 600, sessionLeft=hours * 3600 + 600, sizeMin=25)
    add('time', 'day/J/n4', script='long', profile='J', sessions=['J'], cars=4, dt=0.25, total=87600, frames=int(87600 / 0.25) + 100, eventPeriod=1800,
        sampleEvery=7200, floodOne=1e9, floodAll=1e9, keepLines=200, sessionSpan=1e7, sessionLeft=1e7, sizeMin=25)
    add('time', 'day/C/n6', script='long', profile='C', sessions=['C'], cars=6, dt=0.25, total=87600, frames=int(87600 / 0.25) + 100, eventPeriod=1800, timed=True,
        sampleEvery=7200, floodOne=1e9, floodAll=1e9, keepLines=200, sessionSpan=87600 + 600, sizeMin=25)
    # ---- re-base at the real K.timeWrap (86400 s) against no re-base: dt 0.25 (exact in binary), journal kept after 86 000 s
    for first, cars in (('C', 6), ('J', 6)):
        for tag, wrapv in (('wrapped', 86400), ('plain', 1e12)):
            add('wrap', 'day/%s/%s' % (first, tag), script='long', profile=first, sessions=[first], cars=cars, dt=0.25, total=87600, frames=int(87600 / 0.25) + 100,
                eventPeriod=1800, timed=first == 'C', sessionSpan=87600 + 600, sessionLeft=1e7, floodOne=1e9, floodAll=1e9, returnLines=True, keepLines=20000, keepFrom=86000,
                K={'timeWrap': wrapv}, sizeMin=25)
    # ---- stored data
    for prep in ('empty', 'g-types', 'g-newer', 'g-old', 'g-bounds', 'p-types', 'p-extreme', 'custom', 'stores', 'files'):
        for seed in (range(1, 9) if prep in ('g-types', 'p-types', 'p-extreme', 'custom', 'stores', 'files') else [1]):
            for first in ('C', 'J'):
                add('store', '%s/%d/%s' % (prep, seed, first), script='store', prepare=prep, seed=seed, profile=first, sessions=[first], noConfig=True, frames=40000)
    for rev in (0, 1, 5, 10, 13, 17, 20, 22, 23):
        add('store', 'g-old/rev%d' % rev, script='store', prepare='g-old', rev=rev, profile='C', sessions=['C'], noConfig=True, frames=40000)
    # ---- re-base differential: K.timeWrap small against no re-base at all
    for first in ('C', 'P', 'Q', 'J'):
        for wrap in (256, 600):
            for sc in (True, False):
                ident = 'wrap/%s/%d/%s' % (first, wrap, 'sc' if sc else 'nosc')
                kw = dict(script='wrap', profile=first, sessions=[first], cars=10, dt=1 / 32, frames=60000, returnLines=True, keepLines=20000, sc=sc, timed=True,
                          sessionSpan=1e6, sessionLeft=1e6, floodOne=1e9, floodAll=1e9)
                add('wrap', ident + '/wrapped', K={'timeWrap': wrap}, pair=ident, **kw)
                add('wrap', ident + '/plain', K={'timeWrap': 1e12}, pair=ident, **kw)
    return out


# ---------------------------------------------------------------- differential comparison of two dumps
NOISE = re.compile(r'^(e\.eventSalt|e\.frames|e\.meanFrame|e\.maxFrame|e\.hud\.|host\.updateNow|e\.revision|e\.configuredRevision)')


def diff_dumps(a, b):
    """paths whose value differs between the awkward run (a) and its baseline (b), grouped with the indices removed"""
    groups = {}
    for path in set(a) | set(b):
        va, vb = a.get(path), b.get(path)
        if va == vb:
            continue
        key = re.sub(r'\[\d+\]', '[#]', path)
        g = groups.setdefault(key, [0, None])
        g[0] += 1
        if g[1] is None:
            g[1] = '%s: %s | baseline %s' % (path, va, vb)
    return groups


def summarize(res):
    hard = {k: v for k, v in res['counts'].items()}
    soft = {k: v for k, v in res['soft'].items()}
    return hard, soft


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--family', default='')
    ap.add_argument('--only', default='')
    ap.add_argument('--jobs', type=int, default=6)
    ap.add_argument('--out', default=str(HERE / 'life205-out'))
    ap.add_argument('--root', default=str(ROOT))
    ap.add_argument('--quick', action='store_true')
    ap.add_argument('--list', action='store_true')
    ap.add_argument('--rerun', default='')
    ap.add_argument('--hours', type=float, default=3.0)
    ap.add_argument('--no-baseline', action='store_true')
    ap.add_argument('--set', default='', help='extra cfg as JSON, applied to every selected configuration')
    args = ap.parse_args()
    configs = enumerate_configs(args)
    fams = [f for f in args.family.split(',') if f]
    if fams:
        configs = [c for c in configs if c['family'] in fams]
    if args.only:
        configs = [c for c in configs if args.only in c['id']]
    if args.rerun:
        configs = [c for c in enumerate_configs(args) if c['id'] == args.rerun]
    if args.set:
        extra = json.loads(args.set)
        for c in configs:
            c.update(extra)
    if args.list:
        for c in configs:
            print(c['id'])
        print(len(configs), 'configurations')
        return
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    started = time.time()
    results = {}
    with cf.ProcessPoolExecutor(max_workers=args.jobs) as pool:
        for res in pool.map(run_one, [(args.root, c) for c in configs], chunksize=1):
            results[res['id']] = res
        # baselines of the differential families: same script, same times, nothing armed
        base_cfgs = []
        if not args.no_baseline:
            for c in configs:
                if c['family'] in ('awk',) and c.get('moment') != 'quiet':
                    r = results[c['id']]
                    T = r['notes'].get('T')
                    if T is None:
                        continue
                    b = dict(c)
                    b['id'] = c['id'] + '#base'
                    b['T'] = T
                    b['pairOf'] = c['id']
                    base_cfgs.append(b)
            for res in pool.map(run_one, [(args.root, c) for c in base_cfgs], chunksize=1):
                results[res['id']] = res
    # ---- report
    lines = []
    hard_total = {}
    soft_total = {}
    for rid in sorted(results):
        r = results[rid]
        hard, soft = summarize(r)
        for k, v in hard.items():
            hard_total.setdefault(k, []).append(rid)
        for k, v in soft.items():
            soft_total.setdefault(k, []).append(rid)
        st = r.get('stats') or {}
        lines.append('%-46s %s wall %5.1fs sim %5ss marks %s notes %s hard %s soft %s' % (rid, 'ok  ' if r.get('ok') else 'FAIL', r['wall'], st.get('simSeconds', '?'),
                                                                                    json.dumps(r['marks']), json.dumps({k: v for k, v in r['notes'].items()}), json.dumps(hard), json.dumps(soft)))
        for f in r.get('fails', []):
            lines.append('     %s %s | %s | car %s f %s t %s v %s n %s | %s' % ('soft' if f.get('soft') else 'HARD', f['k'], f.get('field'), f.get('car'), f.get('f'), f.get('t'), f.get('v'), f.get('n'), str(f.get('m'))[:300]))
    # differential
    agg = {}
    for rid in sorted(results):
        r = results[rid]
        pair = r['cfg'].get('pairOf')
        if not pair:
            continue
        a = results[pair]
        for label in ('post0', 'post2', 'post15', 'end'):
            da, db = a['dumps'].get(label), r['dumps'].get(label)
            if not isinstance(da, dict) or not isinstance(db, dict):
                continue
            for key, (count, sample) in diff_dumps(da, db).items():
                if NOISE.match(key):
                    continue
                rec = agg.setdefault((label, key), [0, [], sample])
                rec[0] += 1
                if len(rec[1]) < 6:
                    rec[1].append(pair)
    difflines = []
    for (label, key), (count, ids, sample) in sorted(agg.items(), key=lambda kv: (kv[0][0], -kv[1][0], kv[0][1])):
        difflines.append('%-7s %3d runs  %-60s  %s   [%s]' % (label, count, key, sample, ', '.join(ids)))
    summary = ['%d runs in %.0f s' % (len(results), time.time() - started), 'HARD: ' + json.dumps({k: len(v) for k, v in hard_total.items()}), 'SOFT: ' + json.dumps({k: len(v) for k, v in soft_total.items()})]
    tag = (args.family or 'all').replace(',', '_') + ('_' + re.sub(r'[^\w]+', '_', args.only) if args.only else '')
    (out / ('runs_%s.txt' % tag)).write_text('\n'.join(summary + lines), encoding='utf-8')
    (out / ('diff_%s.txt' % tag)).write_text('\n'.join(difflines), encoding='utf-8')
    slim = {}
    for rid, r in results.items():
        slim[rid] = {k: v for k, v in r.items() if k not in ('dumps',)}
    (out / ('results_%s.json' % tag)).write_text(json.dumps(slim), encoding='utf-8')
    if args.rerun:
        r = results[args.rerun]
        print(json.dumps({k: v for k, v in r.items() if k not in ('dumps', 'lines', 'cfg', 'calls', 'log')}, indent=1)[:9000])
        for ln in (r.get('lines') or []):
            print('%7.2f f%-6d g%d l%d %-5s %s (%s)' % (ln['t'], ln['f'], ln['gen'], ln['load'], ln['level'], ln['m'], ln['i']))
    print('\n'.join(summary))
    print('written:', out)


if __name__ == '__main__':
    main()
