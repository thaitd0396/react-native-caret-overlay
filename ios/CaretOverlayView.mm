#import "CaretOverlayView.h"

#import <objc/runtime.h>
#import <react/renderer/components/CaretOverlaySpec/ComponentDescriptors.h>
#import <react/renderer/components/CaretOverlaySpec/EventEmitters.h>
#import <react/renderer/components/CaretOverlaySpec/Props.h>
#import <react/renderer/components/CaretOverlaySpec/RCTComponentViewHelpers.h>

#if __has_include(<React/RCTFabricComponentsPlugins.h>)
#import <React/RCTFabricComponentsPlugins.h>
#else
#import "RCTFabricComponentsPlugins.h"
#endif

using namespace facebook::react;

static void *kContentOffsetContext = &kContentOffsetContext;

@interface CaretOverlayView () <RCTCaretOverlayViewViewProtocol>
@end

@implementation CaretOverlayView {
  // Children in mount order. The last one is the caret, the rest hold the field.
  NSMutableArray<UIView *> *_children;
  UIView *_fieldContainer;
  UIView *_caretContainer;
  __weak UITextView *_textView;
  CADisplayLink *_selectionDisplayLink;
  BOOL _enabled;
  CGPoint _caretTranslation;
}

+ (ComponentDescriptorProvider)componentDescriptorProvider
{
  return concreteComponentDescriptorProvider<CaretOverlayViewComponentDescriptor>();
}

- (instancetype)initWithFrame:(CGRect)frame
{
  if (self = [super initWithFrame:frame]) {
    static const auto defaultProps = std::make_shared<const CaretOverlayViewProps>();
    _props = defaultProps;
    _children = [NSMutableArray new];
    _fieldContainer = [UIView new];
    _caretContainer = [UIView new];
    _fieldContainer.clipsToBounds = NO;
    _caretContainer.clipsToBounds = NO;
    _caretContainer.userInteractionEnabled = NO;
    [self addSubview:_fieldContainer];
    [self addSubview:_caretContainer];
    _enabled = YES;
    _caretTranslation = CGPointZero;
  }
  return self;
}

- (void)dealloc
{
  [self detachFromTextView];
}

- (void)updateProps:(Props::Shared const &)props oldProps:(Props::Shared const &)oldProps
{
  const auto &newViewProps = *std::static_pointer_cast<CaretOverlayViewProps const>(props);
  BOOL enabled = newViewProps.enabled;
  if (enabled != _enabled) {
    _enabled = enabled;
    if (enabled) {
      [self attachToTextViewIfNeeded];
      [self positionCaret];
    } else {
      [self detachFromTextView];
    }
  }
  [super updateProps:props oldProps:oldProps];
}

#pragma mark - Children

- (void)mountChildComponentView:(UIView<RCTComponentViewProtocol> *)childComponentView index:(NSInteger)index
{
  if (index <= (NSInteger)_children.count) {
    [_children insertObject:childComponentView atIndex:index];
  } else {
    [_children addObject:childComponentView];
  }
  UIView *container = index == 0 ? _fieldContainer : _caretContainer;
  [container addSubview:childComponentView];
  // The field's own view tree is built child-first, so the text view usually
  // only shows up once a later child has mounted.
  [self attachToTextViewIfNeeded];
}

- (void)unmountChildComponentView:(UIView<RCTComponentViewProtocol> *)childComponentView index:(NSInteger)index
{
  [_children removeObject:childComponentView];
  [childComponentView removeFromSuperview];
  if (_textView != nil && ![_textView isDescendantOfView:self]) {
    [self detachFromTextView];
  }
}

- (void)prepareForRecycle
{
  [self detachFromTextView];
  [_children removeAllObjects];
  [super prepareForRecycle];
}

- (nullable UIView *)caretView
{
  return _children.count >= 2 ? _children.lastObject : nil;
}

#pragma mark - Text view

- (nullable UITextView *)findTextViewIn:(UIView *)view
{
  // RN's backing view for a multiline TextInput is a UITextView subclass.
  if ([view isKindOfClass:[UITextView class]]) {
    return (UITextView *)view;
  }
  for (UIView *subview in view.subviews) {
    UITextView *found = [self findTextViewIn:subview];
    if (found != nil) {
      return found;
    }
  }
  return nil;
}

- (void)attachToTextViewIfNeeded
{
  if (!_enabled || _textView != nil || _children.count == 0) {
    return;
  }
  UITextView *textView = [self findTextViewIn:_children.firstObject];
  if (textView == nil) {
    return;
  }
  _textView = textView;

  // Public notifications, so the field keeps whatever delegate React Native
  // installed on it — nothing here is proxied or swizzled.
  NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
  [center addObserver:self
             selector:@selector(handleTextViewChange:)
                 name:UITextViewTextDidChangeNotification
               object:textView];
  [center addObserver:self
             selector:@selector(handleTextViewBeginEditing:)
                 name:UITextViewTextDidBeginEditingNotification
               object:textView];
  [center addObserver:self
             selector:@selector(handleTextViewEndEditing:)
                 name:UITextViewTextDidEndEditingNotification
               object:textView];
  // A UITextView is a scroll view: dragging its text moves the caret without
  // any text or selection change to report it.
  [textView addObserver:self
             forKeyPath:@"contentOffset"
                options:NSKeyValueObservingOptionNew
                context:kContentOffsetContext];

  if (textView.isFirstResponder) {
    [self startTrackingSelection];
  }
  [self positionCaret];
}

