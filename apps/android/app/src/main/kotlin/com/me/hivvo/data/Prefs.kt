package com.me.hivvo.data

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map

private val Context.dataStore: DataStore<Preferences> by preferencesDataStore(name = "hivvo")

/** Appearance + language choices, stored on the device only. */
data class Settings(
    val theme: String = THEME_SYSTEM,
    val language: String = LANG_SYSTEM,
    val accent: Int = DEFAULT_ACCENT,
    val chatBackground: String = BG_GLOW,
    /** Hide adult/sensitive link previews until tapped. */
    val blurSensitive: Boolean = true,
    /** Block known ad/tracker hosts inside embedded players. */
    val blockAds: Boolean = true,
) {
    companion object {
        const val THEME_SYSTEM = "system"
        const val THEME_DARK = "dark"
        const val THEME_LIGHT = "light"

        const val LANG_SYSTEM = "system"
        const val LANG_AR = "ar"
        const val LANG_EN = "en"

        const val BG_GLOW = "glow"
        const val BG_PLAIN = "plain"
        const val BG_HIVE = "hive"
        const val BG_AURORA = "aurora"
        const val BG_SUNSET = "sunset"
        const val BG_FOREST = "forest"

        /** Hivvo turquoise (ARGB). */
        const val DEFAULT_ACCENT: Int = 0xFF19D3C5.toInt()
    }
}

data class Session(val token: String, val userId: String, val username: String)

/** Token + settings live in DataStore. There is deliberately no message cache. */
class Prefs(private val context: Context) {
    private val tokenKey = stringPreferencesKey("token")
    private val userIdKey = stringPreferencesKey("user_id")
    private val usernameKey = stringPreferencesKey("username")
    private val themeKey = stringPreferencesKey("theme")
    private val languageKey = stringPreferencesKey("language")
    private val accentKey = intPreferencesKey("accent")
    private val backgroundKey = stringPreferencesKey("chat_background")
    private val blurKey = booleanPreferencesKey("blur_sensitive")
    private val adsKey = booleanPreferencesKey("block_ads")

    val settings: Flow<Settings> = context.dataStore.data.map { p ->
        Settings(
            theme = p[themeKey] ?: Settings.THEME_SYSTEM,
            language = p[languageKey] ?: Settings.LANG_SYSTEM,
            accent = p[accentKey] ?: Settings.DEFAULT_ACCENT,
            chatBackground = p[backgroundKey] ?: Settings.BG_GLOW,
            blurSensitive = p[blurKey] ?: true,
            blockAds = p[adsKey] ?: true,
        )
    }

    suspend fun loadSession(): Session? {
        val p = context.dataStore.data.first()
        val token = p[tokenKey] ?: return null
        val id = p[userIdKey] ?: return null
        val name = p[usernameKey] ?: return null
        return Session(token, id, name)
    }

    suspend fun saveSession(session: Session) {
        context.dataStore.edit {
            it[tokenKey] = session.token
            it[userIdKey] = session.userId
            it[usernameKey] = session.username
        }
    }

    suspend fun clearSession() {
        context.dataStore.edit {
            it.remove(tokenKey)
            it.remove(userIdKey)
            it.remove(usernameKey)
        }
    }

    suspend fun setTheme(value: String) = context.dataStore.edit { it[themeKey] = value }
    suspend fun setLanguage(value: String) = context.dataStore.edit { it[languageKey] = value }
    suspend fun setAccent(value: Int) = context.dataStore.edit { it[accentKey] = value }
    suspend fun setChatBackground(value: String) = context.dataStore.edit { it[backgroundKey] = value }
    suspend fun setBlurSensitive(value: Boolean) = context.dataStore.edit { it[blurKey] = value }
    suspend fun setBlockAds(value: Boolean) = context.dataStore.edit { it[adsKey] = value }
}
