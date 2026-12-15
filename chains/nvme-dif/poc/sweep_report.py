import argparse
import json

CFG_WRITE_OFF = 0x518


def reach(D):
    out = []
    for n in range(4, 129):
        r = D - 1024 * n
        if r < 0 or r % 8:
            continue
        j = r // 8
        if 0 <= j <= (n - 2) // 2:
            out.append((n, j))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--jsonl", required=True)
    ap.add_argument("--last", type=int, default=0)
    ap.add_argument("--run-id", default="")
    args = ap.parse_args()
    rows = []
    for line in open(args.jsonl):
        try:
            rows.append(json.loads(line))
        except json.JSONDecodeError:
            pass
    if args.run_id:
        rows = [r for r in rows if r.get("run_id") == args.run_id]
    elif args.last:
        rows = rows[-args.last:]
    print(f"{'run_id':44s} {'cand':>4s} {'delta':>14s} {'cw_val':>18s} {'D=E+518-b':>12s} reachable")
    for r in rows:
        c = r.get("calib") or {}
        if not c or c.get("bounce") is None:
            print(f"{r['run_id']:44s} {'-':>4s} {'-':>14s} {'-':>18s} {'-':>12s} calib-missing ({r.get('outcome')}/{r.get('stage')})")
            continue
        bounce = c["bounce"]
        es = c.get("e_candidates") or []
        cws = c.get("cw_vals") or []
        for k, e in enumerate(es):
            cw = cws[k] if k < len(cws) else None
            D = e + CFG_WRITE_OFF - bounce
            hits = reach(D)
            mark = f"YES n={hits[0][0]} j={hits[0][1]}" if hits else "no"
            print(f"{r['run_id']:44s} {k:>4d} {e - bounce:>+14d} {str(cw)[:18]:>18s} {D:>12d} {mark}")
        if not es:
            print(f"{r['run_id']:44s} {'-':>4s} no e1000 candidates found")


if __name__ == "__main__":
    main()
