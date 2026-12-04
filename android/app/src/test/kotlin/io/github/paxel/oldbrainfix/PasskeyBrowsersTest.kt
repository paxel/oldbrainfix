package io.github.paxel.oldbrainfix

import java.io.File
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The browsers whose origin the passkey provider believes (obf-1198):
 * Google's list of privileged apps in its own shape, as
 * CallingAppInfo.getOrigin reads it, with release signatures alone.
 */
class PasskeyBrowsersTest {
    private val apps = JSONObject(File("src/main/res/raw/passkey_browsers.json").readText()).getJSONArray("apps")

    @Test
    fun `every browser has a release signature and no other`() {
        assertTrue(apps.length() > 0)
        val fingerprint = Regex("^([0-9A-F]{2}:){31}[0-9A-F]{2}$")
        for (i in 0 until apps.length()) {
            val app = apps.getJSONObject(i)
            assertEquals("android", app.getString("type"))
            val info = app.getJSONObject("info")
            val name = info.getString("package_name")
            val signatures = info.getJSONArray("signatures")
            assertTrue(name, signatures.length() > 0)
            for (j in 0 until signatures.length()) {
                val signature = signatures.getJSONObject(j)
                assertEquals(name, "release", signature.getString("build"))
                assertTrue(name, fingerprint.matches(signature.getString("cert_fingerprint_sha256")))
            }
        }
    }

    @Test
    fun `Chrome and Firefox are on it`() {
        val names = (0 until apps.length()).map { apps.getJSONObject(it).getJSONObject("info").getString("package_name") }
        assertTrue(names.contains("com.android.chrome"))
        assertTrue(names.contains("org.mozilla.firefox"))
    }
}
