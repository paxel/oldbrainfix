# A forgotten PIN is reset only with the Backups' passphrase or recovery key

Whoever forgot the phone's PIN and had not switched on biometrics was locked out of the app on that phone for good (obf-1427, #773). "Forgot PIN?" now stands beside every field that asks for the PIN. It takes the passphrase of the person's Backups or the recovery key of the Recovery Sheet (ADR 0016), and then a new PIN is chosen. The PIN opens the App Lock and the Area Locks, so the way back does too.

## How it is checked

- The Device holds the backup key and its copy sealed with the passphrase's key. The recovery key typed or scanned must be the key held; the passphrase must open the sealed copy. No Backup file and no network are needed.
- A passphrase or key from before Backups were set up again does not count.
- Nothing else changes: the log, the Backups and the biometrics switch stay as they are. Giving up at the new PIN leaves the old one and the lock.

## What guards it

- Setting Backups up and handing out the Recovery Sheet on the phone ask for the PIN or biometrics first, once a PIN is set. Without that, whoever holds the open app could make a passphrase, or print the sheet, and open every locked Area with it.
- Syncing with a code, shown or typed, asks for the PIN as well: a Device paired as one's own gets the backup key, and every Note of the locked Areas. Sending a bundle file asks too, for the Notes' sake; it carries no key. Inviting another person to an Area does not ask, as it sends neither.
- Naming a Legacy Contact and printing or sharing a Legacy Sheet ask too: together they open a copy with every lock (ADR 0066).
- A right passphrase or key counts once, for the new PIN asked right then. Coming back to the app after the re-lock time empties every field for a PIN, the passphrase and the key, and takes away the New PIN dialog and the page with the Device's pair code, which stops hosting, so a phone put down halfway lets nobody in. A page over them, such as an alarm or Capture, stays. Only a key the camera reads is filled in after that, however long the photo took.
- While no Backups are set up, the app says so where a PIN is chosen and under App Lock in the Settings, with the way to set them up. Saving the PIN works anyway.

## Considered Options

- The phone's own screen lock (rejected by the user: whoever knows the phone's code would get in, which is what the PIN is there to prevent).
- The screen lock after a day's wait with a notification (rejected, for the same reason).
- Erasing the Notes from the lock screen when neither is known (rejected: reinstalling does the same, and a delete button on a lock screen is one more way to lose Notes).
- Requiring Backups before a PIN can be set (rejected: nobody is made to choose a passphrase to lock the app).

## Consequences

- Without Backups a forgotten PIN still has no way back; the app says it in time.
- The desktop has no App Lock, so it needs none of this. A passphrase set there is the phone's too, once they sync.
