# AGC Doll

**Codename:** RaggedFrame  
**Version:** 1.2.0  
**Status:** source snapshot; in-game verification is still needed.

## English

AGC Doll adds procedural reactions around ragdolls and NPC deaths in Garry’s Mod. The code includes hit-region handling, procedural impacts and falls, impact sounds, NPC reactions, active-body behavior, and post-death movement. It also exposes a small API and client settings.

### Install

Copy this folder into `garrysmod/addons/AGC Doll` and restart the game or change the map. This repository contains the addon source. The existing `build/` artifact is kept local and is not included here.

### Checks

Lua files pass `luac -p`. Garry’s Mod runtime behavior has not been verified as part of this publication.

## Русский

AGC Doll добавляет процедурные реакции ragdoll и NPC после попаданий и смерти в Garry’s Mod. В коде есть обработка областей попадания, процедурные импульсы и падения, звуки ударов, реакции NPC, поведение активного тела и посмертные движения. Также доступен небольшой API и клиентские настройки.

### Установка

Скопируйте папку в `garrysmod/addons/AGC Doll` и перезапустите игру или смените карту. В репозитории лежит исходный код аддона. Готовый файл из `build/` оставлен локально и сюда не добавлен.

### Проверки

Lua-файлы проходят проверку `luac -p`. Работа в самой Garry’s Mod в рамках этой публикации не проверялась.
