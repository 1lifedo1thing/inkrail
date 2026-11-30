"""Files that must reach both hosts of the web editor, at identical paths."""

from pathlib import Path

PACKAGING = Path(__file__).resolve().parent
RESOURCES = PACKAGING.parent / "Sources/Inkrail/Resources"


def desk_files():
    windows = PACKAGING / "windows"
    for folder in ("ui", "notices"):
        for path in sorted((windows / folder).rglob("*")):
            relative = path.relative_to(windows)
            if path.is_file() and not any(part.startswith(".") for part in relative.parts):
                yield relative.as_posix(), path
    for path in sorted(RESOURCES.iterdir()):
        if not path.name.startswith(".") and path.suffix in {".png", ".wav", ".mp3"} and path.is_file():
            yield "ui/assets/" + path.name, path
    for name in ("InteractiveLetter.html", "ProtectedInteractiveLetter.html"):
        yield "ui/assets/" + name, RESOURCES / name
    yield "notices/Sound-Credits.txt", RESOURCES / "Sound-Credits.txt"
    yield "LICENSE.txt", PACKAGING.parent / "LICENSE"
