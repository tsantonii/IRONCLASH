# UI style: big, simple, quick

The rules every IRONCLASH screen follows. The goal is a player who has never seen the game knowing what to press within two seconds.

## Layout

1. **The window fills the screen.** `ScreenManager` does this. Use all of the body: no wide empty edges, no small boxes in the middle.
2. **Fluid, not fixed.** The body is about 1450 x 640 units on a desktop and about 1000 x 400 on a phone. Build with scale sizes and `UIGridLayout`/flex, and check both. Below 1100 units wide, use smaller side panels.
3. **One job per area.** Usually a list or grid (60 to 70 %) and one details panel (30 to 40 %). Never more than two columns of panels and never a panel inside a panel inside a panel.
4. **Actions never scroll.** The buttons for the thing you selected sit in an action bar pinned to the bottom of its panel, outside any `ScrollingFrame`. Only information scrolls.
5. **One main button per view**, big (52 or more high) and in the accent colour. Others are Ghost. Dangerous ones are red and sit apart.

## Words

6. **Say less.** No paragraphs. A line of help is at most 60 characters. Longer rules go behind the "i" button (`InfoPanel`).
7. Verbs on buttons: "Equip", "Sell", "Upgrade". The same thing has the same name everywhere.
8. Text is never smaller than 13. Headings 22, body 16 to 17.
9. Empty states tell the player what to do next: "No parts yet. Craft one!" with the button.

## Money

10. **A currency is never mentioned without its picture**, on buttons, in sentences, pop-ups, banners and tooltips. Never type "Scrap" or an emoji for one.
    - Price or pay-out on a button: `CurrencyIcon.price(button, "Scrap").Set("Upgrade", 400)`
    - In a sentence: `CurrencyIcon.line({ ... }, "You need {Scrap:120} more")`
    - `Dialog.Confirm` text and `Announcer.Show` subtitles take `{Credits:1200}` directly.
    - A number alone: `CurrencyIcon.new` beside it.
11. A price the player can't pay is greyed out (`handle.Enable(false)`) and still shows the price.
12. Balances are in the title bar of every screen, so screens don't repeat them.

## Feel

13. Touch targets are at least 44 x 44.
14. Short tweens only (0.12 to 0.25 s). Nothing loops or sparkles on buttons. "Reduce effects" switches off the rest.
15. Refreshing never jumps: keep the scroll position and the selection, and change what is there instead of rebuilding when you can.
16. Nothing overlaps: badges, icons and text each have their own space, also with the longest name and at 0.75 scale.
