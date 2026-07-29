package com.caretoverlay

import com.facebook.react.module.annotations.ReactModule
import com.facebook.react.uimanager.ThemedReactContext
import com.facebook.react.uimanager.ViewGroupManager
import com.facebook.react.uimanager.ViewManagerDelegate
import com.facebook.react.viewmanagers.CaretOverlayViewManagerDelegate
import com.facebook.react.viewmanagers.CaretOverlayViewManagerInterface

@ReactModule(name = CaretOverlayViewManager.NAME)
class CaretOverlayViewManager :
  ViewGroupManager<CaretOverlayView>(), CaretOverlayViewManagerInterface<CaretOverlayView> {
  private val delegate: ViewManagerDelegate<CaretOverlayView> = CaretOverlayViewManagerDelegate(this)

  override fun getDelegate(): ViewManagerDelegate<CaretOverlayView> = delegate

  override fun getName(): String = NAME

  public override fun createViewInstance(context: ThemedReactContext): CaretOverlayView =
    CaretOverlayView(context)

  override fun setEnabled(view: CaretOverlayView?, enabled: Boolean) {
    view?.setEnabledOverlay(enabled)
  }

  companion object {
    const val NAME = "CaretOverlayView"
  }
}
