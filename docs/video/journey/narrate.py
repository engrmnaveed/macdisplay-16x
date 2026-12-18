# Interim, until the video tool can call Ollama itself: speaks every "say" line of a scene list with
# phonon through Ollama, applying the list's "pronounce" lines, into FOLDER/01.wav, 02.wav and on.
# python3 -I narrate.py SCENES FOLDER [MODEL]
import os, subprocess, sys

scenes, folder = sys.argv[1], sys.argv[2]
model = sys.argv[3] if len(sys.argv) > 3 else "phonon:31m-en"
pronounce, lines = [], []
for raw in open(scenes, encoding="utf-8"):
    line = raw.strip()
    if "  #" in line:
        line = line[: line.index("  #")].strip()
    if not line or line.startswith("#"):
        continue
    key, _, rest = line.partition(" ")
    if key == "pronounce":
        written, _, said = rest.partition(" = ")
        pronounce.append((written, said))
    elif key == "say":
        lines.append(rest)
os.makedirs(folder, exist_ok=True)
for number, text in enumerate(lines, 1):
    spoken = text.replace("*", "")
    for written, said in pronounce:
        spoken = spoken.replace(written, said)
    out = os.path.join(folder, f"{number:02d}.wav")
    txt = os.path.join(folder, f"{number:02d}.txt")
    if os.path.exists(out) and os.path.exists(txt) and open(txt, encoding="utf-8").read() == spoken:
        continue
    with open(out, "wb") as handle:
        subprocess.run(["ollama", "run", model, spoken], stdout=handle, stderr=subprocess.DEVNULL, check=True)
    open(txt, "w", encoding="utf-8").write(spoken)
    print(f"{number:02d} {spoken}")
print(f"{len(lines)} lines in {folder}")
