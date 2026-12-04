package com.avg.cleaner

import android.accessibilityservice.AccessibilityService
import android.view.accessibility.AccessibilityEvent

/**
 * Optional Sleep Mode hook. It does not press force-stop. The user still confirms
 * each stop on the system App info screen. Enable it from system Accessibility settings.
 */
class CleanerAccessibilityService : AccessibilityService() {
    override fun onAccessibilityEvent(event: AccessibilityEvent?) = Unit

    override fun onInterrupt() = Unit
}
