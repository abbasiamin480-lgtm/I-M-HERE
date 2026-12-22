"""Generates lightweight 100% offline 16-bit PCM WAV SFX for I'm here."""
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

    # 1. click.wav: eerie bone/metallic UI click
    click = []
    for i in range(int(SAMPLE_RATE * 0.09)):
        t = i / SAMPLE_RATE
        tone = (
            0.55 * math.sin(2 * math.pi * 380 * t)
            + 0.35 * math.sin(2 * math.pi * 760 * t)
            + 0.25 * math.sin(2 * math.pi * 115 * t)
        )
        click.append(tone * math.exp(-t * 48.0) * 0.48)
    write_wav("click.wav", click)

    # 2. door_slam.wav: heavy wooden creak into violent door slam
    door = []
    door_len = int(SAMPLE_RATE * 0.72)
    for i in range(door_len):
        t = i / SAMPLE_RATE
        if t < 0.26:
            # Eerie creak chirp before slam
            creak_f = 190.0 + 140.0 * math.sin(2 * math.pi * 9.0 * t)
            creak = math.tanh(2.0 * math.sin(2 * math.pi * creak_f * t))
            door.append(creak * (t / 0.26) * 0.32)
        else:
            dt = t - 0.26
            thud = math.sin(2 * math.pi * (68.0 - 25.0 * dt) * dt) * math.exp(-dt * 11.0)
            crack = (rng.random() * 2 - 1) * math.exp(-dt * 24.0) * 0.65
            door.append((thud * 0.8 + crack) * 0.75)
    write_wav("door_slam.wav", door)

    # 3. closet_creak.wav: slow eerie wooden wardrobe hinge creak
    closet = []
    closet_len = int(SAMPLE_RATE * 0.55)
    for i in range(closet_len):
        t = i / SAMPLE_RATE
        env = math.sin(math.pi * min(1.0, t / 0.55)) ** 0.8
        freq = 240.0 + 65.0 * math.sin(2 * math.pi * 4.5 * t) + 120.0 * t
        pulse = 0.5 + 0.5 * math.sin(2 * math.pi * 24.0 * t)
        val = math.tanh(2.2 * math.sin(2 * math.pi * freq * t)) * (0.45 + 0.55 * pulse)
        closet.append(val * env * 0.42)
    write_wav("closet_creak.wav", closet)

    # 4. lobby_drone.wav: eerie low horror drone (loopable 2.0s)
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

    # 5. heartbeat.wav: lub-dub low-frequency pulse
    hb = []
    for i in range(int(SAMPLE_RATE * 0.75)):
        t = i / SAMPLE_RATE
        s1 = math.sin(2 * math.pi * 52 * t) * math.exp(-((t - 0.08) / 0.04) ** 2) * 0.82
        s2 = math.sin(2 * math.pi * 44 * t) * math.exp(-((t - 0.26) / 0.045) ** 2) * 0.64
        hb.append(s1 + s2)
    write_wav("heartbeat.wav", hb)

    # 6. monster_breath.wav: loopable heavy raspy breathing + sub-growl (2.0s)
    breath = []
    breath_len = int(SAMPLE_RATE * 2.0)
    prev_noise = 0.0
    for i in range(breath_len):
        t = i / SAMPLE_RATE
        inhale = math.exp(-((t - 0.45) / 0.25) ** 2)
        exhale = math.exp(-((t - 1.30) / 0.36) ** 2)
        env = 0.12 + 0.88 * max(inhale, exhale)
        raw_n = rng.random() * 2 - 1
        prev_noise = 0.78 * prev_noise + 0.22 * raw_n
        sub_growl = math.tanh(
            2.2
            * (
                0.55 * math.sin(2 * math.pi * 46.0 * t)
                + 0.35 * math.sin(2 * math.pi * 69.0 * t)
            )
        )
        breath.append((prev_noise * 0.55 + sub_growl * 0.45) * env * 0.62)
    write_wav("monster_breath.wav", breath)

    # 7. monster_roar.wav: distorted sub-growl + sweep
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
        roar.append(growl * env * 0.58)
    write_wav("monster_roar.wav", roar)

    # 8. freeze_sting.wav: sudden horror screech + sub impact (5s freeze end / transform)
    fsting = []
    fsting_len = int(SAMPLE_RATE * 1.15)
    for i in range(fsting_len):
        t = i / SAMPLE_RATE
        env = math.exp(-t * 2.4)
        screech = (
            0.42 * math.sin(2 * math.pi * (620.0 + 40.0 * math.sin(t * 28.0)) * t)
            + 0.38 * math.sin(2 * math.pi * 658.0 * t)
            + 0.35 * math.sin(2 * math.pi * 55.0 * t)
        )
        impact = (rng.random() * 2 - 1) * math.exp(-t * 16.0) * 0.5
        fsting.append(math.tanh(1.6 * (screech * env + impact)) * 0.68)
    write_wav("freeze_sting.wav", fsting)

    # 9. catch_sting.wav: violent dissonant stab on survivor catch
    csting = []
    csting_len = int(SAMPLE_RATE * 0.9)
    for i in range(csting_len):
        t = i / SAMPLE_RATE
        env = math.exp(-t * 3.1)
        stab = (
            0.5 * math.sin(2 * math.pi * 138.59 * t)
            + 0.45 * math.sin(2 * math.pi * 146.83 * t)
            + 0.40 * math.sin(2 * math.pi * 415.30 * t)
            + 0.30 * math.sin(2 * math.pi * 440.00 * t)
        )
        hit = math.sin(2 * math.pi * 52.0 * t) * math.exp(-t * 9.0) * 0.7
        csting.append(math.tanh(1.8 * (stab * env + hit)) * 0.68)
    write_wav("catch_sting.wav", csting)

    # 10. cage_alarm.wav: urgent dual-tone metallic alarm beep
    alarm = []
    for i in range(int(SAMPLE_RATE * 0.55)):
        t = i / SAMPLE_RATE
        gate = 1.0 if (int(t * 8) % 2 == 0) else 0.15
        val = (
            0.5 * math.sin(2 * math.pi * 880 * t)
            + 0.4 * math.sin(2 * math.pi * 932 * t)
        ) * gate * math.exp(-t * 1.5) * 0.48
        alarm.append(val)
    write_wav("cage_alarm.wav", alarm)

    # 11. fuse_spark.wav: electrical arc crackle + chime
    spark = []
    for i in range(int(SAMPLE_RATE * 0.5)):
        t = i / SAMPLE_RATE
        crackle = (rng.random() * 2 - 1) * math.exp(-t * 14.0) * 0.55
        hum = math.sin(2 * math.pi * 1240 * t) * math.exp(-t * 6.5) * 0.35
        spark.append(crackle + hum)
    write_wav("fuse_spark.wav", spark)

    # 12. victory_sting.wav: uplifting eerie dawn chord
    vic = []
    for i in range(int(SAMPLE_RATE * 1.2)):
        t = i / SAMPLE_RATE
        env = math.exp(-t * 1.8)
        val = (
            0.4 * math.sin(2 * math.pi * 261.63 * t)
            + 0.35 * math.sin(2 * math.pi * 329.63 * t)
            + 0.35 * math.sin(2 * math.pi * 392.00 * t)
            + 0.25 * math.sin(2 * math.pi * 523.25 * t)
        ) * env * 0.48
        vic.append(val)
    write_wav("victory_sting.wav", vic)

    # 13. defeat_sting.wav: dissonant horror chord
    defeat = []
    for i in range(int(SAMPLE_RATE * 1.1)):
        t = i / SAMPLE_RATE
        env = math.exp(-t * 1.7)
        val = (
            0.45 * math.sin(2 * math.pi * 110.0 * t)
            + 0.4 * math.sin(2 * math.pi * 116.54 * t)
            + 0.3 * math.sin(2 * math.pi * 233.08 * t)
        ) * env * 0.52
        defeat.append(val)
    write_wav("defeat_sting.wav", defeat)

    print("Generated audio assets:", sorted(os.listdir(OUT_DIR)))


if __name__ == "__main__":
    main()
