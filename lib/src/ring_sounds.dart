import '../l10n/app_localizations.dart';

/// The words for the shipped sound [name] (obf-1256, one of the core's
/// `shippedSounds`); a name not known here as stored.
String shippedSoundName(AppLocalizations t, String name) => switch (name) {
  'chime' => t.ringSoundChime,
  'bell' => t.ringSoundBell,
  'marimba' => t.ringSoundMarimba,
  'pulse' => t.ringSoundPulse,
  'rising' => t.ringSoundRising,
  'urgent' => t.ringSoundUrgent,
  _ => name,
};
