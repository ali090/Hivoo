package com.me.hivvo

import android.app.Application
import com.me.hivvo.data.BlocklistUpdater
import com.me.hivvo.data.HivvoApi
import com.me.hivvo.data.ImageLoader
import com.me.hivvo.data.Prefs
import com.me.hivvo.data.createHttpClient
import org.koin.android.ext.koin.androidContext
import org.koin.core.context.startKoin
import org.koin.dsl.module

val appModule = module {
    single { SessionHolder() }
    single { Prefs(get()) }
    single {
        val holder = get<SessionHolder>()
        HivvoApi(createHttpClient(), BuildConfig.API_BASE) { holder.token }
    }
    single { ImageLoader(get<HivvoApi>().client) }
    single { BlocklistUpdater(get(), get<HivvoApi>().client) }
    single { AppController(get(), get(), get(), get(), get()) }
}

class HivvoApp : Application() {
    override fun onCreate() {
        super.onCreate()
        startKoin {
            androidContext(this@HivvoApp)
            modules(appModule)
        }
    }
}
