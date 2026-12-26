# Online rules

The server's rules for an attack on another player's base: who can be met, beginning an attack,
settling it for both sides, shields and league points. They are core code (`src/core/online/`), so
every host runs the same ones: the in-process stand-in for a server, a local server, the real one.
A host stores objects, tells the time, draws the seeds and moves messages; it decides nothing.
Every number is in `data/online.json` (`data-format.md`), untuned.

Not here: revenge, alliances, donations and chat. The economy of an uploaded base is trusted;
whether a server checks it command by command is open (`docs/project_overview.md` §3.2), and
`BaseSnapshot.check_save` below catches impossible bases only.

## The shape of a rule

Static functions that hold nothing between calls. A rule takes the stored objects it needs as plain
dictionaries, `now` as unix seconds and a seed where it draws. One that changes something returns:

```
{"error": "" or a code,
 "writes": [{"collection", "key", "user_id", "value"}, ...],
 "events": [{"user_id", "event": a BaseState command with its "seq"}, ...]}
```

with more keys of its own. The host stores `writes` in one batch, all or none, and hands each event
to its player; an error comes with neither. The inputs are never changed. They may be fresh from
JSON, every number a float; what comes out holds ints.

## The stored objects

| Collection | Key, user | Value |
| --- | --- | --- |
| `base` | the user, the user | The save (`BaseState.to_dict`) without `raids`, with `rev` (one up at each write), `seq` (the number of the last event in it, always its `online.seq`) and `device` (the one that wrote it). `BaseSnapshot.stored` builds it and `BaseState.from_dict` loads it as it is. |
| `player` | the user, the user | The public card: `user_id`, `name`, `cc`, `points`, `tier`. `BaseSnapshot.card_of` builds it. |
| `guard` | the user, the user | `user_id`; `shield_until`; `last_seen`; `device`, the active one; `lock`, the attack open on this player, `{"attacker", "attack_id", "until"}` or `{}`; `attacking`, the attack this player has open, `{"attack_id", "until"}` or `{}`. `AttackRules.new_guard` builds a new player's. |
| `attacks` | the attack id, no user (`""`) | `attack_id`; `attacker` and `defender`, user ids; `setup`, the frozen battle (`battle.md`, **The setup and the commands**), its `commands` empty; `commands` and `result`, the battle fought (`[]` and `{}` until then); `battle_rules`, the stamp of the rules that play it; `begun_at`, `expires_at`; `state`, `open`, `settled` or `expired`; `answer`, what closing it gave. |
| `battle_log` | the attack id, the user | One row a side: `attack_id`, `side` (`attack` or `defence`), `opponent`, `opponent_name`, `stars`, `destruction`, `loot` (what the attacker took; what the defender lost), `bonus` (the attacker's), `points` (this side's change), `at`. |

A guard says who it belongs to, so a rule given two of them knows both players. A `lock` and an
`attacking` end at `until` whether or not anything has released them, so a host that is late to
close an expired attack holds nobody up.

## League points (`league_rules.gd`)

`points_for(catalog, attacker_points, defender_points, stars)` is the change of the attacker's
points; the defender's is its negative, so an attack only moves points from one to the other:

```
shift = clamp((defender_points - attacker_points) / gap_per_point, -max_shift, max_shift)
win   = (win_points + shift) * stars_pct[stars] / 100       a star or more
loss  = loss_points - shift                                 no star
```

in integers, rounding towards 0. Beating a stronger player pays more and losing to one costs less.
No more moves than the loser has, so neither falls below 0. A closed system needs points to begin
with, which is why a new player has `start_points`.

`tier_of(catalog, points)` is the tier, from 1. `bonus(catalog, tier, stars, capacity)` is the win
bonus per resource: the tier's `bonus_pct` of the attacker's own capacity, scaled by `stars_pct`,
rounded down.

## Shields (`shield_rules.gd`)

A shield is the unix time it ends. `shield_after(catalog, stars)` is the seconds a defence earns, 0
without a star. `after_attacking(catalog, shield_until, now)` is when a shield ends once its player
has begun an attack: `attack_cost_seconds` sooner, never before `now`. `new_player_until(catalog,
now)` is a new player's.
