package com.caretoverlay

import android.content.Context
import android.text.Editable
import android.text.TextWatcher
import android.view.View
import android.view.ViewGroup
import android.view.ViewTreeObserver
import android.widget.EditText
import com.facebook.react.views.view.ReactViewGroup

/**
 * Places its last child at the caret of the first [EditText] found in its first
 * child, reading the position from the same [android.text.Layout] that just drew
 * the text — so composition, wrapping and bidi are already accounted for.
 */
class CaretOverlayView(context: Context) : ReactViewGroup(context) {
  private var enabled = true
  private var editText: EditText? = null

  private val textWatcher =
    object : TextWatcher {
      override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) = Unit

      override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) = Unit

      // Runs inside the same edit pass that the field is about to draw from.
      override fun afterTextChanged(s: Editable?) = positionCaret()
    }

  // Selection moves with no text change — taps, arrow keys, the handle — and
  // scrolling moves the caret without either.
  private val preDrawListener =
    ViewTreeObserver.OnPreDrawListener {
      positionCaret()
      true
    }

  fun setEnabledOverlay(value: Boolean) {
    if (enabled == value) return
    enabled = value
    if (value) attachIfNeeded() else detach()
  }

  override fun onAttachedToWindow() {
    super.onAttachedToWindow()
    viewTreeObserver.addOnPreDrawListener(preDrawListener)
    attachIfNeeded()
  }

  override fun onDetachedFromWindow() {
    viewTreeObserver.removeOnPreDrawListener(preDrawListener)
    detach()
    super.onDetachedFromWindow()
  }

  override fun onLayout(changed: Boolean, left: Int, top: Int, right: Int, bottom: Int) {
    super.onLayout(changed, left, top, right, bottom)
    attachIfNeeded()
    positionCaret()
  }

  private fun attachIfNeeded() {
    if (!enabled || editText != null || childCount == 0) return
    val found = findEditText(getChildAt(0)) ?: return
    editText = found
    found.addTextChangedListener(textWatcher)
    positionCaret()
  }

  private fun detach() {
    editText?.removeTextChangedListener(textWatcher)
    editText = null
  }

  private fun findEditText(view: View): EditText? {
    if (view is EditText) return view
    if (view !is ViewGroup) return null
    for (index in 0 until view.childCount) {
      findEditText(view.getChildAt(index))?.let { return it }
    }
    return null
  }

  private fun caretChild(): View? = if (childCount >= 2) getChildAt(childCount - 1) else null

  private fun positionCaret() {
    if (!enabled) return
    val caret = caretChild() ?: return
    val field = editText ?: return
    val layout = field.layout ?: return

    val offset = field.selectionStart.coerceIn(0, field.text?.length ?: 0)
    val line = layout.getLineForOffset(offset)

    // Field-local coordinates: the layout is drawn inside the padding and moves
    // with the field's own scroll.
    val xInField =
      layout.getPrimaryHorizontal(offset) + field.totalPaddingLeft - field.scrollX
    val lineTop = layout.getLineTop(line) + field.totalPaddingTop - field.scrollY
    val lineHeight = layout.getLineBottom(line) - layout.getLineTop(line)

    // The field can sit any number of wrappers deep inside the overlay.
    var node: View = field
    var dx = 0f
    var dy = 0f
    while (node !== this) {
      dx += node.left
      dy += node.top
      node = node.parent as? View ?: break
    }

    // The caret is laid out at the overlay's origin and moved from there, and
    // its own height wins so the design can draw a taller bar than the line.
    val caretHeight = if (caret.height > 0) caret.height else lineHeight
    caret.translationX = xInField + dx
    caret.translationY = lineTop + dy + (lineHeight - caretHeight) / 2f
  }
}
