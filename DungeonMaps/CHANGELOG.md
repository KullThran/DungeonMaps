# Dungeon Maps Changelog

## 1.1.0 (2026-11-27)
- Bosses on the map: every boss of the instance in its place on the world map (M), the minimap and the atlas, with its own portrait in a bronze frame, numbered in encounter order. Defeated bosses turn grey, also those from your raid or dungeon lockout.
- Rares: rare and rare elite creatures with their portrait in a silver rare border, and every place where they can appear.
- Patrols: bosses and rares that walk around show their route as a dotted line with arrows in the direction they walk.
- Forever's own instances: when your group pulls a boss, Dungeon Maps learns where it is and shares it with the group, so it shows on the map from then on.
- A new skull icon in the corner of the world map hides or shows them all at once. The options can hide bosses, rares and patrol routes separately, and `/dmaps bosses` toggles them too.
- Keybind to open the options: set it in General (click the button and press a key) or in the game's Key Bindings menu, under AddOns → Dungeon Maps.
- Group members with Dungeon Maps stay on your map during combat even when the game hides their name, after a /reload they no longer show twice, and if the game pauses addon messages they stay faded where they were last seen instead of vanishing.
- Made for WoW Forever only: the download is no longer listed for the retail game.
- Boss, rare and patrol positions for the classic instances come from the open cMaNGOS database (classic-db, GPL-3).

## 1.0.0 (2026-11-27)
- First release for WoW Forever: your position inside every dungeon, raid and battleground of the game (54 instances), on the minimap, on the world map (M) and in the addon's own atlas.
- The world map shows the instance's floor plan in the game's real colours, with your arrow, the trail of your steps and the blue entrance and exit swirls. The wheel zooms, dragging moves the map and a right-click follows you again.
- The minimap draws the floor plan under your feet at minimap scale, round or square, rotating or not.
- The atlas (`/dmaps`): every instance with its preview, a search box and filters for dungeons, raids and battlegrounds; the one you are in is marked "You are here".
- Instances hide your coordinates from addons: Dungeon Maps works them out from the game's navigation distances, to about a yard.
- Your group: party members who also have Dungeon Maps see each other on the minimap, the world map and the atlas, in their class colours. You can stop seeing them or stop sharing your position in the options.
- A welcome window the first time you log in explains how it works (`/dmaps welcome` opens it again).
- The chat shows your version when you log in, and tells you once when someone in your guild or group has a newer one (`/dmaps version`).
- Ten languages: English, Spanish, German, French, Italian, Portuguese, Russian, Korean, Simplified and Traditional Chinese, including the instance names. Switch it in the options.
