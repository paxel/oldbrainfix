package io.github.paxel.oldbrainfix

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * A few short texts kept for this phone only (obf-1192, ADR 0063), such
 * as the API key of Ask's provider: each sealed with AES-GCM under a key
 * of the Android Keystore, which never leaves the phone, in a file under
 * the app's no-backup folder, which Android's own backup leaves out. No
 * library; the app's Backups and sync never read them. A phone restored
 * from elsewhere has no such key, and what was sealed reads as none.
 */
object Secrets {
    const val CHANNEL = "io.github.paxel.oldbrainfix/secrets"

    private const val KEYSTORE = "AndroidKeyStore"
    private const val ALIAS = "oldbrainfix-secrets"
    private const val CIPHER = "AES/GCM/NoPadding"
    private const val IV_BYTES = 12
    private const val TAG_BITS = 128

    /** Whether [name] may name a secret: letters, digits, `-` and `_`. */
    fun validName(name: String): Boolean = name.isNotEmpty() && name.all { it.isLetterOrDigit() || it == '-' || it == '_' }

    /** [plain] sealed with [key]: the IV the cipher chose, then the text with its tag. */
    fun seal(key: SecretKey, plain: ByteArray): ByteArray {
        val cipher = Cipher.getInstance(CIPHER)
        cipher.init(Cipher.ENCRYPT_MODE, key)
        val iv = cipher.iv
        check(iv.size == IV_BYTES) { "unexpected IV size" }
        return iv + cipher.doFinal(plain)
    }

    /** What [seal] sealed with [key]; throws where it was not, or was changed since. */
    fun open(key: SecretKey, sealed: ByteArray): ByteArray {
        require(sealed.size > IV_BYTES) { "too short" }
        val cipher = Cipher.getInstance(CIPHER)
        cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(TAG_BITS, sealed.copyOfRange(0, IV_BYTES)))
        return cipher.doFinal(sealed, IV_BYTES, sealed.size - IV_BYTES)
    }

    /** The text kept as [name]; null for none, or one that cannot be opened. */
    fun read(context: Context, name: String): String? {
        val file = file(context, name)
        if (!file.isFile) return null
        return runCatching { String(open(key(), file.readBytes()), Charsets.UTF_8) }.getOrNull()
    }

    /** Keeps [value] as [name], or removes it for null; whether it was kept. */
    fun write(context: Context, name: String, value: String?): Boolean {
        val file = file(context, name)
        if (value == null) return !file.exists() || file.delete()
        return runCatching {
            file.parentFile?.mkdirs()
            val written = File(file.parentFile, "${file.name}.new")
            written.writeBytes(seal(key(), value.toByteArray(Charsets.UTF_8)))
            check(written.renameTo(file)) { "not renamed" }
        }.isSuccess
    }

    private fun file(context: Context, name: String): File {
        require(validName(name)) { "bad name" }
        return File(File(context.noBackupFilesDir, "secrets"), name)
    }

    /** The Keystore's key for the secrets, made the first time. */
    private fun key(): SecretKey {
        val store = KeyStore.getInstance(KEYSTORE).apply { load(null) }
        (store.getKey(ALIAS, null) as? SecretKey)?.let { return it }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE)
        generator.init(
            KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        return generator.generateKey()
    }
}
