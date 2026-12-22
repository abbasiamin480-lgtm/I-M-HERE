"""Generates lightweight 100% offline 16-bit PCM WAV SFX for Lights Out: The Hunt."""
import math
import os
import random
import struct
import wave

SAMPLE_RATE = 22050
OUT_DIR = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")


def write_wav(filename: str, samples: list[float]) -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, filename)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        frames = b"".join(
            struct.pack("<h", max(-32767, min(32767, int(s * 32767))))
            for s in samples
        )
        wf.writeframes(frames)


def main() -> None:
    rng = random.Random(42)

    # 1. click.wav: crisp metallic UI click
    write_wav(
        "click.wav",
        [
            math.sin(2 * math.pi * 460 * i / SAMPLE_RATE) * math.exp(-i / 320) * 0.45
            for i in range(int(SAMPLE_RATE * 0.08))
        ],
    )

    # 2. lobby_drone.wav: eerie low horror drone (loopable 2.0s)
    drone_len = int(SAMPLE_RATE * 2.0)
    drone = []
    for i in range(drone_len):
        t = i / SAMPLE_RATE
        env = 0.8 + 0.2 * math.sin(2 * math.pi * 0.5 * t)
        val = (
            0.35 * math.sin(2 * math.pi * 55 * t)
            + 0.22 * math.sin(2 * math.pi * 57.5 * t)
            + 0.14 * math.sin(2 * math.pi * 110 * t)
        ) * env * 0.55
        drone.append(val)
    write_wav("lobby_drone.wav", drone)

    # 3. heartbeat.wav: lub-dub low-frequency pulse
    hb = []
    for i in range(int(SAMPLE_RATE * 0.75)):
        t = i / SAMPLE_RATE
        s1 = math.sin(2 * math.pi * 52 * t) * math.exp(-((t - 0.08) / 0.04) ** 2) * 0.78
        s2 = math.sin(2 * math.pi * 44 * t) * math.exp(-((t - 0.26) / 0.045) ** 2) * 0.60
        hb.append(s1 + s2)
    write_wav("heartbeat.wav", hb)

    # 4. monster_roar.wav: distorted sub-growl + sweep
    roar = []
    roar_len = int(SAMPLE_RATE * 1.1)
    for i in range(roar_len):
        t = i / SAMPLE_RATE
        env = math.sin(math.pi * min(1.0, t / 1.1)) ** 0.7
        freq = 92.0 - 38.0 * (t / 1.1)
        growl = math.tanh(
            2.4
            * (
                0.6 * math.sin(2 * math.pi * freq * t)
                + 0.4 * math.sin(2 * math.pi * (freq * 1.52) * t)
                + 0.25 * (rng.random() * 2 - 1)
            )
        )
        roar.append(growl * env * 0.55)
    write_wav("monster_roar.wav", roar)

    # 5. cage_alarm.wav: urgent dual-tone metallic alarm beep
    alarm = []
    for i in range(int(SAMPLE_RATE * 0.55)):
        t = i / SAMPLE_RATE
        gate = 1.0 if (int(t * 8) % 2 == 0) else 0.15
        val = (
            0.5 * math.sin(2 * math.pi * 880 * t)
            + 0.4 * math.sin(2 * math.pi * 932 * t)
        ) * gate * math.exp(-t * 1.5) * 0.45
        alarm.append(val)
    write_wav("cage_alarm.wav", alarm)

    # 6. fuse_spark.wav: electrical arc crackle + chime
    spark = []
    for i in range(int(SAMPLE_RATE * 0.5)):
        t = i / SAMPLE_RATE
        crackle = (rng.random() * 2 - 1) * math.exp(-t * 14.0) * 0.55
        hum = math.sin(2 * math.pi * 1240 * t) * math.exp(-t * 6.5) * 0.35
        spark.append(crackle + hum)
    write_wav("fuse_spark.wav", spark)

    # 7. victory_sting.wav: uplifting eerie dawn chord
    vic = []
    for i in range(int(SAMPLE_RATE * 1.2)):
        t = i / SAMPLE_RATE
        env = math.exp(-t * 1.8)
        val = (
            0.4 * math.sin(2 * math.pi * 261.63 * t)
            + 0.35 * math.sin(2 * math.pi * 329.63 * t)
            + 0.35 * math.sin(2 * math.pi * 392.00 * t)
            + 0.25 * math.sin(2 * math.pi * 523.25 * t)
        ) * env * 0.45
        vic.append(val)
    write_wav("victory_sting.wav", vic)

    # 8. defeat_sting.wav: dissonant horror chord
    defeat = []
    for i in range(int(SAMPLE_RATE * 1.1)):
        t = i / SAMPLE_RATE
        env = math.exp(-t * 1.7)
        val = (
            0.45 * math.sin(2 * math.pi * 110.0 * t)
            + 0.4 * math.sin(2 * math.pi * 116.54 * t)
            + 0.3 * math.sin(2 * math.pi * 233.08 * t)
        ) * env * 0.5
        defeat.append(val)
    write_wav("defeat_sting.wav", defeat)

    print("Generated audio assets:", sorted(os.listdir(OUT_DIR)))


if __name__ == "__main__":
    main()
