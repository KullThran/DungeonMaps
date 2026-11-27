![Dungeon Maps](https://raw.githubusercontent.com/KullThran/DungeonMaps/main/media/banner.png)

## Your position inside every dungeon, raid and battleground of WoW Forever

Inside instances the game gives addons no coordinates and the minimap goes blank. **Dungeon Maps** works out where you are from the game's navigation distances and shows you on the minimap, on the world map (M) and in its own atlas, on the instance's real floor plan.

![Know where you are, and where every boss is](https://raw.githubusercontent.com/KullThran/DungeonMaps/main/media/screenshot-map.png)

## Features

- **World map (M):** inside an instance the world map shows its floor plan in the game's real colours, with your arrow, the trail of your steps and the blue entrance and exit swirls. The wheel zooms, dragging moves the map and a right-click follows you again.
- **Minimap:** the floor plan under your feet at minimap scale, with the game's own arrow. Round or square, rotating or not.
- **Atlas (/dmaps):** all 54 dungeons, raids and battlegrounds of WoW Forever with previews, a search box and filters. The one you are in is marked "You are here".
- **Locator:** about a yard of precision, worked out from the navigation distances to points the addon knows.
- **Bosses, rares and patrols:** every boss in its place with its own portrait, numbered in encounter order and greyed out once defeated; rares in a silver rare border, with every place where they can appear; and the route of those that walk around, as a dotted line with arrows. In Forever's own instances a boss shows up once someone with Dungeon Maps has pulled it, and it is shared with the group. One click on the skull icon hides them all.
- **Your group:** party members who also have Dungeon Maps see each other on the map, in their class colours.
- **Version notice:** the chat shows your version when you log in and tells you when someone in your guild or group has a newer one.
- **Ten languages:** English, Español, Deutsch, Français, Italiano, Português, Русский, 한국어, 简体中文 and 繁體中文, including the instance names.

![What Dungeon Maps does](https://media.forgecdn.net/attachments/2284/262/dm10_03_features-png.png)

## How it works

The game hides your position from addons inside instances, but its navigation system still tells how far you are from the point you are tracking. Dungeon Maps tracks, in turn, flight points whose positions it knows and combines those distances to find you. While you are inside, your tracked point is swapped; it comes back when you leave, and if you track something yourself the locator pauses.

Party members can't be seen unless they also use Dungeon Maps: each one shares the position the addon worked out with the group through addon messages. The game silences those messages during battleground matches.

![Browse every instance](https://media.forgecdn.net/attachments/2284/263/dm10_04_atlas-png.png)

## How to use it

Type **/dmaps** in game to open the atlas, or **/dmaps help** for the commands.

## Credits

Boss, rare and patrol positions for the classic instances come from the open [cMaNGOS database](https://github.com/cmangos/classic-db) (classic-db, GPL-3).

## Feedback

Join the [Discord](https://discord.gg/cqAVWpeVvd) or [open an issue on GitHub](https://github.com/KullThran/DungeonMaps/issues). Include your addon version, game language and the instance you were in.

## Also by KullThran

[KullThranUI Forever](https://www.curseforge.com/wow/addons/kullthranui-forever): a complete interface for WoW Forever. [Glowing Nodes](https://www.curseforge.com/wow/addons/glowing-nodes): ore veins, herbs and hides that glow in WoW Forever.
