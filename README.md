# flutter_photoline

Flutter-пакет `photoline` — виджеты для фото-лент и скролла со снапом. Используется в [venus-flutter](https://github.com/DigitalInnovationGroup/venus-flutter), клиенте **Venus Agency**: альбомы, профиль модели, поиск, Top100. На `ScrollSnap` построено большинство экранов приложения.

Зависимости: `flutter`, `http` (загрузка изображений на native) и `web` (загрузка и декодирование в Web Worker).

## Что внутри

| Виджет / класс | Назначение |
|----------------|------------|
| `Photoline` + `PhotolineController` | Горизонтальная лента фото: в закрытом виде показывает N плиток (`getViewCount`); по тапу фото раскрывается до 80% ширины, включается пейджер. Анимирует добавление, удаление и перестановку. |
| `PhotolineHolder` + `PhotolineHolderDragController` | Обёртка над несколькими лентами: перетаскивание фото внутри ленты и между лентами (`onReorder`, `onTransfer`). |
| `PhotolineLoader` | Загрузка и декодирование изображений по `uri`: очередь до 10 загрузок, дедупликация, плавное появление. Грузится только то, что видно: фото, ушедшее с экрана или закрытое другим экраном (`Offstage`), прерывается. Попытка обрывается после 15 с тишины, медленная догружается. `PhotolineLoader.dropCovered()` вызывает роутер, когда экран закрыт. `PhotolineLoader.clear()` забывает всё при смене пользователя. Давно не показанные выгружаются из памяти (лимит `maxBytes`, 200 МБ). На Web фото скачивает и декодирует Web Worker. Код — в `lib/src/loader/`. |
| `PhotolinePhoto` | Отрисовка одного фото из `ui.Image`. |
| `ScrollSnap` + `ScrollSnapController` | Вертикальный скролл на слайверах: снап к элементам, «липкий» заголовок, pull-to-refresh (`onReload`). |
| `PhotolineShimmer`, `PhotolineStripe`, `PhotolineAlbumPhotoDummy` | Скелетоны, заглушки и полосы-плейсхолдеры. |

Публичный API — `lib/library.dart`. Реализация лежит в `lib/src/`, и прямой импорт оттуда не предполагается.

### Позиция списка

`ScrollSnapPosition` помнит не только пиксели, а ещё и элемент с отступом от его верха. Высоты всех элементов известны заранее из `snapBuilder`, поэтому, когда они анимируются, пиксели пересчитываются вслед за элементом до раскладки (`_anchorSync`). `SliverSnapList` — штатный `SliverVariedExtentList` с этими же высотами. Сценарии проверяет `test/anchor_test.dart`, колесо и трекпад — `test/wheel_test.dart`.

## Подключение

В venus-flutter пакет подключён по относительному пути, поэтому репозиторий должен лежать рядом с проектом:

```yaml
photoline:
  path: ../flutter_photoline
```

```dart
import 'package:photoline/library.dart';
```

## Использование

`PhotolineController` абстрактный: создайте наследника и опишите данные ленты колбэками.

```dart
final controller = MyPhotolineController( // extends PhotolineController
  getPhotoCount: () => photos.length,
  getViewCount: (width) => 3,
  getLoader: (i) => MyLoader(photos[i].url), // extends PhotolineLoader
  getPagerColor: () => Colors.white,
  onRemove: (i) => photos.removeAt(i),       // onRemove + onReorder включают drag
  onReorder: (from, to) => photos.insert(to, photos.removeAt(from)),
);

PhotolineHolder(
  child: Photoline(controller: controller, photoStripeColor: Colors.black12),
);
```

Рабочие примеры:
- `example/lib/` — лента (`photoline/`), снап (`snap/`), вложенный скролл (`nested_scroll/`);
- venus-flutter — `lib/screen/albums/`, `lib/screen/model/screen.dart`.

## Разработка

```bash
cd example
dart run build_runner build   # flutter_gen для ассетов
flutter run
```

Если ломаются pods на iOS:

```bash
cd example/ios
flutter clean && rm -Rf Pods .symlinks Podfile.lock
pod cache clean --all && pod deintegrate && pod install --repo-update
```

Изменения кода venus-flutter подхватывает сразу. Если поменялся `pubspec.yaml`, в venus-flutter нужно выполнить `flutter pub get`.

Публикация на pub.dev — см. [PUBLISH.md](PUBLISH.md) (`dart format .`, `dart pub publish`).
