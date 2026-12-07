import pathlib
import tempfile
import unittest
import wave

from alarm_sound import SOUNDS, write

RAW = pathlib.Path(__file__).resolve().parent.parent / "android/app/src/main/res/raw"


class AlarmSoundTest(unittest.TestCase):
    def test_the_six_sounds_go_from_gentle_to_urgent(self):
        self.assertEqual(
            list(SOUNDS), ["chime", "bell", "marimba", "pulse", "rising", "urgent"]
        )
        self.assertEqual(SOUNDS["chime"][0], "obf_alarm.wav")
        for name, (file, _) in SOUNDS.items():
            if name != "chime":
                self.assertEqual(file, f"ring_{name}.wav")

    def test_each_committed_sound_is_what_the_script_writes(self):
        with tempfile.TemporaryDirectory() as tmp:
            for name, (file, sound) in SOUNDS.items():
                with self.subTest(name):
                    fresh = pathlib.Path(tmp) / file
                    write(fresh, sound)
                    self.assertEqual(fresh.read_bytes(), (RAW / file).read_bytes())

    def test_the_chime_is_written_by_default(self):
        with tempfile.TemporaryDirectory() as tmp:
            fresh = pathlib.Path(tmp) / "obf_alarm.wav"
            write(fresh)
            self.assertEqual(fresh.read_bytes(), (RAW / "obf_alarm.wav").read_bytes())

    def test_each_is_mono_16_bit_44100_hz_and_short(self):
        for name, (file, _) in SOUNDS.items():
            with self.subTest(name), wave.open(str(RAW / file), "rb") as sound:
                self.assertEqual(sound.getnchannels(), 1)
                self.assertEqual(sound.getsampwidth(), 2)
                self.assertEqual(sound.getframerate(), 44100)
                seconds = sound.getnframes() / sound.getframerate()
                self.assertGreaterEqual(seconds, 1.0)
                self.assertLess(seconds, 30)

    def test_the_chime_is_about_a_second(self):
        with wave.open(str(RAW / "obf_alarm.wav"), "rb") as sound:
            seconds = sound.getnframes() / sound.getframerate()
            self.assertAlmostEqual(seconds, 1.2, places=2)


if __name__ == "__main__":
    unittest.main()
