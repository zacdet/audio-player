package io.github.zacdet.audioplayer

import android.app.Application
import android.content.Context

class LauscherApp : Application() {
    /** Gilt für den ganzen Prozess: Oberfläche und Wiedergabedienst teilen sich denselben Zustand. */
    val zustand: Zustand by lazy { Zustand(this) }
}

val Context.zustand: Zustand get() = (applicationContext as LauscherApp).zustand
