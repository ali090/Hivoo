package com.me.hivvo

import android.content.Context
import android.net.Uri
import android.view.Gravity
import android.view.View
import android.widget.FrameLayout
import android.widget.MediaController
import android.widget.VideoView
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

class NativeVideoViewFactory : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val url = (args as? Map<*, *>)?.get("url") as? String ?: ""
        return NativeVideoView(context, url)
    }
}

/** Direct video file in the system VideoView: no ads, loops, with the standard controls. */
class NativeVideoView(context: Context, url: String) : PlatformView {
    private val root = FrameLayout(context)
    private val video = VideoView(context)

    init {
        root.setBackgroundColor(android.graphics.Color.BLACK)
        root.addView(
            video,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT,
                Gravity.CENTER,
            ),
        )
        val controls = MediaController(context)
        controls.setAnchorView(video)
        video.setMediaController(controls)
        video.setVideoURI(Uri.parse(url))
        video.setOnPreparedListener { player ->
            player.isLooping = true
            video.start()
        }
    }

    override fun getView(): View = root

    override fun dispose() {
        video.stopPlayback()
    }
}
