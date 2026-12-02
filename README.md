# vanta-prison

The prison for [Vanta Core](https://github.com/Vanta-Core-FiveM/vanta-core). Forked from qb-prison.

- **Sentences:** police send players to Bolingbroke for a number of minutes (shown as "months"). The time is kept
  on the character (metadata `injail`), so it survives relogs, and is counted down by the server once a minute
  while the prisoner is inside.
- **Property:** everything a prisoner carries is taken on the way in, kept on the character (metadata
  `jailitems`) and handed back at the front desk. They get some cash for the canteen.
- **Prison work:** a marked spot to do electrical work; finished jobs can take a minute or two off the sentence,
  and sometimes turn up a phone.
- **Canteen:** a counter where prisoners buy food and drink (a vanta-inventory shop with prices from `config.lua`).
- **Front desk:** check your time, and check out once it's served.
- **Escapes:** prisoners who make it out of the grounds are free but lose their property; the alarm sounds and the
  police are alerted. Gates can be hacked with an `electronickit` while carrying a `gatecrack` (a Vanta skill
  check); a failed hack locks the prison down. Gates and lockdowns reset after a while.
- Prison uniform, blips, and an infirmary respawn through vanta-ambulancejob (which reads `injail`).

## Requirements

- [vanta-core](https://github.com/Vanta-Core-FiveM/vanta-core)
- [vanta-inventory](https://github.com/Vanta-Core-FiveM/vanta-inventory), for property and the canteen
- [prison_map](https://github.com/qbcore-fivem/prison_map) (`prison_main`, `prison_canteen`, `prison_meeting`):
  the prison interiors. The cells, canteen and work spots are inside them, and the alarm is one of their props.
- Optional: [vanta-target](https://github.com/Vanta-Core-FiveM/vanta-target) (the default; `[E]` prompts without
  it), vanta-clothing (uniform), vanta-policejob (alerts and jailing), qb-doorlock or a door script for the gates.

## Installation

Put this folder in your `resources` directory and add, after `vanta-core` and `vanta-inventory`:

```cfg
ensure prison_main
ensure prison_canteen
ensure prison_meeting
ensure vanta-prison
```

It also answers to the `qb-prison` name. Settings are in `config.lua`.

### For other resources

From **server** code:

```lua
exports['vanta-prison']:Jail(targetSrc, minutes, officerSrc) -- true if jailed
exports['vanta-prison']:Release(targetSrc)                   -- true if they were in prison
exports['vanta-prison']:GetTime(targetSrc)                   -- minutes left (0 if free)
```

`officerSrc` is checked: police on duty (`Config.JailJobs` or any job of type `leo`) or an admin. Leave it out for
server-side sentences (a judge script, for example). The caller decides whether the officer was close enough.

The client event `prison:client:Enter` still works (vanta-ambulancejob sends it after the infirmary): it only asks
the server, which knows the real time left. When a gate is hacked the server fires
`TriggerEvent('vanta-prison:server:GateOpened', doorId, src)` for door scripts other than qb-doorlock.

## Security

The server owns the sentence and every change to it. A client can only ask:

- **Time:** set only by `Jail()`, counted down by the server while the prisoner is inside (not while they are
  somewhere else), and lowered only by prison work the server timed and rolled.
- **Leaving:** only through the front desk once the time is served (the server checks the time and that you're at
  the desk), `Release()`, or escaping, which the server notices itself by watching where prisoners are.
- **Property:** stored and cleared in one server tick; given back once (the list is emptied first).
- **Work:** the server hands out the spot, picks the duration, refuses a finish that comes early or away from the
  spot, and rolls the time cut and the phone (once per sentence).
- **Canteen:** only prisoners at the counter; the inventory's server checks prices and stock.
- **Gates:** the server checks you are at a gate, carry both items, aren't police, the police count, the cooldown
  and the time; it opens the door and decides on lockdowns and alerts. (The skill check itself runs on the client.)

### Changes from qb-prison

- **Any player could set their own jail time:** `prison:server:SetJailStatus` wrote whatever number the client sent,
  so a prisoner could send `0` and walk out, or set any time. The client also counted the sentence down itself, so
  a cheat could stop or speed up the clock.
- **Prisoners could get their property back while still inside**, as often as `prison:server:GiveJailItems` was
  sent with time left, and **could duplicate items on the way in**: the server stored the inventory, then waited
  2 seconds before clearing it, so anything dropped or handed over meanwhile was kept twice.
- **Escaping was decided on the client:** the client told the server it had escaped (and when), and freed itself.
- **Any client could set off the prison alarm, lockdowns and police alerts, and mark gates as hacked**
  (`prison:server:SecurityLockdown`, `SetGateHit`, `JailAlarm`), from anywhere, as often as they liked; the
  hack result, its timing and the 50% alert chance were all on the client.
- Prison work timing and the time cut were on the client; `prison:server:CheckChance` (the phone) could be spammed.
- Bugs: the police alert crashed (`Config.Locations.middle.coords` doesn't exist), lockdowns and hacked gates never
  reset, the electronickit was never usable (nothing registered it), the old canteen was gone but its text stayed,
  `CheckRecordStatus` changed nothing, the Finnish translation never loaded, and the escape check also ran for
  players who had already served their time.
- Replaced: PolyZone (lib/zones.lua), the progress bar resource, `qb-minigames` (Vanta skill check page) and
  qb-target (vanta-target). No external scripts or CDNs.
- The old `prison:server:*` events are still registered but ignored.

## Testing

```sh
lua tools/test_server.lua
node --check html/app.js
```

Runs the real server file against fake natives (115 checks: who may jail, property taken in one tick and given back
once, the old self-release and self-sentence events, time counted only inside, prison work timing and rolls, the
canteen, relogs, arriving and escaping, alarms and alerts, checking out, property that doesn't fit, gate hacks,
lockdowns and their reset, every text key, and that the client files and locales compile).

## Credits

Based on qb-prison by Kakarot and the QBCore Framework team; their history is kept in this repository's git log.

## License

GPL-3.0, like qb-prison (see LICENSE).
