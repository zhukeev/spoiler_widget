# spoiler_widget example

The demo app for [`spoiler_widget`](https://pub.dev/packages/spoiler_widget). It runs live on the web at <https://zhukeev.github.io/spoiler_widget/>.

## Demos

- **Playground**: hide any content (a text line, a paragraph, a text field, a photo, a full screen) under any effect, tune the behavior, and copy the Dart code for the current setup.
- **Chat**: messages stored as `||markup||`, each spoiler revealing on its own, and a compose box that turns typed `||bars||` into spoilers.
- **Media feed**: covered photos in a scrolling list, revealed by tap, hold, scratch or hover, with auto-hide.
- **Secret fields**: card numbers and codes you hold to look at, hidden while the app is in the background, with no copying from under the cover.
- **Performance benchmark**: the frame cost of each particle render backend on the device.

## Deep links

On the web, a query parameter opens a demo directly, on top of the demo list:

- `?demo=playground`, `?demo=chat`, `?demo=feed`, `?demo=secrets` or `?demo=benchmark`
- `?demo=playground&effect=<name>` also picks the playground effect, where `<name>` is one of `dust`, `shapes`, `sequins`, `bokeh`, `liquidMetal`, `glitch`, `mosaic` or `spectrum`

For example, <https://zhukeev.github.io/spoiler_widget/?demo=playground&effect=sequins>.

## Running

From this directory:

```sh
flutter pub get
flutter run
```

For the web build, run it in Chrome:

```sh
flutter run -d chrome
```
