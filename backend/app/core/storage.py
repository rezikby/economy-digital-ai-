import os
import shutil
from pathlib import Path

_SOURCE_DATA_DIR = Path(__file__).resolve().parents[2] / "data"
_RUNTIME_DATA_DIR = (
    Path("/tmp/nusaniaga_data")
    if os.getenv("VERCEL")
    else _SOURCE_DATA_DIR
)


def get_data_file(filename: str) -> Path:
    """Return a writable path for JSON state files (supports Vercel /tmp)."""
    target = _RUNTIME_DATA_DIR / filename
    if _RUNTIME_DATA_DIR != _SOURCE_DATA_DIR and not target.exists():
        source = _SOURCE_DATA_DIR / filename
        target.parent.mkdir(parents=True, exist_ok=True)
        if source.exists():
            try:
                shutil.copy2(source, target)
            except OSError:
                pass
    return target
