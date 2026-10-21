# Подключение к игровому шаблону

Пакет публикуется из корня этого репозитория. Эти действия выполняются в игре, созданной из шаблона, после публикации пакета.

1. Добавьте `AnimationStudio = "alqw/animation-studio@0.1.0"` в `[dependencies]` и выполните `wally install`.
2. Сопоставление `ReplicatedStorage.Packages` и alias `@pkg` уже настроены в шаблоне. Используйте `require("@pkg/AnimationStudio")` в исходниках; darklua преобразует импорт во время обычной сборки игры.
3. Скопируйте соседний AnimationController.luau в `src/client/controllers`. Его обнаружит Loader. Для запуска из UI или другого контроллера:

```lua
local Animations = require("@client/controllers/AnimationController")
Animations:Play("My Animation")
```

У дорожек клипа камеры/UI должен быть Context Client или Both. Для общих объектов используйте Server player из обычного server service.

## Сохранение данных редактора при Rojo sync

В `default.project.json` игры добавьте сохраняемые корни к существующему дереву:

```json
"ReplicatedStorage": {
  "AnimationStudioLibrary": {
    "$className": "Folder",
    "$attributes": { "FormatVersion": 1 },
    "$ignoreUnknownInstances": true,
    "Clips": { "$className": "Folder", "$ignoreUnknownInstances": true },
    "Bindings": { "$className": "Folder", "$ignoreUnknownInstances": true }
  }
},
"Workspace": {
  "AnimationStudioCameras": {
    "$className": "Folder",
    "$ignoreUnknownInstances": true
  }
}
```

Сохраните существующие Packages, Shared, World и остальные записи: это фрагмент для объединения, а не замена всего дерева. Начальная библиотека уже получает FormatVersion 1 и обязательные папки Clips/Bindings; редактор заполняет их при сохранении клипа. Сохраняйте place перед синхронизацией. Эти корни сохраняют данные в place; они сами по себе не экспортируют их в git. [Формат проекта Rojo](https://rojo.space/docs/v7/project-format/).

Для переноса клипов и камер между place сохраните их как модели. При экспорте моделей и повторном импорте проверьте `AnimationStudioLibrary.Bindings`: внешние ObjectValue требуют повторной привязки к объектам игры. Для git workflow SyncBack из шаблона можно настроить отдельные корни для библиотеки и камер; пути и экспорты данных вашей игры не являются частью публичного Wally-пакета.
