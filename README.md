<p align="center">
  <a href="https://github.com/KullThran/DungeonMaps/releases/latest"><img alt="Download" src="https://img.shields.io/github/v/release/KullThran/DungeonMaps?style=for-the-badge&amp;label=Download&amp;logo=github&amp;color=2ea043"></a>
  <a href="https://www.curseforge.com/wow/addons/dungeon-maps"><img alt="CurseForge" src="https://img.shields.io/badge/CurseForge-Dungeon%20Maps-f16436?style=for-the-badge&amp;logo=curseforge&amp;logoColor=white"></a>
  <a href="https://addons.wago.io/addons/dungeon-maps"><img alt="Wago" src="https://img.shields.io/badge/Wago-Dungeon%20Maps-c1272d?style=for-the-badge"></a>
  <a href="https://discord.gg/cqAVWpeVvd"><img alt="Discord" src="https://img.shields.io/badge/Discord-Join-5865f2?style=for-the-badge&amp;logo=discord&amp;logoColor=white"></a>
</p>

# Dungeon Maps

### Your position inside every dungeon, raid and battleground of WoW Forever.

![Dungeon Maps](media/banner.png)

Inside instances the game gives addons no coordinates and the minimap goes blank. **Dungeon Maps** works out where you are from the game's navigation distances and shows you on the minimap, on the world map (M) and in its own atlas, on the instance's real floor plan.

![Know where you are, and where every boss is](media/screenshot-map.png)

## Features

- **World map (M):** inside an instance the world map shows its floor plan in the game's real colours, with your arrow, the trail of your steps and the blue entrance and exit swirls. A quest scroll on the edge of the map lists the instance's quests. The wheel zooms, dragging moves the map and a right-click follows you again.
- **Minimap:** the floor plan under your feet at minimap scale, with the game's own arrow or one of six arrow styles. Round or square, rotating or not.
- **Atlas (`/dmaps`):** all 54 dungeons, raids and battlegrounds of WoW Forever in a gallery with each one's loading screen and floor plan, a search box and filters. Open one flat or as a 3D model you can turn, tilt and zoom. The one you are in is marked "You are here".
- **Quests and loot:** each instance's quests as a journal: where they start and where they are handed in (inside, or in which zone, with a button to show it on the map), the quests to do first, the objectives and the rewards to choose from. Share a quest with your group or link it in chat. And what every boss drops, with the chance of each item.
- **Bosses, rares and patrols:** every boss in its place with its own portrait, numbered in encounter order and greyed out once defeated; hover it to see its 3D model. Rares in a silver rare border, with every place where they can appear, and the route of those that walk around. In Forever's own instances a boss shows up once someone with Dungeon Maps has pulled it. One click on the skull icon hides them all.
- **Locator:** about a yard of precision, worked out from the navigation distances to points the addon knows.
- **Your group:** party members who also have Dungeon Maps see each other on the map, in their class colours.
- **Version notice:** the chat shows your version when you log in and tells you when someone in your guild or group has a newer one.
- **Ten languages:** English, Español, Deutsch, Français, Italiano, Português, Русский, 한국어, 简体中文 and 繁體中文, including the instance names.

![Every quest of the dungeon, as a journal](media/screenshot-quests.png)

![What every boss drops](media/screenshot-loot.png)

![What Dungeon Maps does](media/features.png)

## How it works

The game hides your position from addons inside instances, but its navigation system still tells how far you are from the point you are tracking. Dungeon Maps tracks, in turn, flight points whose positions it knows and combines those distances to find you. While you are inside, your tracked point is swapped; it comes back when you leave, and if you track something yourself the locator pauses.

Party members can't be seen unless they also use Dungeon Maps: each one shares the position the addon worked out with the group through addon messages. The game silences those messages during battleground matches.

![Browse every instance](media/screenshot-atlas.png)

![The dungeon as a 3D model](media/screenshot-3d.png)

## Install

Get it from [CurseForge](https://www.curseforge.com/wow/addons/dungeon-maps) or [Wago](https://addons.wago.io/addons/dungeon-maps), or extract the `DungeonMaps` folder from a [release](https://github.com/KullThran/DungeonMaps/releases) into your Forever client's `Interface/AddOns` folder.

Type `/dmaps` in game to open the atlas, or `/dmaps help` for the commands.

## Credits

Boss, rare and patrol positions for the classic instances come from the open [cMaNGOS database](https://github.com/cmangos/classic-db) (classic-db, GPL-3).

## Feedback

Join the [Discord](https://discord.gg/cqAVWpeVvd) or [open an issue on GitHub](https://github.com/KullThran/DungeonMaps/issues). Include your addon version, game language and the instance you were in.

## Also by KullThran

[KullThranUI Forever](https://www.curseforge.com/wow/addons/kullthranui-forever): a complete interface for WoW Forever. [Glowing Nodes](https://www.curseforge.com/wow/addons/glowing-nodes): ore veins, herbs and hides that glow in WoW Forever.
