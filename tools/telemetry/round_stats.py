#!/usr/bin/env python3
"""Bot 学习 P2 · 单局遥测 JSONL 聚合（离线工具，不被游戏运行时引用）。

把一局的遥测 JSONL 聚合成锦标赛/适应度需要的账目，全部来自既有事件
字段（hit/kill 的 attacker_role/victim_role/amount/dist、throwable 的
instigator_role、轨迹样本的 role/state/pos），不新造数据源：

  dmg_by_defense / dmg_by_attack   按开火方归属的命中伤害
  ff_dmg_defense                   敌人打敌人（友军伤害，守方自伤）
  kills_by_defense / kills_by_attack  按阵营的击杀（kill 事件 victim_role）
  throws_defense / throws_ineffective_defense
      敌人投掷数；无效 = 投后 3 秒内无任何 player/buddy 受击事件
  stuck_defense / stuck_attack     P0 口径轨迹推导：战斗相关状态
      （combat/alert/search）在同一 1m 格驻留 >= 3s 记一次
  engage_dist_defense              敌人命中事件的 dist 分布（均值/中位）
  first_contact_dists              首次接触距离

友军伤害数据源说明：enemy 的 take_damage 遥测带 attacker_role，敌人
误伤敌人会以 attacker_role=enemy & victim_role=enemy 的 hit 落账，
所以该项有真实数据源（非编造）。
"""
import json
import math
from pathlib import Path

COMBAT_STATES = {"combat", "alert", "search"}
ATTACK_ROLES = ("player", "buddy")


def _mean(xs):
    return round(sum(xs) / len(xs), 2) if xs else 0.0


def _median(xs):
    if not xs:
        return 0.0
    s = sorted(xs)
    n = len(s)
    return round(s[n // 2] if n % 2 else (s[n // 2 - 1] + s[n // 2]) / 2.0, 2)


def aggregate_round(path: Path) -> dict:
    dmg_def = dmg_atk = ff_def = 0.0
    ff_events_def = 0
    kills_def = kills_atk = 0
    throws_def = 0
    throw_times = []
    attack_hit_times = []
    dists_def, dists_atk, contact_dists = [], [], []
    samples = {"enemy": [], "attack": []}
    if path is None or not path.exists():
        return {"jsonl_missing": True}
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        try:
            row = json.loads(line)
        except json.JSONDecodeError:
            continue
        if row.get("type") == "sample":
            role = row.get("role")
            key = "enemy" if role == "enemy" else ("attack" if role in ATTACK_ROLES else None)
            if key:
                samples[key].append(row)
            continue
        kind = row.get("kind")
        t = float(row.get("t", 0.0))
        if kind == "hit":
            amt = float(row.get("amount", 0.0))
            ar, vr = row.get("attacker_role"), row.get("victim_role")
            d = float(row.get("dist", -1.0))
            if ar == "enemy":
                dmg_def += amt
                if vr == "enemy":
                    ff_def += amt
                    ff_events_def += 1
                if d >= 0:
                    dists_def.append(d)
            elif ar in ATTACK_ROLES:
                dmg_atk += amt
                if d >= 0:
                    dists_atk.append(d)
            if vr in ATTACK_ROLES:
                attack_hit_times.append(t)
        elif kind == "kill":
            vr = row.get("victim_role")
            if vr in ATTACK_ROLES:
                kills_def += 1
            elif vr == "enemy":
                kills_atk += 1
        elif kind == "throwable":
            if row.get("instigator_role") == "enemy":
                throws_def += 1
                throw_times.append(t)
        elif kind == "first_contact":
            p, tp = row.get("pos") or [], row.get("target_pos") or []
            if len(p) >= 3 and len(tp) >= 3:
                contact_dists.append(math.dist(p, tp))
    ineffective = 0
    hit_ts = sorted(attack_hit_times)
    for t in throw_times:
        if not any(t <= ht <= t + 3.0 for ht in hit_ts):
            ineffective += 1

    def stuck_count(rows):
        need = max(2, int(3.0 / 0.25))
        run_cell, run_len, count = None, 0, 0
        last_actor = None
        per_actor = {}
        for s in rows:
            actor = s.get("actor")
            cell = None
            pos = s.get("pos") or []
            if len(pos) >= 3:
                cell = (math.floor(pos[0]), math.floor(pos[2]))
            st = per_actor.setdefault(actor, [None, 0])
            if s.get("state") in COMBAT_STATES and float(s.get("hp", 1)) > 0 and cell:
                if st[0] == cell:
                    st[1] += 1
                else:
                    if st[1] >= need:
                        count += 1
                    st[0], st[1] = cell, 1
            else:
                if st[1] >= need:
                    count += 1
                st[0], st[1] = None, 0
            last_actor = actor
        for st in per_actor.values():
            if st[1] >= need:
                count += 1
        return count

    return {
        "jsonl_missing": False,
        "dmg_by_defense": round(dmg_def, 1),
        "dmg_by_attack": round(dmg_atk, 1),
        "ff_dmg_defense": round(ff_def, 1),
        "ff_events_defense": ff_events_def,
        "kills_by_defense": kills_def,
        "kills_by_attack": kills_atk,
        "throws_defense": throws_def,
        "throws_ineffective_defense": ineffective,
        "stuck_defense": stuck_count(samples["enemy"]),
        "stuck_attack": stuck_count(samples["attack"]),
        "engage_dist_defense_mean": _mean(dists_def),
        "engage_dist_defense_median": _median(dists_def),
        "engage_dist_attack_mean": _mean(dists_atk),
        "first_contact_dist_mean": _mean(contact_dists),
    }