- (void)detachFromTextView
{
  UITextView *textView = _textView;
  if (textView == nil) {
    return;
  }
  _textView = nil;
  [self stopTrackingSelection];
  [[NSNotificationCenter defaultCenter] removeObserver:self name:UITextViewTextDidChangeNotification object:textView];
  [[NSNotificationCenter defaultCenter] removeObserver:self name:UITextViewTextDidBeginEditingNotification object:textView];
  [[NSNotificationCenter defaultCenter] removeObserver:self name:UITextViewTextDidEndEditingNotification object:textView];
  @try {
    [textView removeObserver:self forKeyPath:@"contentOffset" context:kContentOffsetContext];
  } @catch (NSException *exception) {
    // Never registered, or torn down already. Nothing to undo either way.
  }
}

- (void)handleTextViewChange:(NSNotification *)notification
{
  [self positionCaret];
}

- (void)handleTextViewBeginEditing:(NSNotification *)notification
{
  [self startTrackingSelection];
  [self positionCaret];
}

- (void)handleTextViewEndEditing:(NSNotification *)notification
{
  [self stopTrackingSelection];
  [self positionCaret];
}

// UITextView exposes selection changes through its delegate only. React Native
// owns that delegate, so observe the rendered caret while editing instead of
// proxying or replacing it. positionCaret is idempotent and only writes when
// the transform actually changed.
- (void)startTrackingSelection
{
  if (_selectionDisplayLink != nil) {
    return;
  }
  _selectionDisplayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(positionCaret)];
  [_selectionDisplayLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)stopTrackingSelection
{
  [_selectionDisplayLink invalidate];
  _selectionDisplayLink = nil;
}

- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary *)change
                       context:(void *)context
{
  if (context == kContentOffsetContext) {
    [self positionCaret];
    return;
  }
  [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
}

#pragma mark - Positioning

- (void)layoutSubviews
{
  [super layoutSubviews];
  _fieldContainer.transform = CGAffineTransformIdentity;
  _caretContainer.transform = CGAffineTransformIdentity;
  _fieldContainer.frame = self.bounds;
  _caretContainer.frame = self.bounds;
  [self attachToTextViewIfNeeded];
  [self positionCaret];
  [self applyCaretPosition];
}

- (void)applyCaretPosition
{
  CGAffineTransform transform =
      CGAffineTransformMakeTranslation(_caretTranslation.x, _caretTranslation.y);
  if (!CGAffineTransformEqualToTransform(_caretContainer.transform, transform)) {
    _caretContainer.transform = transform;
  }
}

- (CGRect)visibleCaretRectForTextView:(UITextView *)textView position:(UITextPosition *)position
{
  // RCTUITextView implements caretHidden by making caretRectForPosition:
  // return CGRectZero. Invoke UITextView's implementation directly so the
  // query does not toggle caretHidden and disturb UIKit's loupe/selection
  // state during a long press.
  SEL selector = @selector(caretRectForPosition:);
  IMP implementation = class_getMethodImplementation(UITextView.class, selector);
  using CaretRectImplementation = CGRect (*)(id, SEL, UITextPosition *);
  return ((CaretRectImplementation)implementation)(textView, selector, position);
}

- (BOOL)isTextInteractionActive:(UITextView *)textView
{
  for (UIGestureRecognizer *recognizer in textView.gestureRecognizers) {
    if (recognizer.state == UIGestureRecognizerStateBegan ||
        recognizer.state == UIGestureRecognizerStateChanged) {
      return YES;
    }
  }
  return NO;
}

- (void)positionCaret
{
  UIView *caret = [self caretView];
  UITextView *textView = _textView;
  if (!_enabled || caret == nil || textView == nil) {
    return;
  }
  // UIKit's loupe already renders the system caret. Hide the custom sibling
  // while a long-press or selection drag is active so the magnified snapshot
  // contains exactly one caret.
  _caretContainer.hidden = [self isTextInteractionActive:textView];

  UITextPosition *position = textView.selectedTextRange.start;
  if (position == nil) {
    return;
  }

  // The rect the system itself would draw the caret in: the same layout that
  // just drew the glyphs, so composition, wrapping and bidi are already right.
  CGRect caretRect = [self visibleCaretRectForTextView:textView position:position];
  if (CGRectIsNull(caretRect) || CGRectIsInfinite(caretRect)) {
    return;
  }
  CGRect inOverlay = [self convertRect:caretRect fromView:textView];

  // Its own height wins over the system caret's, which is what lets the design
  // draw a taller bar.
  CGFloat height = CGRectGetHeight(caret.bounds) > 0 ? CGRectGetHeight(caret.bounds) : CGRectGetHeight(inOverlay);
  CGFloat x = CGRectGetMinX(inOverlay);
  CGFloat y = CGRectGetMidY(inOverlay) - height / 2;

  // Move a native-owned container instead of the React child. Fabric is free
  // to commit layout and transforms to that child without resetting this
  // position.
  _caretTranslation = CGPointMake(x, y);
  [self applyCaretPosition];
}

@end

Class<RCTComponentViewProtocol> CaretOverlayViewCls(void)
{
  return CaretOverlayView.class;
}
