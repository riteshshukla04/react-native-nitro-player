package com.margelo.nitro.nitroplayer

import com.margelo.nitro.core.Callback
import com.margelo.nitro.core.invoke
import androidx.annotation.Keep
import com.facebook.proguard.annotations.DoNotStrip
import com.margelo.nitro.core.NullType
import com.margelo.nitro.core.Promise
import com.margelo.nitro.nitroplayer.equalizer.EqualizerCore

@DoNotStrip
@Keep
class HybridEqualizer : HybridEqualizerSpec() {
    private val core: EqualizerCore

    init {
        val context =
            NitroPlayerHost.applicationContext
                ?: throw IllegalStateException("The NitroUI Activity is not attached")
        core = EqualizerCore.getInstance(context)
        core.ensureInitialized()
    }

    // ── Sync reads ────────────────────────────────────────────────────────────
    override fun isEnabled(): Boolean = core.isEnabled()

    override fun getBandRange(): GainRange = core.getBandRange()

    override fun getPresets(): Array<EqualizerPreset> = core.getPresets()

    override fun getBuiltInPresets(): Array<EqualizerPreset> = core.getBuiltInPresets()

    override fun getCustomPresets(): Array<EqualizerPreset> = core.getCustomPresets()

    override fun getCurrentPresetName(): Variant_NullType_String {
        val name = core.getCurrentPresetName()
        return if (name != null) {
            Variant_NullType_String.create(name)
        } else {
            Variant_NullType_String.create(NullType.NULL)
        }
    }

    // ── Async mutations (per v2 spec) ─────────────────────────────────────────
    override fun setEnabled(enabled: Boolean): Promise<Unit> = Promise.async { core.setEnabled(enabled) }

    override fun getBands(): Promise<Array<EqualizerBand>> = Promise.async { core.getBands() }

    override fun setBandGain(
        bandIndex: Double,
        gainDb: Double,
    ): Promise<Unit> = Promise.async { core.setBandGain(bandIndex.toInt(), gainDb) }

    override fun setAllBandGains(gains: DoubleArray): Promise<Unit> = Promise.async { core.setAllBandGains(gains) }

    override fun applyPreset(presetName: String): Promise<Unit> = Promise.async { core.applyPreset(presetName) }

    override fun saveCustomPreset(name: String): Promise<Unit> = Promise.async { core.saveCustomPreset(name) }

    override fun deleteCustomPreset(name: String): Promise<Unit> = Promise.async { core.deleteCustomPreset(name) }

    override fun getState(): Promise<EqualizerState> = Promise.async { core.getState() }

    override fun reset(): Promise<Unit> = Promise.async { core.reset() }

    // ── Events ────────────────────────────────────────────────────────────────
    private val listenerIds = java.util.concurrent.CopyOnWriteArrayList<Pair<String, Long>>()

    override fun onEnabledChange(jsCallback: Callback<(enabled: Boolean) -> Unit>) {
        val callback: (Boolean) -> Unit = { enabled -> jsCallback(enabled) }
        listenerIds.add("enabled" to core.addOnEnabledChangeListener(callback))
    }

    override fun onBandChange(jsCallback: Callback<(bands: Array<EqualizerBand>) -> Unit>) {
        val callback: (Array<EqualizerBand>) -> Unit = { bands -> jsCallback(bands) }
        listenerIds.add("band" to core.addOnBandChangeListener(callback))
    }

    override fun onPresetChange(jsCallback: Callback<(presetName: Variant_NullType_String) -> Unit>) {
        val callback: (Variant_NullType_String?) -> Unit = { presetName -> jsCallback(presetName ?: Variant_NullType_String.create(NullType.NULL)) }
        listenerIds.add("preset" to core.addOnPresetChangeListener(callback))
    }

    override fun dispose() {
        super.dispose()
        listenerIds.forEach { (type, id) ->
            when (type) {
                "enabled" -> core.removeOnEnabledChangeListener(id)
                "band" -> core.removeOnBandChangeListener(id)
                "preset" -> core.removeOnPresetChangeListener(id)
            }
        }
        listenerIds.clear()
    }

    companion object : HybridEqualizerSpec.Companion {
        override fun constructor() = HybridEqualizer()
    }
}
