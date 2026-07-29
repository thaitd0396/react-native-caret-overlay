import {codegenNativeComponent, type ViewProps} from 'react-native';
import type {WithDefault} from 'react-native/Libraries/Types/CodegenTypes';

export interface NativeProps extends ViewProps {
  /**
   * Turns the native positioning off without unmounting, so the host can hand
   * the caret back to whatever it does otherwise.
   */
  enabled?: WithDefault<boolean, true>;
}

/**
 * Expects exactly two children, in this order:
 *
 *   1. a subtree containing the TextInput to follow — the first text view found
 *      anywhere inside it is the one that is tracked;
 *   2. the caret, laid out at the overlay's origin (`position: 'absolute'`,
 *      `left: 0`, `top: 0`), since it is moved by transform from there.
 *
 * The caret is placed from the text view's own caret rect, inside the same UI
 * update that draws the glyph, so it never trails the text.
 */
export default codegenNativeComponent<NativeProps>('CaretOverlayView');
