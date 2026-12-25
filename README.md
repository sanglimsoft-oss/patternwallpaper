# Pattern Wallpaper

Open-source app by SanglimSoft for iOS and Android. 한국어 이름: 패턴 배경화면

Cut out parts of your photos and repeat them into a wallpaper. No account, no ads, no network
features; everything stays on the device.

| Cut out | Pattern |
|---|---|
| <img src="docs/cutout.png" width="240" alt="Cutting a flower out of a photo"> | <img src="docs/editor.png" width="240" alt="Repeating pattern preview with layout controls"> |

## Features

- Pick several photos and cut each one out: automatic, lasso or eraser
- Grid, brick, half-drop and mirror layouts; size, spacing, rotation and drag to move
- Several pieces in order, shifted per row or shuffled
- Solid or gradient background with preset and custom colours
- Wallpaper size for this device, a phone, a tablet or a desktop
- PNG at screen size or double resolution, saved to Photos and shareable
- Recent work is saved automatically and can be reopened
- English and Korean, light and dark

Automatic cut-out uses the system subject lifting on iOS 17 and later. On Android and older iOS it
removes an even background, so it works best on plain backdrops; use the lasso otherwise.

## Layout

- `lib/` — the Flutter app
- `packages/patternwallpaper_core/` — layout, lasso, mask and project logic in pure Dart

## Build

Flutter stable, iOS 15.0 or later.

```sh
flutter pub get
flutter run
flutter test
(cd packages/patternwallpaper_core && dart pub get && dart test)
```

## License

Apache-2.0. The SanglimSoft name, the app name and the icons are not included; see `NOTICE`.
