# Backpack Essentials

Backpack Essentials is a **World of Warcraft: Forever** addon for moving and sorting Blizzard bags, marking items, and selling marked Trash. It keeps Blizzard’s bag windows and item buttons rather than replacing them.

## What’s new in 1.3.3-beta.2

- CurseForge packages the addon directly into `BackpackEssentials/`, matching `BackpackEssentials.toc` without a folder move.
- Removed the single-stack `/be vendor` preview and confirmation commands. Sell individual stacks through Blizzard’s merchant UI, or use **Sell All Junk** for eligible Trash-marked stacks.
- **Show addon messages in chat** now mutes all Backpack Essentials chat, including help, errors, and Safe warnings. It does not disable Safe protection or hide Blizzard confirmations. Run `/be messages on` to restore addon chat.

## Install

1. Place the `BackpackEssentials` folder in `World of Warcraft\_forever_\Interface\AddOns\`. `BackpackEssentials.toc` should be directly inside that folder, not in another nested folder.
2. Restart WoW if the new addon does not appear in the AddOns list. Enable **Backpack Essentials**.
3. Run `/be settings` to open its Blizzard Settings page and assign **Mark Safe** and **Mark Trash** keys. Neither has a default key.

No other addons are required. Backpack Essentials targets Forever interface `16001`, not Classic Era. Blizzard UI source was checked against Forever build `1.60.1.71139`. The [in-game checklist](tests/README.md) covers behavior that needs live verification after client updates.

## Bags and bank

- **Move bags:** Drag the **Move bags** handle to reposition Blizzard’s bag windows. Position is saved. Lock the position to hide the handle, or reset it to Blizzard’s default.
- **Reagent companion:** Optionally open Blizzard’s native reagent bag next to the combined backpack. It stays a separate pane with native item clicks.
- **Sorting:** Request Blizzard sorting when the backpack or active bank opens, with independent toggles. If Blizzard requires bank cleanup confirmation, use its native sort button. By default, automatic sorting waits until combat ends if the window stays open. Optional in-combat attempts do not bypass restrictions.

## Mark and sell items

Hover a bag item and press its **Safe** or **Trash** key. Press the same key again to clear the mark; press the other key to switch it. Marks persist and apply to **all copies of that item ID**, not just the hovered stack. Safe shows a lock icon; Trash shows a coin.

**Safe is not a universal lock.** Out of combat it guards mouse clicks on Safe bag slots at vendors and can cancel recognized deletion and bulk-junk prompts. Gamepad sales, combat, and other paths can bypass it. Test with disposable items before relying on it.

### Sell All Junk

At a vendor, select the **Merchant** tab and click Blizzard’s **Sell All Junk** button. If there are eligible non-gray Trash-marked stacks, the addon enables the button and adds their count to the confirmation. Blizzard handles its own gray junk; after you confirm, Backpack Essentials requests sales for the extra stacks. It respects bag junk-sale exclusions and skips stacks that changed after the prompt opened. It does not change Blizzard’s junk list or check auction prices. If the addon can’t display the extra stack count in the confirmation, it uses addon chat instead. When chat is muted and the count can’t be shown, only Blizzard’s normal junk sale runs.

Disable **BetterBackpack** to use this integration: it has its own marks and sale handler for the same button. If the button stays inactive, run `/be status` while the Merchant tab is open and check the `Sell All Junk:` line.

## Commands

`/backpackessentials` is an alias for `/be`.

| Command | Action |
| --- | --- |
| `/be settings` · `/be binds` | Open addon settings or Blizzard Keybindings. |
| `/be lock` · `/be unlock` · `/be reset` | Control the move handle or reset bag position. |
| `/be reagent on\|off` | Toggle the native reagent companion. |
| `/be autosort bags\|bank\|combat on\|off` | Toggle automatic bag sorting, bank sorting, or combat attempts. |
| `/be sort bags\|bank` | Request a manual Blizzard sort. |
| `/be keep` · `/be sell` · `/be clear` | Toggle Safe or Trash, or clear a mark. Append an item ID or link to target it instead of the hovered item. |
| `/be messages on\|off` | Toggle all Backpack Essentials chat messages, including help, errors, and warnings. Blizzard messages and confirmation dialogs are unaffected. |
| `/be help` · `/be status` | List commands or show client, sorting, and junk-sale diagnostics. |

## Development and testing

From the addon directory, run `lua5.1 tests/regression.lua`. These tests mock Blizzard’s UI and APIs; they do not prove live item movement or sales. Follow the [in-game smoke test](tests/README.md) for live checks.

## License

Licensed under the [MIT License](LICENSE).
