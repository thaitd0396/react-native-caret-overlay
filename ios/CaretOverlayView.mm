#import "CaretOverlayView.h"

#import <react/renderer/components/CaretOverlaySpec/ComponentDescriptors.h>
#import <react/renderer/components/CaretOverlaySpec/EventEmitters.h>
#import <react/renderer/components/CaretOverlaySpec/Props.h>
#import <react/renderer/components/CaretOverlaySpec/RCTComponentViewHelpers.h>

#import "RCTFabricComponentsPlugins.h"

using namespace facebook::react;

static void *kContentOffsetContext = &kContentOffsetContext;

@interface CaretOverlayView () <RCTCaretOverlayViewViewProtocol>
@end

@implementation CaretOverlayView {
  // Children in mount order. The last one is the caret, the rest hold the field.
  NSMutableArray<UIView *> *_children;
  __weak UITextView *_textView;
  CADisplayLink *_selectionDisplayLink;
  BOOL _enabled;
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
    _enabled = YES;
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
  [super mountChildComponentView:childComponentView index:index];
  if (index <= (NSInteger)_children.count) {
    [_children insertObject:childComponentView atIndex:index];
  } else {
    [_children addObject:childComponentView];
  }
  // The field's own view tree is built child-first, so the text view usually
  // only shows up once a later child has mounted.
  [self attachToTextViewIfNeeded];
}

- (void)unmountChildComponentView:(UIView<RCTComponentViewProtocol> *)childComponentView index:(NSInteger)index
{
  [_children removeObject:childComponentView];
  if (_textView != nil && ![_textView isDescendantOfView:self]) {
    [self detachFromTextView];
  }
  [super unmountChildComponentView:childComponentView index:index];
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
  [self attachToTextViewIfNeeded];
  [self positionCaret];
}

- (void)positionCaret
{
  UIView *caret = [self caretView];
  UITextView *textView = _textView;
  if (!_enabled || caret == nil || textView == nil) {
    return;
  }
  UITextPosition *position = textView.selectedTextRange.start;
  if (position == nil) {
    return;
  }

  // The rect the system itself would draw the caret in: the same layout that
  // just drew the glyphs, so composition, wrapping and bidi are already right.
  CGRect caretRect = [textView caretRectForPosition:position];
  if (CGRectIsNull(caretRect) || CGRectIsInfinite(caretRect)) {
    return;
  }
  CGRect inOverlay = [self convertRect:caretRect fromView:textView];

  // The caret is laid out at the overlay's origin and moved from there, so the
  // translation is the target itself. Its own height wins over the system
  // caret's, which is what lets the design draw a taller bar.
  CGFloat height = CGRectGetHeight(caret.bounds) > 0 ? CGRectGetHeight(caret.bounds) : CGRectGetHeight(inOverlay);
  CGFloat x = CGRectGetMinX(inOverlay);
  CGFloat y = CGRectGetMidY(inOverlay) - height / 2;

  CGAffineTransform transform = CGAffineTransformMakeTranslation(x, y);
  if (!CGAffineTransformEqualToTransform(caret.transform, transform)) {
    caret.transform = transform;
  }
}

@end

Class<RCTComponentViewProtocol> CaretOverlayViewCls(void)
{
  return CaretOverlayView.class;
}
