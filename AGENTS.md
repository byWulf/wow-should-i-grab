# AGENTS.md

"Should I grab?" is a WoW Forever addon that shows the average value of a herb or ore vein behind its name on the object nameplate. Documentation, comments and commits in English. WoW Forever only (interface 16001).

**Dependencies:** prices come from TradeSkillMaster (`TSM_API.GetCustomPriceValue`, default source `dbmarket`) or Auctionator (`Auctionator.API.v1.GetAuctionPriceByItemID`, last scan), chosen by `ShouldIGrabDB.priceAddon` (`PRICE_ADDONS`/`PriceAddon` in the code; the other one steps in if the chosen one is not loaded, never a mix of both). A TOC cannot say "one of two", so both are `OptionalDeps`. Add no others, embed no libraries. Other addons (Lueur etc.) only get compatibility: never require, modify or hide anything of theirs.

**Display (decided by the user):** only `~` and the amount behind the name, gold/silver/copper numbers in the color of their coin, with coin icons. No second line with the single items, no color by value.

## Files

- `ShouldIGrab.lua`: everything at runtime
  - **Target:** unit `softinteract`, object number from its GUID, looked up in `ns.nodes`; unknown herb numbers fall back to the localized herb item name. Nodes of a missing profession stay blank (`Trained`, `/grab untrained`).
  - **Placement:** `FindName` searches the nameplate for the visible font string that contains the node's name, whoever drew it (game, Lueur, ...), and the value is anchored behind it. No visible name for 0.4 s: the value is shown alone in the plate's center.
  - **Minimap tooltip:** the game rebuilds it every frame while the mouse is on the minimap (`GameTooltip:SetMinimapMouseover`), and `OnMinimapTooltip` runs each time, both from `TooltipDataProcessor` (type `MinimapMouseover`) and from a hook behind that call (`VALUE_MARK` keeps it from adding a value twice). There is no object number, only text with icons, so nodes are found by name: herbs by their item name, plants named differently from their herb by `PLANT_NAMES` in `make_data.py` (compare `https://nether.wowhead.com/forever/tooltip/object/<ID>?locale=3` with `.../item/<ID>` for new nodes), veins by the English/German name in `Data.lua`, other languages by the names learned at the nodes (`ShouldIGrabDB.names[locale]`). A row that once showed a protected ("secret") text keeps the secret aspect for the rest of the session, so its `GetText` is unreadable even for harmless text (`FontString:ClearText` documentation); then the name comes from the tooltip data's `leftText`. Only the game's own rows are extended, as they read on screen (other addons may recolor them or add rows below, e.g. ShortestPathForever's click hint). **Confirmed in game (2026-12-26, build 71619): the data's `leftText` is protected too, even out of combat**, so the readable paths are only fallbacks. For protected data `ValueForSecret` lets the client's string functions pick the value (same technique as Questie's `Modules/Tooltips/Forever.lua`; the result can only be shown, never read). Each different tooltip is logged step by step: `/grab debug` prints the last entries, `ShouldIGrabDB.minimapLog` has them after a `/reload`.
  - **API:** `ShouldIGrab.GetValue(objectID or name)` is the only global besides the saved variables, described in the README and used by other addons: keep its arguments and results.
  - **CVars:** `NEEDED` lists the game settings that give objects a nameplate. Only raised if missing, originals kept in `ShouldIGrabDB.saved` and returned at logout. Nothing is written while Lueur is enabled (`LueurDB.enabled`), as Lueur manages the same CVars.
  - **Loot messages:** `Learn` hands each loot window of a node to `Expect`; `LootFilter` (a chat filter for `CHAT_MSG_LOOT`, which Prat runs too) appends the value to the game's own message about each of its items (just the value of that message, no sums: the user wants it simple). So only what really reached the bags counts. The filter runs once per chat window, hence the cache by line ID. The client skips filters for protected messages: those stay as they are. Off with `ShouldIGrabDB.chat = false`.
  - **Learning:** `Learn` counts your own gathers per character (`ShouldIGrabCharDB.herb` / `.vein`, `ratio` = sum of own result / expected result). Herbs: amount of the herb itself. Veins: number of taps, each loot window with the same GUID is one. The chances of extra finds always come from the loot data.
- `Data.lua`: generated, never edit by hand
- `tools/herbs.txt` (per node), `tools/veins.txt` (per tap): raw loot data; `tools/make_data.py`: builds `Data.lua`; `tools/test.lua`: offline test. `tools/` is not packaged.

## Updating the loot data

Prices are not part of the data, they come live from TSM or Auctionator. Main source: the object pages of Wowhead Forever, tabs "Herbalism" and "Mining" (reported by players in WoW Forever, not Classic data).

