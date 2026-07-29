import {UIManager} from 'react-native';

export type {NativeProps as CaretOverlayViewProps} from './CaretOverlayViewNativeComponent';
export {default as CaretOverlayView} from './CaretOverlayViewNativeComponent';

/**
 * False when the app is running a binary built before this package was linked —
 * which is what a JS-only over-the-air update lands on. Callers are expected to
 * keep whatever caret they had for that case.
 *
 * `getViewManagerConfig` is not the check to use: on the New Architecture it
 * soft-errors and returns null unless the ViewConfig interop layer is on.
 */
export const isCaretOverlaySupported =
  UIManager.hasViewManagerConfig('CaretOverlayView');
