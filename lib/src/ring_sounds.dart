import 'dart:typed_data';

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

/// [ms] as minutes and seconds, `0:04` (obf-1258): whole seconds, never
/// more than it lasts, a sound shorter than a second as `0:01`, as the
/// desktop says it.
String ownSoundLength(int ms) {
  final seconds = ms > 0 ? (ms ~/ 1000 < 1 ? 1 : ms ~/ 1000) : 0;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

/// A sound of one's own as its choice shows it (obf-1258): the name of
/// the file picked, a long one cut, or "Recording", and how long it lasts
/// where that is known, `Pills.m4a · 0:04`.
String ownSoundLabel(AppLocalizations t, String? name, int? ms) {
  final shown = switch (name) {
    final n? when n.runes.length > 40 =>
      '${String.fromCharCodes(n.runes.take(39))}…',
    final n? => n,
    null => t.ringOwnRecording,
  };
  return ms == null ? shown : '$shown · ${ownSoundLength(ms)}';
}

/// What picking or recording a sound of one's own came to (obf-1258),
/// once the platform converted it.
sealed class OwnSoundAnswer {
  const OwnSoundAnswer();
}

/// A sound converted: AAC in `.m4a`, [ms] long, picked as the file [name]
/// or recorded without one.
class OwnSoundMade extends OwnSoundAnswer {
  final Uint8List bytes;
  final int ms;
  final String? name;

  const OwnSoundMade(this.bytes, {required this.ms, this.name});
}

/// A sound refused: it lasts [ms], 30 seconds or more.
class OwnSoundTooLong extends OwnSoundAnswer {
  final int ms;

  const OwnSoundTooLong(this.ms);
}

/// A file or recording without a sound the platform plays.
class OwnSoundNoSound extends OwnSoundAnswer {
  const OwnSoundNoSound();
}