1. **Hotfixes first.** Search the web for WoW Forever hotfixes on gathering since the "Read" date in the data files, and adjust the constants at the top of `make_data.py`. Known: 2026-12-17 (https://us.forums.blizzard.com/en/wow/t/wow-forever-hotfixes-december-17-2026/2403040/28): average herbs per node +100% (not for scarce or zone/quest resources), 1-3% bonus Black Lotus on nine herbs. No change for ore is reported.
2. Open `https://www.wowhead.com/forever/objects/herbs` and `.../objects/mineral-veins` in a real browser (curl gets 403). The list is `g_listviews.objects.data` (`id`, `name`, `skill`). Compare it with the data files for new nodes.
3. Open `https://www.wowhead.com/forever/object=<objectID>` for each node **one at a time, as a normal page visit**, and read this in the page:
   ```js
   const v = g_listviews.herbalism || g_listviews.mining; v._totalCount + "|" + v.data.filter(d => d.count > v._totalCount * 0.002 || d.id == 13468 || d.id == 248822).map(d => `${d.id}/${d.count}/${d.stack[0]}-${d.stack[1]}`).join("; ")
   ```
   Wowhead is strict. On 2026-12-26 it showed a human verification (HTTP 405) after about 45 quick requests, and after the user had solved it a block (HTTP 403) after 8 more visits 7 s apart, and later again after 5 visits 30 s apart. What worked: one page every 75 s, 9 pages in a row. Check after every single page that the title still ends in "Object - WoW Forever" before opening the next. When a 403/405 or a verification appears, stop. Never solve or work around it; only the user can do that.
4. Write the values into the data files (format in their headers, the herb or ore itself first) and update the "Read" date. Lines starting with `~` are estimates: replace them with measured values and remove the `~`. If `_totalCount` is 0 (Zul'Gurub nodes), use the herb's own count as the number of nodes.
5. Check the hotfix rules in `make_data.py`: Wowhead's numbers were mostly collected before 2026-12-17. Only stacks of 1-3 are doubled, so new stacks (2-6) are taken as they are. Once the measured Black Lotus chance has caught up (it was about 0.4%), remove `BONUS_LOTUS`.
6. German names for new veins: `https://nether.wowhead.com/forever/tooltip/object/<id>?locale=3` (works without a browser).
7. `python -I tools/make_data.py`, then `luajit tools/test.lua "<path to TradeSkillMaster_AppHelper/AppData.lua>"`. The test prints all nodes by value at real prices: check that nothing looks absurd.
8. Copy the addon files to the installed copy (below).

How the average is reckoned: sum over all items of chance x average stack x price, for veins times the taps per vein. Wowhead only gives the range of a stack, so the average stack is the middle of it.

### Assumptions and gaps (2026-12-26)

- **Taps per vein:** no source for Forever, `TAPS = 3` is a starting value that the addon corrects by learning. `/grab list` prints the learned value: if the user has gathered a lot, put it into `make_data.py`.
- **Bonus Black Lotus:** 2%, the middle of Blizzard's 1-3%. Whether a Black Lotus node itself now gives more is unconfirmed, it counts as 1 plus the bonus.
- **Marefoil and Demonsage** also give Dreamfoil and Mountain Silversage, both amounts are doubled. The addon learns only from the first herb.
- **Swiftthistle** is doubled like a normal herb, Wildvine and Fel Creep are not. Blizzard does not say.
- **No estimates left:** all nodes in the data files are measured. For a new node without a Wowhead page yet, AllTheThings lists its items (`db/Camelot/Categories/Professions.lua`, `sym={{"gather","itemID",...}}`); enter it with `~`.
- **Not covered, nothing is shown:** quest ores (Incendicite, Bloodstone, Indurium), Hakkari Thorium, Obsidian Chunks, Chunk of Amber, Gem-Encrusted Thorium Vein, zone and quest nodes such as Star Lotus, Moonroot, Cold Iron, Fool's Gold, Starsilver, Moonstone, and the wilting high-level herbs.

## Installed copy

Plain copy (not a clone) of `ShouldIGrab.toc`, `ShouldIGrab.lua`, `Data.lua` in `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\ShouldIGrab`. The folder name must stay `ShouldIGrab`. Then `/reload`.

## Releasing

CurseForge project 1905465 (`should-i-grab`), ID in the TOC as `X-Curse-Project-ID`. The upload needs the repository secret `CF_API_TOKEN`. A pushed tag `vX.Y.Z` builds and uploads the release (`.github/workflows/release.yml`, BigWigs packager). Never edit `## Version` by hand.
