# Migrating from 1.x to 2.x

| 1.x | 2.x |
| --- | --- |
| `SpoilerText(text: ..., config: ...)` | `SpoilerTextWrapper(config: ..., child: Text(...))`: the wrapper takes your own text widget instead of copying its parameters. |
| `SpoilerTextFieldWrapper` with a plain `TextEditingController` and `initialRanges` | Pass a `SpoilerEditingController(text: ..., mask: SpoilerRangeSet([...]))` to both the wrapper and your field. |
| `SpoilerTextFieldWrapper.onSelectionChanged` | `onRangesChanged`, reporting the whole `SpoilerRangeSet`. |
| `SpoilerEditingController.isEnabled` | `isMasking`. |
| `textRanges` / `textSelection` indexing editables and paragraphs separately | One document space: the concatenation of every text fragment's plain text in tree order. Only mixed subtrees (fields *and* paragraphs under one wrapper) see a difference. |
| Whitespace skipping by a `\S+` regex | Engine word boundaries: punctuation may become its own mask run. |

The field wrapper, before and after:

```dart
// 1.x
SpoilerTextFieldWrapper(
  initialRanges: [const TextRange(start: 0, end: 4)],
  builder: (context, contextMenuBuilder) => TextField(
    controller: textController,
    contextMenuBuilder: contextMenuBuilder,
  ),
);

// 2.x
final controller = SpoilerEditingController(
  text: 'pin: 4921',
  mask: SpoilerRangeSet([const TextRange(start: 5, end: 9)]),
);

SpoilerTextFieldWrapper(
  controller: controller,
  config: SpoilerConfig(isEnabled: true, enableGestureReveal: true),
  builder: (context, contextMenuBuilder) => TextField(
    controller: controller,
    contextMenuBuilder: contextMenuBuilder,
  ),
);
```

## Later 2.x releases

2.0 → 2.1 needs no changes. 2.1 → 2.2 changes only what screen readers say about hidden content: `SpoilerBehavior.readHiddenContent: true` keeps the 2.1 behavior. The full list is in the [changelog](../CHANGELOG.md).
