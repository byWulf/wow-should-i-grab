# Should I grab?

Shows what a herb or ore vein is worth **right behind its name** as you walk up to it, so you know at a glance whether it is worth the detour: `Dreamfoil ~1g 89s`.

The same value appears in the **minimap tooltip** when you point at the dots of your herb or mineral tracking.

The value is the average of everything the node can give, at the prices of [TradeSkillMaster](https://www.curseforge.com/wow/addons/tradeskill-master) (`dbmarket`) or [Auctionator](https://www.curseforge.com/wow/addons/auctionator):

- **Herbs:** the herb itself plus its chance of Black Lotus, Death Lotus, seeds, Stranglevine, Rosecap, Frilled Lichen, Swiftthistle and so on
- **Ore veins:** ore and stone from all taps of the vein plus its chance of gems, Arcane Crystals, Pyrite, Bauxite and Pitchblende

After each gather, the **loot messages in the chat** show what it really brought: the value stands behind each item.

The addon **learns from you**: your own gathers correct the average amount of herbs per node and the number of taps per vein, for each character. By default it only shows nodes of professions your character has.

## Supported game versions

| Version | Interface |
|---|---|
| WoW Forever | 16001 |

Classic Era and other versions are not supported.

## Requirements

One of these two addons, for the prices:

- **TradeSkillMaster** with price data (TSM desktop app)
- **Auctionator** with a scan of your auction house

If you have both, choose one under Options > AddOns > Should I grab? (default: TradeSkillMaster). If the chosen one is not loaded, the other one is used.

## Works with other addons

Apart from the price addon, nothing else is needed. The addon only adds its own text next to the name on the object's nameplate and never changes what the game or another addon draws there. In the minimap tooltip the value is added behind the names the game lists. With [Lueur](https://www.curseforge.com/wow/addons/lueur) the value appears behind Lueur's name, in the same font and size.

The game only names objects when its "soft targeting" is on. If it is not, the addon switches on what is missing when you log in and gives your settings back when you log out. While Lueur is active, the addon leaves these settings to Lueur. `/grab cvars` turns this off.

## Installation

Install it from [CurseForge](https://www.curseforge.com/wow/addons/should-i-grab), e.g. with the CurseForge app.

For a manual installation, note that the folder in your AddOns directory **must** be named `ShouldIGrab`, otherwise WoW will not load the addon:

```bash
cd "C:/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns"
git clone https://github.com/byWulf/wow-should-i-grab.git ShouldIGrab
```

Then `/reload` in game.

## Commands

- `/grab options`: opens the settings (price addon, text size, nodes of other professions, chat line, object names)
- `/grab prices <tsm|auctionator>`: which addon the prices come from
- `/grab list`: all herbs and veins by value, and your own average yield
- `/grab untrained`: also show nodes of professions you do not have
- `/grab chat`: whether the loot messages of your gathers show their value
- `/grab scale <50-200>`: text size in percent
- `/grab source <price source>`: another TSM price source or custom price, e.g. `dbminbuyout`
- `/grab cvars`: whether the addon switches on the game's object names
- `/grab debug`: what the addon sees right now (helpful for bug reports)

## For addon authors

`ShouldIGrab.GetValue(node)` returns the value this addon shows. `node` is the object ID or the name in the client's language:

```lua
local copper, isLowerLimit, text = ShouldIGrab.GetValue("Dreamfoil") -- 18900, false, "~1g 89s" with coin icons
```

It returns `nil` for unknown nodes, without a price, and while names or prices are still loading after login. Add `ShouldIGrab` to your `OptionalDeps`.

## Where the chances come from

The chances are measured values from WoW Forever players, collected by [Wowhead](https://www.wowhead.com/forever/objects/herbs), with the hotfix of December 17, 2026 (twice the herbs, 1-3% bonus Black Lotus) taken into account. The auction house cut is not deducted. `>` instead of `~` in front of a value means that there is no price for the herb or ore itself, so it is only a lower limit.

## License

MIT, see [LICENSE](LICENSE).
