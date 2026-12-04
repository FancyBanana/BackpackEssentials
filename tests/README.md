# Backpack Essentials verification

Run `lua5.1 tests/regression.lua` from the addon directory. Only TOC-listed files load in WoW. The test runtime mocks Blizzard and cannot prove mouse hit-testing, protected actions, item movement, or SavedVariables persistence.

## In-game smoke test (Forever)

Enable only Backpack Essentials among bag addons. Restart WoW. Run `/be status` and `/dump select(2, GetBuildInfo()), select(4, GetBuildInfo()), WOW_PROJECT_ID`. Source checked against build `71139`, interface `16001`. Repeat these checks after a build or interface change:

1. Open combined and individual bags. Drag with **Move bags**, close/reopen, then `/reload`. Check position persisted. Lock, unlock, and reset; verify the handle and position change accordingly.
2. In combined mode with a reagent bag equipped, toggle **Show reagent bag beside backpack**. Check native reagent slots work, including crate clicks. Verify a manually opened reagent bag is not closed by toggling off the companion.
3. Unsort bags, then close/reopen them with auto-sort on and off. Check actual item positions and `/be status`. Repeat with combat attempts off and finish combat while bags remain open. Open character/account bank tabs and check sorting targets the active bank. If Blizzard asks to confirm bank cleanup, use its sort button; the addon does not bypass that setting.
4. Open `/be settings`; assign Safe and Trash keys and toggle them on a hovered disposable item. Check badges, cross-toggle, persistence after restart, and chat feedback off/on. Check `/be binds` shows the same keys.
5. At a vendor with a disposable Safe item, test mouse right-click, drag, and Buyback → Merchant tab. Verify the item remains in the bag. With a Safe gray item, test Sell All Junk alongside unmarked junk. Check the prompt is canceled and no item is sold. Test drag-away deletion and cancel manually if any confirmation remains. The guard does not cover gamepad sales, all alternate input paths, or combat; use only disposable items for these checks.
6. Mark a disposable stack Trash. `/be vendor` should preview without selling. Change the stack and confirm; it must not sell. Preview again and confirm within 15 seconds; only the previewed stack should sell. Confirm again; no second stack should sell.
7. With no gray junk, mark a disposable non-gray stack Trash in a regular bag. **Sell All Junk** should show and enable. The confirmation should mention the extra Trash stacks; cancel and verify nothing sold. Reopen, confirm, and check Buyback. Repeat with gray junk, with the bag excluded from junk sales, and after changing a stack while the popup is open. Check that gray junk isn't handled twice, excluded or changed stacks aren't sold by Backpack Essentials, and Buyback doesn't show the junk button. If a separate trade-timer confirmation appears, the addon must leave it for you to handle. Keep BetterBackpack disabled when testing this integration.
