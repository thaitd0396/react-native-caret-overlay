# react-native-caret-overlay

Render any React Native view at the native caret of a multiline `TextInput`.
It is intended for custom carets such as glowing bars, animated shapes, branded
indicators, or anything that cannot be expressed with `selectionColor`.

The package reads the caret position from the text field's native text layout.
It does not measure a mirrored `<Text>`, estimate glyph widths, or send the
position through JavaScript on every keystroke. This keeps the overlay aligned
during IME composition, line wrapping, emoji input, bidirectional text,
selection movement, and internal `TextInput` scrolling.

## Requirements

- React Native New Architecture
- React Native 0.85 or a compatible Codegen version
- A multiline `TextInput`
- iOS and Android

## Installation

```sh
npm install react-native-caret-overlay
```

Install iOS pods after adding the package:

```sh
cd ios
pod install
```

Rebuild the native application. A Metro reload or over-the-air JavaScript update
cannot add the native view manager to an existing binary.

## Basic usage

`CaretOverlayView` expects exactly two direct children, in this order:

1. A subtree containing the `TextInput`. The first native text input found in
   this subtree is tracked.
2. The custom caret view.

```tsx
import {useState} from 'react';
import {StyleSheet, TextInput, View} from 'react-native';
import {CaretOverlayView} from 'react-native-caret-overlay';

export function Composer() {
  const [text, setText] = useState('');

  return (
    <CaretOverlayView style={styles.field}>
      <View>
        <TextInput
          value={text}
          onChangeText={setText}
          multiline
          caretHidden
          style={styles.input}
        />
      </View>

      <View pointerEvents="none" style={styles.caret}>
        <View style={styles.glow} />
      </View>
    </CaretOverlayView>
  );
}

const styles = StyleSheet.create({
  field: {
    flex: 1,
  },
  input: {
    fontSize: 17,
    lineHeight: 22,
    padding: 0,
  },
  caret: {
    position: 'absolute',
    left: 0,
    top: 0,
  },
  glow: {
    width: 3,
    height: 30,
    borderRadius: 2,
    backgroundColor: '#fff',
    shadowColor: '#fff',
    shadowOpacity: 1,
    shadowRadius: 8,
  },
});
```

The second child must start at the overlay's origin:

```tsx
{position: 'absolute', left: 0, top: 0}
```

Native code applies a translation from that origin. Do not add another transform
to the caret container, including a Reanimated transform, because it would
compete with native positioning. Animation inside the caret container is safe.

The custom caret's own height is used and vertically centered on the native text
line. It may therefore be taller than the system caret.

## Caret visibility and selections

The package positions the second child; it does not decide when that child
should be visible. The caller should normally render it only when:

- the input is focused; and
- the selection is collapsed (`start === end`).

```tsx
const [focused, setFocused] = useState(false);
const [collapsed, setCollapsed] = useState(true);

<CaretOverlayView>
  <View>
    <TextInput
      multiline
      caretHidden
      onFocus={() => setFocused(true)}
      onBlur={() => setFocused(false)}
      onSelectionChange={event => {
        const {start, end} = event.nativeEvent.selection;
        setCollapsed(start === end);
      }}
    />
  </View>

  {focused && collapsed ? (
    <View pointerEvents="none" style={styles.caret}>
      <CustomCaret />
    </View>
  ) : null}
</CaretOverlayView>
```

When the overlay has fewer than two children, native positioning is skipped.
This makes conditional caret rendering safe.

## Over-the-air update fallback

`isCaretOverlaySupported` reports whether the running binary contains the
native `CaretOverlayView` manager:

```tsx
import {
  CaretOverlayView,
  isCaretOverlaySupported,
} from 'react-native-caret-overlay';
```

It is `false` when new JavaScript is delivered to a binary built before this
package was linked. In that case, render the application's previous JavaScript
caret implementation instead. Do not render `CaretOverlayView` when support is
false.

## API

### `CaretOverlayView`

A native view with standard React Native `ViewProps` and one additional prop:

| Prop | Type | Default | Description |
| --- | --- | --- | --- |
| `enabled` | `boolean` | `true` | Stops native caret positioning without unmounting the children. |

### `isCaretOverlaySupported`

A boolean evaluated from the native view-manager registry. Use it to protect
over-the-air updates and older app binaries.

### `CaretOverlayViewProps`

The exported TypeScript type for `CaretOverlayView`.

## How positioning works

### iOS

The wrapper finds the first `UITextView` inside its first child.

- Text edits are observed with `UITextViewTextDidChangeNotification`.
- While the field is editing, a display link observes selection-only movement
  without replacing React Native's `UITextViewDelegate`.
- `contentOffset` is observed for internal multiline scrolling.
- `caretRectForPosition:` provides the rect used by UIKit's own caret.
- That rect is converted into the overlay's coordinate system.

No delegate proxying, method swizzling, or private UIKit API is used.

### Android

The wrapper finds the first `EditText` inside its first child.

- A `TextWatcher` updates after text edits.
- An `OnPreDrawListener` handles selection-only changes and scrolling.
- `Layout.getPrimaryHorizontal()` provides the horizontal caret coordinate.
- Line top, line height, padding, and scroll offsets come from the same
  `Layout` used to draw the text.
- Ancestor offsets are accumulated into the overlay's coordinate system.

## Why native layout matters

A JavaScript mirror can be close for simple Latin text, but it can diverge from
the input for:

- marked text and IME composition;
- Vietnamese tone composition;
- emoji and multi-code-point grapheme clusters;
- ligatures and font shaping;
- bidirectional text;
- a caret moved into the middle of a wrapped word;
- platform-specific padding and multiline scrolling.

This package asks the native text widget for the caret produced by the layout it
already rendered, avoiding a second text-layout model.

## Current limitations

- Only multiline `TextInput` is supported. The iOS implementation tracks the
  `UITextView` backing a multiline React Native input.
- The first text input found inside the first child is tracked.
- The caret container cannot own a transform.
- The caller owns focus and range-selection visibility.
- A native rebuild is required when first installing the package.

## Development status

The package is tested against React Native 0.85.3 with the New Architecture:

- Android Codegen and `assembleDebug`
- iOS Codegen, CocoaPods integration, and simulator compilation
- TypeScript consumption and Metro bundling from a React Native application

Device-level interaction should still be verified for the target application's
fonts, IMEs, and keyboard configuration.

## License

MIT
